import Foundation
import Network
import ZeroBugs

/// Loopback-only HTTP/1.1 fixture. Stream completion is controlled by the test,
/// not a timing assumption. All mutable server state is confined to queue.
final class LocalHTTPServer: @unchecked Sendable {
  private let queue = DispatchQueue(label: "ZeroBugs.tests.http")
  private let listener: NWListener
  private var connections: [NWConnection] = []
  private var streams: [NWConnection] = []
  private var counts: [String: Int] = [:]
  let closed: AsyncStream<Bool>
  private let closedContinuation: AsyncStream<Bool>.Continuation
  private var port: UInt16 = 0
  static let firstEvent = "data: first\n\n"
  static let lastEvent = "data: last\n\n"
  static let payload = Data(#"{"safe":"visible","password":"fixture-secret"}"#.utf8)

  init() throws {
    let parameters = NWParameters.tcp
    parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
    listener = try NWListener(using: parameters)
    (closed, closedContinuation) = AsyncStream.makeStream()
  }

  func start() async throws {
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
      listener.stateUpdateHandler = { [self] state in
        switch state {
        case .ready:
          port = listener.port!.rawValue
          listener.stateUpdateHandler = nil
          continuation.resume()
        case .failed(let error):
          listener.stateUpdateHandler = nil
          continuation.resume(throwing: error)
        default: break
        }
      }
      listener.newConnectionHandler = { [self] connection in
        connections.append(connection)
        connection.start(queue: queue)
        readRequest(connection, buffer: Data())
      }
      listener.start(queue: queue)
    }
  }
  func url(_ path: String) -> URL { URL(string: "http://127.0.0.1:\(port)\(path)")! }
  func stop() {
    queue.sync {
      listener.cancel()
      listener.newConnectionHandler = nil
      connections.forEach { $0.cancel() }
      connections = []
      streams = []
      closedContinuation.finish()
    }
  }
  func count(_ path: String) -> Int { queue.sync { counts[path, default: 0] } }
  func finishStreams() {
    queue.sync {
      for connection in streams {
        send(chunk(Self.lastEvent) + "0\r\n\r\n", to: connection)
      }
      streams = []
    }
  }
  private func readRequest(_ connection: NWConnection, buffer: Data) {
    connection.receive(minimumIncompleteLength: 1, maximumLength: 16384) { [self] data, _, end, error in
      var buffer = buffer
      if let data { buffer.append(data) }
      guard buffer.count <= 32768 else { connection.cancel(); return }
      if let range = buffer.range(of: Data("\r\n\r\n".utf8)) {
        let header = String(decoding: buffer[..<range.lowerBound], as: UTF8.self)
        let lines = header.components(separatedBy: "\r\n")
        let length = lines.first { $0.lowercased().hasPrefix("content-length:") }
          .flatMap { Int($0.split(separator: ":").last!.trimmingCharacters(in: .whitespaces)) } ?? 0
        if buffer.count >= range.upperBound + length {
          let path = String(lines[0].split(separator: " ")[1]).components(separatedBy: "?")[0]
          counts[path, default: 0] += 1
          respond(path, header: header, connection: connection)
          return
        }
      }
      if !end && error == nil { readRequest(connection, buffer: buffer) }
    }
  }
  private func respond(_ path: String, header: String, connection: NWConnection) {
    if path == "/stream" {
      send("HTTP/1.1 200 OK\r\nContent-Type: text/event-stream\r\nTransfer-Encoding: chunked\r\nCache-Control: no-store\r\n\r\n" + chunk(Self.firstEvent), to: connection)
      streams.append(connection)
      observeClose(connection)
    } else if path == "/redirect" {
      response(connection, status: "302 Found", headers: "Location: /json\r\n", body: Data())
    } else if path == "/error" {
      response(connection, status: "503 Unavailable", body: Data("unavailable".utf8))
    } else if path == "/basic-auth" {
      if header.lowercased().contains("authorization: basic") {
        response(connection, body: Self.payload)
      } else {
        response(connection, status: "401 Unauthorized",
          headers: "WWW-Authenticate: Basic realm=\"fixture\"\r\n", body: Data())
      }
    } else if path == "/disconnect" {
      send("HTTP/1.1 200 OK\r\nContent-Length: 99999\r\n\r\nshort", to: connection, close: true)
    } else if path == "/hang" {
      observeClose(connection)
    } else if path == "/large" {
      response(connection, body: Data(repeating: 65, count: 2 * 1024 * 1024))
    } else if path == "/cookie" {
      response(connection, headers: "Set-Cookie: zbfixture=present; Path=/\r\n", body: Self.payload)
    } else if path == "/echo-cookie" {
      response(connection, body: Data(header.lowercased().contains("zbfixture=present") ? "yes".utf8 : "no".utf8))
    } else if path == "/cache" {
      response(connection, headers: "Cache-Control: public, max-age=3600\r\n", body: Self.payload)
    } else {
      response(connection, headers: "X-Visible: visible\r\nSet-Cookie: token=fixture-secret\r\n", body: Self.payload)
    }
  }
  private func observeClose(_ connection: NWConnection) {
    connection.receive(minimumIncompleteLength: 1, maximumLength: 1) { [self] _, _, end, error in
      if end || error != nil { closedContinuation.yield(true) }
      else { observeClose(connection) }
    }
  }
  private func response(
    _ connection: NWConnection, status: String = "200 OK", headers: String = "", body: Data
  ) {
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss z"
    var data = Data(("HTTP/1.1 " + status + "\r\nContent-Type: application/json\r\n"
      + "Date: \(formatter.string(from: Date()))\r\n"
      + headers + "Content-Length: \(body.count)\r\nConnection: close\r\n\r\n").utf8)
    data.append(body)
    connection.send(content: data, completion: .contentProcessed { _ in connection.cancel() })
  }
  private func chunk(_ string: String) -> String {
    String(string.utf8.count, radix: 16) + "\r\n" + string + "\r\n"
  }
  private func send(_ string: String, to connection: NWConnection, close: Bool = false) {
    connection.send(content: Data(string.utf8), completion: .contentProcessed { _ in
      if close { connection.cancel() }
    })
  }
}

