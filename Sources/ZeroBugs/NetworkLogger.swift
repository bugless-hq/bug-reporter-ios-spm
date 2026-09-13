import Foundation
import ObjectiveC

/// Configures diagnostic capture for an opted-in URL session.
public struct NetworkLoggingConfig: Sendable {
  /// Includes request and response headers in captured entries.
  public var logHeaders: Bool
  /// Includes bounded request bodies in captured entries.
  public var logRequestBody: Bool
  /// Includes bounded response bodies in captured entries.
  public var logResponseBody: Bool
  /// Best-effort credential redaction. Disable only when the host app explicitly
  /// accepts retaining and uploading unredacted network diagnostics.
  public var redactSensitiveData: Bool
  /// Maximum number of body bytes retained per captured field.
  public var maxBodySize: Int
  /// Maximum number of characters retained from a URL.
  public var maxUrlLength: Int
  /// Maximum number of characters retained per header value.
  public var maxHeaderValueLength: Int
  /// Maximum number of characters retained from an error message.
  public var maxErrorMessageLength: Int
  /// Maximum number of headers retained per request or response.
  public var maxHeadersCount: Int
  /// Host names excluded from capture.
  public var excludedDomains: Set<String>
  /// Exact URL paths excluded from capture.
  public var excludedPaths: Set<String>

  /// Creates a bounded network-capture configuration.
  public init(
    logHeaders: Bool = true, logRequestBody: Bool = false, logResponseBody: Bool = false,
    redactSensitiveData: Bool = true,
    maxBodySize: Int = 10000, maxUrlLength: Int = 2000,
    maxHeaderValueLength: Int = 500, maxErrorMessageLength: Int = 1000,
    maxHeadersCount: Int = 50, excludedDomains: Set<String> = [],
    excludedPaths: Set<String> = []
  ) {
    self.logHeaders = logHeaders
    self.logRequestBody = logRequestBody
    self.logResponseBody = logResponseBody
    self.redactSensitiveData = redactSensitiveData
    self.maxBodySize = maxBodySize
    self.maxUrlLength = maxUrlLength
    self.maxHeaderValueLength = maxHeaderValueLength
    self.maxErrorMessageLength = maxErrorMessageLength
    self.maxHeadersCount = maxHeadersCount
    self.excludedDomains = excludedDomains
    self.excludedPaths = excludedPaths
  }

  // Hard ceilings also apply to mutable public settings.
  var bodyLimit: Int { min(max(0, maxBodySize), 10000) }
  func includes(_ url: URL?) -> Bool {
    guard let url, ["http", "https"].contains(url.scheme?.lowercased() ?? "") else {
      return false
    }
    let host = url.host?.lowercased() ?? ""
    return host != "zerobugs-api-production.up.railway.app"
      && !excludedDomains.contains(where: { $0.lowercased() == host })
      && !excludedPaths.contains(url.path)
  }
}

enum NetworkLogger {
  static func enableLogging(
    for sessionConfig: URLSessionConfiguration, loggingConfig: NetworkLoggingConfig
  ) {
    disableLogging(for: sessionConfig)
    // Background tasks execute out of process and cannot use custom URLProtocol classes.
    guard sessionConfig.identifier == nil else { return }
    let context = NetworkCaptureContext(configuration: sessionConfig, logging: loggingConfig)
    // A distinct class is the only configuration identity URLProtocol gives us without
    // adding on-wire headers or swizzling URLSession. Never register with URLProtocol.
    let name = "ZeroBugsCapture_" + UUID().uuidString.replacingOccurrences(of: "-", with: "")
    guard let cls = objc_allocateClassPair(ZeroBugsURLProtocol.self, name, 0) else { return }
    objc_setAssociatedObject(cls, NetworkCaptureContext.key, context, .OBJC_ASSOCIATION_RETAIN)
    objc_registerClassPair(cls)
    sessionConfig.protocolClasses = [cls] + (sessionConfig.protocolClasses ?? [])
  }

