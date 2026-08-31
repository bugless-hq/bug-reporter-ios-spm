import Foundation

// MARK: - Network Logging Configuration

public struct NetworkLoggingConfig: Sendable {
  public var logHeaders: Bool = true
  public var logRequestBody: Bool = false
  public var logResponseBody: Bool = false
  public var maxBodySize: Int = 10000  // bytes
  public var maxUrlLength: Int = 2000  // characters
  public var maxHeaderValueLength: Int = 500  // characters per header value
  public var maxErrorMessageLength: Int = 1000  // characters
  public var maxHeadersCount: Int = 50  // maximum number of headers to log
  public var excludedDomains: Set<String> = []
  public var excludedPaths: Set<String> = []

  public init(
    logHeaders: Bool = true,
    logRequestBody: Bool = true,
    logResponseBody: Bool = true,
    maxBodySize: Int = 10000,
    maxUrlLength: Int = 2000,
    maxHeaderValueLength: Int = 500,
    maxErrorMessageLength: Int = 1000,
    maxHeadersCount: Int = 50,
    excludedDomains: Set<String> = .init(),
    excludedPaths: Set<String> = .init()
  ) {
    self.logHeaders = logHeaders
    self.logRequestBody = logRequestBody
    self.logResponseBody = logResponseBody
    self.maxBodySize = maxBodySize
    self.maxUrlLength = maxUrlLength
    self.maxHeaderValueLength = maxHeaderValueLength
    self.maxErrorMessageLength = maxErrorMessageLength
    self.maxHeadersCount = maxHeadersCount
    self.excludedDomains = excludedDomains
    self.excludedPaths = excludedPaths
  }
}

// MARK: - Network Logger Class

class NetworkLogger {
  private init() {}

  /// Enable network logging for a specific URLSession
  /// - Parameter config: The URLSession to enable logging for
  static func enableLogging(
    for sessionConfig: URLSessionConfiguration, loggingConfig: NetworkLoggingConfig
  ) {
    // Add our protocol to the beginning of the protocol classes array
    var protocolClasses = sessionConfig.protocolClasses ?? []

    // Remove any existing instances first to avoid duplicates
    protocolClasses.removeAll { $0 == ZeroBugsURLProtocol.self }

    // Insert at the beginning for highest priority
    ZeroBugsURLProtocol.configure(
      with: loggingConfig
    )
    URLProtocol.registerClass(ZeroBugsURLProtocol.self)
    protocolClasses.insert(ZeroBugsURLProtocol.self, at: 0)

    sessionConfig.protocolClasses = protocolClasses
  }

  /// Disable network logging for a specific URLSession
  /// - Parameter session: The URLSession to disable logging for
  static func disableLogging(for sessionConfig: URLSessionConfiguration) {
    // Remove our protocol from the protocol classes array
    sessionConfig.protocolClasses = sessionConfig.protocolClasses?.filter {
      $0 != ZeroBugsURLProtocol.self
    }
  }
}

// MARK: - Network Logger Actor