final class StreamProbe: NSObject, URLSessionDataDelegate, @unchecked Sendable {
  enum Event: Sendable { case data(Int), complete(Int?) }
  let events: AsyncStream<Event>
  private let continuation: AsyncStream<Event>.Continuation
  private let recordMetrics: Bool
  init(recordMetrics: Bool = false) {
    self.recordMetrics = recordMetrics
    (events, continuation) = AsyncStream.makeStream()
    super.init()
  }
  func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
    continuation.yield(.data(data.count))
  }
  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    continuation.yield(.complete((error as? URLError)?.code.rawValue))
    continuation.finish()
  }
  func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
    if recordMetrics { ZeroBugsReporter.logNetworkMetrics(task: task, metrics: metrics) }
  }
}

/// Exercises native app policy alongside the composable metadata helper.
final class NativePolicyDelegate: NSObject, URLSessionDataDelegate, Sendable {
  let completions: AsyncStream<Bool>
  private let completed: AsyncStream<Bool>.Continuation
  override init() {
    (completions, completed) = AsyncStream.makeStream()
    super.init()
  }
  func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {}
  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    if task.originalRequest?.url?.path == "/cache" { completed.yield(error == nil) }
  }
  func urlSession(_ session: URLSession, task: URLSessionTask, didFinishCollecting metrics: URLSessionTaskMetrics) {
    ZeroBugsReporter.logNetworkMetrics(task: task, metrics: metrics)
  }
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping @Sendable (URLRequest?) -> Void
  ) { completionHandler(nil) }
  func urlSession(
    _ session: URLSession, task: URLSessionTask, didReceive challenge: URLAuthenticationChallenge,
    completionHandler: @escaping @Sendable (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
  ) {
    if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodHTTPBasic,
      challenge.previousFailureCount == 0 {
      completionHandler(.useCredential,
        URLCredential(user: "fixture", password: "fixture-password", persistence: .none))
    } else { completionHandler(.performDefaultHandling, nil) }
  }
  func urlSession(
    _ session: URLSession, dataTask: URLSessionDataTask, willCacheResponse proposedResponse: CachedURLResponse,
    completionHandler: @escaping @Sendable (CachedURLResponse?) -> Void
  ) { completionHandler(nil) }
}