  static func disableLogging(for sessionConfig: URLSessionConfiguration) {
    sessionConfig.protocolClasses = sessionConfig.protocolClasses?.filter {
      !($0 is ZeroBugsURLProtocol.Type)
    }
  }
}

// Immutable snapshots, one per configured protocol class. The Objective-C runtime keeps
// classes for the process lifetime; configure long-lived sessions once, not per request.
private final class NetworkCaptureContext: @unchecked Sendable {
  private final class AssociationKey: @unchecked Sendable {}
  private static let associationKey = AssociationKey()
  static var key: UnsafeRawPointer { UnsafeRawPointer(Unmanaged.passUnretained(associationKey).toOpaque()) }
  let configuration: URLSessionConfiguration
  let logging: NetworkLoggingConfig
  init(configuration: URLSessionConfiguration, logging: NetworkLoggingConfig) {
    self.configuration = configuration.copy() as! URLSessionConfiguration
    self.logging = logging
  }
}

@globalActor
actor NetworkLoggerActor {
  static let shared = NetworkLoggerActor()

  func logNetworkRequest(
    request: NetworkRequest, response: NetworkResponse,
    configuration: NetworkLoggingConfig = NetworkLoggingConfig()
  ) async {
    guard let entry = Self.makeEntry(request: request, response: response, configuration: configuration) else { return }
    await LogStorageActor.shared.addLogEntry(.init(networkLog: entry))
  }

  nonisolated static func makeEntry(
    request: NetworkRequest, response: NetworkResponse, configuration: NetworkLoggingConfig
  ) -> NetworkLogEntry? {
    if let url = request.url.flatMap(URL.init(string:)) {
      if url.scheme != nil && !configuration.includes(url) { return nil }
      if configuration.excludedPaths.contains(url.path) { return nil }
    }
    return NetworkLogEntry(
      timestamp: request.timestamp, method: request.method ?? "GET",
      url: request.url.map {
        Sanitizer.limit(
          url: $0, toLength: configuration.maxUrlLength,
          redacting: configuration.redactSensitiveData)
      },
      headers: configuration.logHeaders
        ? Sanitizer.extractHeaders(from: request.headers, configuration: configuration) : nil,
      requestBody: configuration.logRequestBody
        ? Sanitizer.body(
          request.body, limit: configuration.bodyLimit,
          redacting: configuration.redactSensitiveData) : nil,
      responseStatus: response.statusCode,
      responseHeaders: configuration.logHeaders
        ? Sanitizer.extractHeaders(from: response.headers, configuration: configuration) : nil,
      responseBody: configuration.logResponseBody
        ? Sanitizer.body(
          response.body, limit: configuration.bodyLimit,
          redacting: configuration.redactSensitiveData) : nil,
      duration: response.taskDuration,
      error: Sanitizer.error(
        response.error, limit: configuration.maxErrorMessageLength,
        redacting: configuration.redactSensitiveData),
      requestSize: request.size, responseSize: response.size
    )
  }
}

/// Streams transport data without queuing copies for diagnostics. All lifecycle state and
/// client calls share a recursive lock, so stopLoading is a callback barrier.
class ZeroBugsURLProtocol: URLProtocol, URLSessionDataDelegate, @unchecked Sendable {
  private static let handled = "ZeroBugsHandled"
  private class var context: NetworkCaptureContext? {
    objc_getAssociatedObject(self, NetworkCaptureContext.key) as? NetworkCaptureContext
  }
  private var captureContext: NetworkCaptureContext? {
    guard let cls = object_getClass(self) else { return nil }
    return objc_getAssociatedObject(cls, NetworkCaptureContext.key) as? NetworkCaptureContext
  }
  private let lock = NSRecursiveLock()
  private var finished = false
  private var session: URLSession?
  private var transfer: URLSessionDataTask?
  private var started = Date()
  private var clockStart = ProcessInfo.processInfo.systemUptime
  private var requestHeaders: [String: String]?
  private var requestBody: String?
  private var responseHeaders: [String: String]?
  private var responseStatus: Int?
  private var sample = Data()
  private var received: Int64 = 0