@globalActor
actor NetworkLoggerActor {
  static let shared = NetworkLoggerActor()

  private var pendingRequests: [String: NetworkLogEntry] = [:]

  func logNetworkRequest(
    request: NetworkRequest,
    response: NetworkResponse
  ) {
    let completedEntry = NetworkLogEntry(
      timestamp: request.timestamp,
      method: request.method ?? "GET",
      url: request.url.map(Sanitizer.sanitizeURL),
      headers: Sanitizer.extractHeaders(
        from: request.headers
      ),
      requestBody: Sanitizer.extractRequestBody(from: request.body),
      responseStatus: response.statusCode,
      responseHeaders: Sanitizer.extractHeaders(from: response.headers),
      responseBody: Sanitizer.extractResponseBody(from: response.body),
      duration: response.taskDuration,
      error: response.error?.localizedDescription,
      requestSize: Int64(request.body?.count ?? 0),
      responseSize: Int64(response.body.count)
    )

    Task {
      await LogStorageActor.shared.addLogEntry(.init(networkLog: completedEntry))
    }

  }

  func logRequest(_ entry: NetworkLogEntry, byId id: String) {
    // Store the initial request
    pendingRequests[id] = entry

    // Clean up old pending requests (older than 5 minutes)
    let fiveMinutesAgo = Date().addingTimeInterval(-300)
    let cutoffDateString = DateFormatter.iso8601.string(from: fiveMinutesAgo)

    pendingRequests = pendingRequests.filter { _, request in
      request.timestamp > cutoffDateString
    }
  }

  func updateResponse(
    requestId: String,
    statusCode: Int,
    headers: [String: String]?,
    body: String?,
    error: String?,
    duration: TimeInterval?,
    responseSize: Int64
  ) {
    guard let originalRequest = pendingRequests.removeValue(forKey: requestId) else {
      return
    }

    let completedEntry = NetworkLogEntry(
      timestamp: Date(
        timeIntervalSince1970: DateFormatter.iso8601.date(from: originalRequest.timestamp)?
          .timeIntervalSince1970 ?? Date().timeIntervalSince1970),
      method: originalRequest.method,
      url: originalRequest.url,
      headers: originalRequest.headers,
      requestBody: originalRequest.requestBody,
      responseStatus: statusCode,
      responseHeaders: headers,
      responseBody: body,
      duration: duration,
      error: error,
      requestSize: originalRequest.requestSize,
      responseSize: responseSize
    )

    Task {
      await LogStorageActor.shared.addLogEntry(.init(networkLog: completedEntry))
    }
  }
}

// MARK: - URL Protocol Interceptor

class ZeroBugsURLProtocol: URLProtocol, @unchecked Sendable {
  nonisolated(unsafe) private static var config: NetworkLoggingConfig = NetworkLoggingConfig()
  private var startTime: Date?
  private var requestId: String?

  static func configure(
    with config: NetworkLoggingConfig
  ) {
    self.config = config
  }

  override class func canInit(with request: URLRequest) -> Bool {
    if let url = request.url?.absoluteString,
      url.contains("zerobugs")
    {
      return false
    }

    // Check if this request has already been handled to prevent infinite loops
    if property(forKey: "ZeroBugsHandled", in: request) != nil {
      return false
    }

    // Don't intercept localhost/development URLs to avoid interfering with dev tools
    if let host = request.url?.host,
      host.contains("localhost") || host.contains("127.0.0.1") || host.contains("0.0.0.0")
    {
      return false
    }

    // Check excluded domains
    if let host = request.url?.host,
      config.excludedDomains.contains(host)
    {
      return false
    }

    // Check excluded paths
    if let path = request.url?.path,
      config.excludedPaths.contains(path)
    {
      return false
    }

    // Only intercept HTTP/HTTPS requests
    guard let scheme = request.url?.scheme,
      scheme.lowercased() == "http" || scheme.lowercased() == "https"
    else {
      return false
    }

    return true
  }

  override class func canInit(with task: URLSessionTask) -> Bool {
    guard let request = task.originalRequest else { return true }
    return canInit(with: request)
  }

  override class func canonicalRequest(for request: URLRequest) -> URLRequest {
    return request
  }