  override class func canInit(with request: URLRequest) -> Bool {
    property(forKey: handled, in: request) == nil && context?.logging.includes(request.url) == true
  }
  override class func canInit(with task: URLSessionTask) -> Bool {
    guard let request = task.currentRequest ?? task.originalRequest else { return false }
    return canInit(with: request)
  }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

  override func startLoading() {
    lock.lock()
    defer { lock.unlock() }
    guard !finished, transfer == nil else { return }
    guard let context = captureContext,
      let outbound = (request as NSURLRequest).mutableCopy() as? NSMutableURLRequest else {
      finished = true
      client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
      return
    }
    started = Date()
    clockStart = ProcessInfo.processInfo.systemUptime
    let config = context.logging
    // Never consume httpBodyStream: it belongs to the caller and may be non-replayable.
    if config.logHeaders {
      requestHeaders = Sanitizer.extractHeaders(
        from: request.allHTTPHeaderFields, configuration: config)
    }
    if config.logRequestBody {
      requestBody = Sanitizer.body(
        task?.originalRequest?.httpBody ?? request.httpBody, limit: config.bodyLimit,
        redacting: config.redactSensitiveData)
    }
    Self.setProperty(true, forKey: Self.handled, in: outbound)
    let queue = OperationQueue()
    queue.maxConcurrentOperationCount = 1
    let session = URLSession(configuration: context.configuration, delegate: self, delegateQueue: queue)
    self.session = session
    let transfer = session.dataTask(with: outbound as URLRequest)
    self.transfer = transfer
    transfer.resume()
  }

  override func stopLoading() {
    lock.lock()
    defer { lock.unlock() }
    guard !finished else { return }
    finish(error: URLError(.cancelled), notifyClient: false)
  }

  func urlSession(
    _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
    completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void
  ) {
    lock.lock()
    defer { lock.unlock() }
    guard !finished else { completionHandler(.cancel); return }
    capture(response)
    // The inner session owns HTTP caching using the copied caller configuration.
    // CFNetwork associates cache disposition with the response object. Never mark
    // its inner response .notAllowed when forwarding to the outer protocol client.
    let forwarded: URLResponse
    if let http = response as? HTTPURLResponse, let url = http.url,
      let copy = HTTPURLResponse(url: url, statusCode: http.statusCode, httpVersion: nil,
        headerFields: http.allHeaderFields as? [String: String]) {
      forwarded = copy
    } else { forwarded = response }
    client?.urlProtocol(self, didReceive: forwarded, cacheStoragePolicy: .notAllowed)
    completionHandler(finished ? .cancel : .allow)
  }

  func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
    lock.lock()
    defer { lock.unlock() }
    guard !finished else { return }
    received += Int64(data.count)
    if let config = captureContext?.logging, config.logResponseBody {
      sample.append(data.prefix(max(0, config.bodyLimit - sample.count)))
    }
    client?.urlProtocol(self, didLoad: data)
  }

  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest: URLRequest,
    completionHandler: @escaping @Sendable (URLRequest?) -> Void
  ) {
    lock.lock()
    defer { lock.unlock() }
    guard !finished else { completionHandler(nil); return }
    capture(response)
    let redirected = (newRequest as NSURLRequest).mutableCopy() as! NSMutableURLRequest
    Self.removeProperty(forKey: Self.handled, in: redirected)
    // End this hop before handing redirection to the outer session/delegate.
    finish(error: nil, notifyClient: false)
    client?.urlProtocol(self, wasRedirectedTo: redirected as URLRequest, redirectResponse: response)
    completionHandler(nil)
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    lock.lock()
    defer { lock.unlock() }
    guard !finished else { return }
    finish(error: error, notifyClient: true)
  }

  private func capture(_ response: URLResponse) {
    responseStatus = (response as? HTTPURLResponse)?.statusCode
    if let config = captureContext?.logging, config.logHeaders {
      responseHeaders = Sanitizer.extractHeaders(
        from: (response as? HTTPURLResponse)?.allHeaderFields as? [String: String],
        configuration: config)
    }
  }

  private func finish(error: Error?, notifyClient: Bool) {
    finished = true
    if let config = captureContext?.logging {
      let entry = NetworkLogEntry(
        timestamp: started, method: request.httpMethod ?? "GET",
        url: request.url.map {
          Sanitizer.limit(
            url: $0.absoluteString, toLength: config.maxUrlLength,
            redacting: config.redactSensitiveData)
        },
        headers: requestHeaders, requestBody: requestBody, responseStatus: responseStatus,
        responseHeaders: responseHeaders,
        responseBody: config.logResponseBody
          ? Sanitizer.body(
            sample, limit: config.bodyLimit, complete: received == Int64(sample.count),
            redacting: config.redactSensitiveData) : nil,
        duration: ProcessInfo.processInfo.systemUptime - clockStart,
        error: Sanitizer.error(
          error, limit: config.maxErrorMessageLength,
          redacting: config.redactSensitiveData),
        requestSize: transfer?.countOfBytesSent ?? 0, responseSize: received)
      Task { await LogStorageActor.shared.addLogEntry(.init(networkLog: entry)) }
    }
    sample = Data()
    requestBody = nil
    requestHeaders = nil
    responseHeaders = nil
    if error != nil || !notifyClient { transfer?.cancel() }
    transfer = nil
    if error == nil && notifyClient { session?.finishTasksAndInvalidate() }
    else { session?.invalidateAndCancel() }
    session = nil
    if notifyClient {
      if let error { client?.urlProtocol(self, didFailWithError: error) }
      else { client?.urlProtocolDidFinishLoading(self) }
    }
  }
}

struct Sanitizer {
  private static let sensitiveHeaders: Set<String> = [
    "authorization", "proxy-authorization", "x-api-key", "x-auth-token", "cookie",
    "set-cookie", "x-access-token", "x-refresh-token", "x-zerobugs-project-key"
  ]
  private static let sensitiveFields: Set<String> = [
    "apikey", "accesstoken", "refreshtoken", "token", "key", "projectkey", "sdktoken",
    "secret", "clientsecret", "password", "pwd", "session", "authorization", "bearer",
    "basic", "card", "credit", "payment"
  ]
  private static func sensitive(_ key: String) -> Bool {
    let normalized = key.lowercased().filter { $0.isLetter || $0.isNumber }
    return sensitiveFields.contains(normalized)
      || ["token", "password", "secret", "apikey", "authorization", "cookie", "session"]
        .contains(where: normalized.contains)
  }
  static func limitString(_ string: String, to maxLength: Int) -> String {
    String(string.prefix(max(0, maxLength)))
  }
  static func limit(url: String, toLength: Int, redacting: Bool = true) -> String {
    limitString(redacting ? sanitizeURL(url) : url, to: min(2000, max(0, toLength)))
  }
  static func sanitizeURL(_ url: String) -> String {
    guard var components = URLComponents(string: url) else { return "[INVALID URL]" }
    components.user = nil
    components.password = nil
    // Query strings frequently contain signed URLs or customer data under unknown keys.
    components.query = nil
    components.fragment = nil
    return components.string ?? "[INVALID URL]"
  }
  static func limit(error: String, messageLength: Int) -> String {
    limitString(redactSensitiveData(from: error), to: max(0, messageLength))
  }
  static func error(_ error: Error?, limit: Int, redacting: Bool = true) -> String? {
    guard let error else { return nil }
    if !redacting {
      return limitString(error.localizedDescription, to: min(1000, max(0, limit)))
    }
    // localizedDescription/userInfo can contain a raw URL, credentials or server text.
    let ns = error as NSError
    return limitString("Network error (code \(ns.code))", to: min(1000, max(0, limit)))
  }
  static func extractHeaders(
    from headers: [String: String]?, configuration: NetworkLoggingConfig = NetworkLoggingConfig()
  ) -> [String: String]? {
    guard configuration.logHeaders, let headers else { return nil }
    var result: [String: String] = [:]
    for (key, value) in headers.sorted(by: { $0.key < $1.key })
      .prefix(min(50, max(0, configuration.maxHeadersCount))) {
      let safe: String
      if configuration.redactSensitiveData
        && (sensitiveHeaders.contains(key.lowercased()) || sensitive(key)
          || key.lowercased() == "link") {
        safe = "[REDACTED]"
      } else if configuration.redactSensitiveData
        && ["location", "content-location", "referer"].contains(key.lowercased()) {
        safe = sanitizeURL(value)
      } else {
        let bounded = limitString(
          value, to: min(500, max(0, configuration.maxHeaderValueLength)))
        safe = configuration.redactSensitiveData ? redactSensitiveData(from: bounded) : bounded
      }
      result[limitString(key, to: 256)] =
        limitString(safe, to: min(500, max(0, configuration.maxHeaderValueLength)))
    }
    return result.isEmpty ? nil : result
  }
  static func extractRequestBody(from data: Data?) -> String? { body(data, limit: 10000) }
  static func extractResponseBody(from data: Data?) -> String? { body(data, limit: 10000) }
  static func sanitizeBody(_ data: Data) -> String? { body(data, limit: 10000) }