  override func startLoading() {
    guard let url = request.url else {
      self.client?.urlProtocol(self, didFailWithError: URLError(.badURL))
      return
    }

    // Create a proper copy of the request with all properties
    let mutableRequest = NSMutableURLRequest(url: url)
    if let httpMethod = request.httpMethod {
      mutableRequest.httpMethod = httpMethod
    }
    mutableRequest.allHTTPHeaderFields = request.allHTTPHeaderFields
    mutableRequest.httpBody = request.httpBody
    mutableRequest.httpBodyStream = request.httpBodyStream
    mutableRequest.cachePolicy = request.cachePolicy
    mutableRequest.timeoutInterval = request.timeoutInterval
    mutableRequest.mainDocumentURL = request.mainDocumentURL
    mutableRequest.networkServiceType = request.networkServiceType
    mutableRequest.allowsCellularAccess = request.allowsCellularAccess
    mutableRequest.httpShouldHandleCookies = request.httpShouldHandleCookies
    mutableRequest.httpShouldUsePipelining = request.httpShouldUsePipelining
    Self.setProperty(true, forKey: "ZeroBugsHandled", in: mutableRequest)

    startTime = Date()
    let requestId = UUID().uuidString
    self.requestId = requestId

    // Extract request information safely
    let method = request.httpMethod ?? "GET"

    // Create network log entry
    let entry = NetworkLogEntry(
      method: method,
      url: Sanitizer.sanitizeURL(url.absoluteString),
      headers: Sanitizer.extractHeaders(
        from: request.allHTTPHeaderFields
      ),
      requestBody: Sanitizer.extractRequestBody(from: request.httpBody),
      requestSize: Int64(request.httpBody?.count ?? 0)
    )

    // Log the request (non-blocking)
    Task.detached {
      await NetworkLoggerActor.shared.logRequest(entry, byId: requestId)
    }

    // Capture values needed in the @Sendable closure to avoid capturing self
    nonisolated(unsafe) let proto = self
    let capturedClient = self.client
    let capturedRequestId = self.requestId
    let capturedStartTime = self.startTime

    // Create session configuration without our protocol to avoid infinite loops
    let config = URLSessionConfiguration.default
    config.protocolClasses = config.protocolClasses?.filter { $0 != ZeroBugsURLProtocol.self }
    let session = URLSession(configuration: config)

    let task = session.dataTask(with: mutableRequest as URLRequest) { data, response, error in
      let duration = capturedStartTime?.timeIntervalSinceNow.magnitude

      // All URLProtocol client methods must be called on the main thread
      DispatchQueue.main.async {
        if let error = error {
          capturedClient?.urlProtocol(proto, didFailWithError: error)

          // Log the error (non-blocking)
          if let requestId = capturedRequestId {
            Task.detached {
              await NetworkLoggerActor.shared.updateResponse(
                requestId: requestId,
                statusCode: 0,
                headers: nil,
                body: nil,
                error: error.localizedDescription,
                duration: duration,
                responseSize: 0
              )
            }
          }
        } else {
          if let response = response {
            capturedClient?.urlProtocol(proto, didReceive: response, cacheStoragePolicy: .notAllowed)
          }

          if let data = data, !data.isEmpty {
            capturedClient?.urlProtocol(proto, didLoad: data)
          }

          capturedClient?.urlProtocolDidFinishLoading(proto)

          // Log the response (non-blocking)
          if let requestId = capturedRequestId {
            let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0

            Task.detached {
              await NetworkLoggerActor.shared.updateResponse(
                requestId: requestId,
                statusCode: statusCode,
                headers: Sanitizer.extractHeaders(
                  from: (response as? HTTPURLResponse)?.allHeaderFields as? [String: String]
                ),
                body: Sanitizer.extractResponseBody(from: data),
                error: nil,
                duration: duration,
                responseSize: Int64(data?.count ?? 0)
              )
            }
          }
        }
      }
    }

    task.resume()
  }

  override func stopLoading() {
    // Nothing to do here as we're using URLSession internally
  }
}

struct Sanitizer {
  private static let sensitiveHeaders: Set<String> = [
    "authorization", "proxy-authorization", "x-api-key", "x-auth-token", "cookie",
    "set-cookie", "x-access-token", "x-refresh-token", "x-zerobugs-project-key",
  ]

  private static let sensitiveFieldNames: Set<String> = [
    "apikey", "api_key", "access_token", "refresh_token", "token", "key", "project_key",
    "secret", "client_secret", "password", "pwd", "session", "authorization", "bearer",
    "basic", "card", "credit", "payment",
  ]

  /// Limit string length and add truncation indicator if needed
  static func limitString(_ string: String, to maxLength: Int) -> String {
    guard string.count > maxLength else { return string }
    let truncated = String(string.prefix(maxLength))
    return truncated + "... [TRUNCATED: \(string.count - maxLength) chars]"
  }

  /// Limit URL length
  static func limit(url: String, toLength: Int) -> String {
    return limitString(sanitizeURL(url), to: toLength)
  }

  static func sanitizeURL(_ url: String) -> String {
    guard var components = URLComponents(string: url) else {
      return redactSensitiveData(from: url)
    }

    if components.user != nil {
      components.user = "REDACTED"
    }
    if components.password != nil {
      components.password = "REDACTED"
    }
    components.queryItems = components.queryItems?.map { item in
      guard sensitiveFieldNames.contains(item.name.lowercased()) else { return item }
      return URLQueryItem(name: item.name, value: "[REDACTED]")
    }
    components.fragment = nil

    return components.string ?? redactSensitiveData(from: url)
  }

  /// Limit error message length
  static func limit(
    error: String,
    messageLength: Int
  ) -> String {
    return limitString(error, to: messageLength)
  }

  static func extractHeaders(
    from headers: [String: String]?
  ) -> [String: String]? {
    guard let headers = headers else { return nil }

    // Limit number of headers and sort for consistency
    let sortedHeaders = headers.sorted { $0.key < $1.key }

    var sanitized: [String: String] = [:]
    for (key, value) in sortedHeaders {
      let isSensitive = Self.sensitiveHeaders.contains(key.lowercased())

      if isSensitive {
        sanitized[key] = "[REDACTED]"
      } else {
        sanitized[key] = value
      }
    }

    return sanitized.isEmpty ? nil : sanitized
  }

  static func extractRequestBody(
    from requestBody: Data?
  ) -> String? {
    guard let requestBody else { return nil }

    return sanitizeBody(requestBody)
  }

  static func extractResponseBody(from data: Data?) -> String? {
    guard let data = data else { return nil }

    return sanitizeBody(data)
  }

  static func sanitizeBody(_ data: Data) -> String? {
    // Safety check for data size
    guard data.count > 0 else { return nil }

    // Try to parse as JSON first for better formatting
    if let json = try? JSONSerialization.jsonObject(with: data) {
      do {
        let prettyData = try JSONSerialization.data(
          withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
        if let prettyString = String(data: prettyData, encoding: .utf8) {
          // Apply size limit to pretty-printed JSON as well
          return redactSensitiveData(from: prettyString)
        }
      } catch {
        // Fall through to string representation
      }
    }

    // Try UTF-8 string representation
    if let string = String(data: data, encoding: .utf8) {
      // Apply size limit and redact sensitive data
      return redactSensitiveData(from: string)
    }

    // Try other encodings
    if let string = String(data: data, encoding: .ascii) {
      return redactSensitiveData(from: string)
    }

    // Fall back to binary data indicator
    return "[BINARY DATA: \(data.count) bytes]"
  }

  static func redactSensitiveData(from string: String) -> String {
    var redacted = string

    for fieldName in sensitiveFieldNames {
      let escapedName = NSRegularExpression.escapedPattern(for: fieldName)
      let jsonRegex = try? NSRegularExpression(
        pattern: "(\"\(escapedName)\"\\s*:\\s*\")[^\"]*",
        options: [.caseInsensitive]
      )
      let jsonRange = NSRange(redacted.startIndex..<redacted.endIndex, in: redacted)
      redacted = jsonRegex?.stringByReplacingMatches(
        in: redacted,
        options: [],
        range: jsonRange,
        withTemplate: "$1[REDACTED]"
      ) ?? redacted

      let formRegex = try? NSRegularExpression(
        pattern: "(^|[&;\\s])\(escapedName)=([^&;\\s]*)",
        options: [.caseInsensitive]
      )
      let formRange = NSRange(redacted.startIndex..<redacted.endIndex, in: redacted)
      redacted = formRegex?.stringByReplacingMatches(
        in: redacted,
        options: [],
        range: formRange,
        withTemplate: "$1\(fieldName)=[REDACTED]"
      ) ?? redacted
    }

    return redacted
  }
}