  static func body(
    _ data: Data?, limit: Int, complete: Bool = true, redacting: Bool = true
  ) -> String? {
    let limit = min(10000, max(0, limit))
    guard limit > 0, let data, !data.isEmpty else { return nil }
    // Do not parse/format an oversized payload or attempt to redact an incomplete secret.
    guard complete, data.count <= limit else {
      return String(decoding: Data("[OMITTED: body exceeds capture limit]".utf8).prefix(limit), as: UTF8.self)
    }
    let result: String
    if let json = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]),
       let encoded = try? JSONSerialization.data(
         withJSONObject: redacting ? redactJSON(json) : json,
         options: [.sortedKeys, .fragmentsAllowed]) {
      result = String(decoding: encoded, as: UTF8.self)
    } else if let string = String(data: data, encoding: .utf8) {
      // Malformed JSON may hide escaped or incomplete credential keys.
      if redacting
        && ["{", "["].contains(string.trimmingCharacters(in: .whitespacesAndNewlines).first) {
        return nil
      }
      if redacting, string.contains("="), !string.contains(where: { $0.isWhitespace }),
        var form = URLComponents(string: "?" + string), let items = form.queryItems {
        form.queryItems = items.map {
          URLQueryItem(name: $0.name,
            value: sensitive($0.name) ? "[REDACTED]" : $0.value.map(redactSensitiveData))
        }
        result = form.percentEncodedQuery ?? "[OMITTED]"
      } else { result = redacting ? redactSensitiveData(from: string) : string }
    } else { return nil }
    var bytes = Data(result.utf8.prefix(limit))
    while !bytes.isEmpty {
      if let text = String(data: bytes, encoding: .utf8) { return text }
      bytes.removeLast()
    }
    return nil
  }
  private static func redactJSON(_ value: Any) -> Any {
    if let dictionary = value as? [String: Any] {
      return dictionary.mapValues { redactJSON($0) }.merging(
        dictionary.filter { sensitive($0.key) }.mapValues { _ in "[REDACTED]" as Any },
        uniquingKeysWith: { _, new in new })
    }
    if let array = value as? [Any] { return array.map(redactJSON) }
    if let string = value as? String {
      if string.hasPrefix("https://") || string.hasPrefix("http://") { return sanitizeURL(string) }
      return redactSensitiveData(from: string)
    }
    return value
  }
  static func redactSensitiveData(from string: String) -> String {
    // Bounded inputs only. Redact form pairs and credential-shaped free text.
    let pattern = #"(?i)([a-z0-9_%.-]*(?:token|password|secret|api[_-]?key|project[_-]?key|authorization|cookie|session|pwd)[a-z0-9_%.-]*\s*[=:]\s*)([^&;,\r\n]*)"#
    var result = string.replacingOccurrences(
      of: pattern, with: "$1[REDACTED]", options: .regularExpression)
    result = result.replacingOccurrences(
      of: #"(?i)\b(Bearer|Basic)\s+[^\s,;]+"#,
      with: "$1 [REDACTED]", options: .regularExpression)
    return result
  }
}
