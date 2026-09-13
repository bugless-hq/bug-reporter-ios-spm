import Foundation
import Testing
@testable import ZeroBugs

@Suite(.serialized)
struct NetworkCaptureTests {
  private func server() async throws -> LocalHTTPServer {
    let server = try LocalHTTPServer()
    try await server.start()
    return server
  }
  private func configuration(
    _ logging: NetworkLoggingConfig = NetworkLoggingConfig()
  ) -> URLSessionConfiguration {
    let config = URLSessionConfiguration.ephemeral
    config.timeoutIntervalForRequest = 3
    config.timeoutIntervalForResource = 8
    NetworkLogger.enableLogging(for: config, loggingConfig: logging)
    return config
  }
  private func entries(_ url: URL, count: Int = 1) async throws -> [UnifiedLogEntry] {
    let deadline = Date().addingTimeInterval(5)
    while Date() < deadline {
      let entries = await LogStorageActor.shared.getLogEntries().filter {
        $0.type == .network && $0.url == Sanitizer.sanitizeURL(url.absoluteString)
      }
      if entries.count >= count { return entries }
      try await Task.sleep(nanoseconds: 10_000_000)
    }
    Issue.record("Missing completed stored network entries")
    return []
  }

  @Test(arguments: 0..<8)
  func captureFlagCombinationsStoreOnlyEnabledFields(flags: Int) async throws {
    let server = try await server()
    defer { server.stop() }
    let config = NetworkLoggingConfig(
      logHeaders: flags & 1 != 0, logRequestBody: flags & 2 != 0, logResponseBody: flags & 4 != 0)
    let session = URLSession(configuration: configuration(config))
    defer { session.invalidateAndCancel() }
    var request = URLRequest(url: server.url("/flags"))
    request.httpMethod = "POST"
    request.httpBody = LocalHTTPServer.payload
    request.setValue("Bearer fixture-secret", forHTTPHeaderField: "Authorization")
    let (data, _) = try await session.data(for: request)
    #expect(data == LocalHTTPServer.payload)
    let entry = try #require(await entries(request.url!).first)
    #expect((entry.headers != nil) == config.logHeaders)
    #expect((entry.responseHeaders != nil) == config.logHeaders)
    #expect((entry.requestBody != nil) == config.logRequestBody)
    #expect((entry.responseBody != nil) == config.logResponseBody)
    #expect(entry.responseSize == Int64(data.count))
    #expect(entry.requestSize == Int64(LocalHTTPServer.payload.count))
    #expect((entry.duration ?? 0) > 0)
    if config.logHeaders { #expect(entry.headers?["Authorization"] == "[REDACTED]") }
    let encoded = String(decoding: try JSONEncoder().encode(entry), as: UTF8.self)
    #expect(!encoded.contains("fixture-secret"))
    if !config.logRequestBody { #expect(!encoded.contains("rqbd")) }
    if !config.logResponseBody { #expect(!encoded.contains("rsbd")) }
    if !config.logHeaders {
      #expect(!encoded.contains("rqhd"))
      #expect(!encoded.contains("rshd"))
    }
  }

  @Test(arguments: [false, true])
  func streamsFirstEventBeforeServerIsAllowedToComplete(intercept: Bool) async throws {
    let server = try await server()
    defer { server.stop() }
    let probe = StreamProbe(recordMetrics: !intercept)
    let session = URLSession(configuration: intercept ? configuration() : .ephemeral, delegate: probe, delegateQueue: nil)
    defer { session.invalidateAndCancel() }
    session.dataTask(with: server.url("/stream")).resume()
    var iterator = probe.events.makeAsyncIterator()
    guard case .data(let firstCount) = await iterator.next() else {
      Issue.record("Stream completed before its first data chunk"); return
    }
    #expect(firstCount == LocalHTTPServer.firstEvent.utf8.count)
    // A buffering interceptor cannot reach this line: the server is still open.
    server.finishStreams()
    var count = firstCount
    var terminals = 0
    while let event = await iterator.next() {
      switch event {
      case .data(let bytes): count += bytes
      case .complete(let error): #expect(error == nil); terminals += 1
      }
    }
    #expect(terminals == 1)
    #expect(count == (LocalHTTPServer.firstEvent + LocalHTTPServer.lastEvent).utf8.count)
  }

  @Test(arguments: [false, true])
  func cancellationStopsUnderlyingStream(intercept: Bool) async throws {
    let server = try await server()
    defer { server.stop() }
    let probe = StreamProbe(recordMetrics: !intercept)
    let session = URLSession(configuration: intercept ? configuration() : .ephemeral, delegate: probe, delegateQueue: nil)
    defer { session.invalidateAndCancel() }
    let task = session.dataTask(with: server.url("/stream"))
    task.resume()
    var iterator = probe.events.makeAsyncIterator()
    guard case .data = await iterator.next() else { Issue.record("No first chunk"); return }
    task.cancel()
    var closed = server.closed.makeAsyncIterator()
    #expect(await closed.next() == true)
    server.finishStreams()
    var terminals = 0
    while let event = await iterator.next() {
      switch event {
      case .data: Issue.record("Data delivered after cancellation")
      case .complete(let error):
        #expect(error == URLError.cancelled.rawValue)
        terminals += 1
      }
    }
    #expect(terminals == 1)
    let stored = try await entries(server.url("/stream"))
    #expect(stored.count == 1)
    if intercept { #expect(stored[0].responseSize == Int64(LocalHTTPServer.firstEvent.utf8.count)) }
    else { #expect((stored[0].responseSize ?? 0) > 0) }
  }

  @Test func largeResponseDeliveryIsCompleteAndDiagnosticRetentionIsBounded() async throws {
    let server = try await server()
    defer { server.stop() }
    let session = URLSession(configuration: configuration(
      NetworkLoggingConfig(logResponseBody: true, maxBodySize: 32)))
    defer { session.invalidateAndCancel() }
    let (data, _) = try await session.data(from: server.url("/large"))
    #expect(data.count == 2 * 1024 * 1024)
    #expect(data.allSatisfy { $0 == 65 })
    let entry = try #require(await entries(server.url("/large")).first)
    #expect(entry.responseSize == Int64(data.count))
    #expect((entry.responseBody?.utf8.count ?? 0) <= 32)
    #expect(entry.responseBody?.hasPrefix("[OMITTED:") == true)
  }

  @Test func configuredSessionsAreIsolatedAndUnconfiguredSessionsUnaffected() async throws {
    let server = try await server()
    defer { server.stop() }
    let sharedConfig = configuration(NetworkLoggingConfig(logHeaders: false))
    let first = URLSession(configuration: sharedConfig)
    NetworkLogger.enableLogging(for: sharedConfig, loggingConfig: NetworkLoggingConfig(logResponseBody: true))
    let second = URLSession(configuration: sharedConfig)
    NetworkLogger.disableLogging(for: sharedConfig)
    let plain = URLSession(configuration: sharedConfig)
    defer { first.invalidateAndCancel(); second.invalidateAndCancel(); plain.invalidateAndCancel() }
    try await withThrowingTaskGroup(of: Void.self) { group in
      group.addTask { _ = try await first.data(from: server.url("/first")) }
      group.addTask { _ = try await second.data(from: server.url("/second")) }
      group.addTask { _ = try await plain.data(from: server.url("/plain")) }
      group.addTask { _ = try await URLSession.shared.data(from: server.url("/shared")) }
      try await group.waitForAll()
    }
    let firstEntry = try #require(await entries(server.url("/first")).first)
    let secondEntry = try #require(await entries(server.url("/second")).first)
    #expect(firstEntry.headers == nil && firstEntry.responseBody == nil)
    #expect(secondEntry.responseHeaders != nil && secondEntry.responseBody != nil)
    #expect(await LogStorageActor.shared.getLogEntries().allSatisfy { $0.url != server.url("/plain").absoluteString })
    #expect(await LogStorageActor.shared.getLogEntries().allSatisfy { $0.url != server.url("/shared").absoluteString })
    #expect(URLSessionConfiguration.default.protocolClasses?.contains { $0 is ZeroBugsURLProtocol.Type } == false)
  }

  @Test func redirectHTTPAndTransportErrorsAndTimeoutAreDelivered() async throws {
    let server = try await server()
    defer { server.stop() }
    let session = URLSession(configuration: configuration())
    defer { session.invalidateAndCancel() }
    let (data, response) = try await session.data(from: server.url("/redirect"))
    #expect(data == LocalHTTPServer.payload)
    #expect((response as? HTTPURLResponse)?.statusCode == 200)
    let (_, failedResponse) = try await session.data(from: server.url("/error"))
    #expect((failedResponse as? HTTPURLResponse)?.statusCode == 503)
    await #expect(throws: (any Error).self) { try await session.data(from: server.url("/disconnect")) }
    var request = URLRequest(url: server.url("/hang"))
    request.timeoutInterval = 0.3
    await #expect { try await session.data(for: request) } throws: {
      ($0 as? URLError)?.code == .timedOut
    }
    let entry = try #require(await entries(server.url("/hang")).first)
    #expect(entry.error != nil)
    #expect(entry.requestBody == nil && entry.responseBody == nil)
  }

  @Test func cachesCookiesAndEphemeralIsolationUseCallerStores() async throws {
    let server = try await server()
    defer { server.stop() }
    let config = URLSessionConfiguration.ephemeral
    config.urlCache = URLCache(memoryCapacity: 4 * 1024 * 1024, diskCapacity: 0)
    NetworkLogger.enableLogging(for: config, loggingConfig: NetworkLoggingConfig())
    let session = URLSession(configuration: config)
    let separate = URLSession(configuration: configuration())
    defer { session.invalidateAndCancel(); separate.invalidateAndCancel() }
    _ = try await session.data(from: server.url("/cache"))
    // URLCache storage may finish asynchronously after client delivery.
    let deadline = Date().addingTimeInterval(3)
    while config.urlCache?.cachedResponse(for: URLRequest(url: server.url("/cache"))) == nil
      && Date() < deadline {
      try await Task.sleep(nanoseconds: 10_000_000)
    }
    #expect(config.urlCache?.cachedResponse(for: URLRequest(url: server.url("/cache"))) != nil)
    _ = try await session.data(from: server.url("/cache"))
    #expect(server.count("/cache") == 1)
    _ = try await session.data(from: server.url("/cookie"))
    let (cookie, _) = try await session.data(from: server.url("/echo-cookie"))
    #expect(String(decoding: cookie, as: UTF8.self) == "yes")
    let (otherCookie, _) = try await separate.data(from: server.url("/echo-cookie"))
    #expect(String(decoding: otherCookie, as: UTF8.self) == "no")
    #expect(config.urlCache?.diskCapacity == 0)
    #expect(HTTPCookieStorage.shared.cookies?.contains { $0.name == "zbfixture" } != true)
  }

  @Test func metadataDelegateUsesNativeTransferAndRealCounts() async throws {
    let server = try await server()
    defer { server.stop() }
    let delegate = ZeroBugsNetworkMetricsDelegate(configuration: NetworkLoggingConfig(
      logHeaders: true, logRequestBody: true, logResponseBody: true))
    let session = URLSession(configuration: .ephemeral, delegate: delegate, delegateQueue: nil)
    defer { session.invalidateAndCancel() }
    var request = URLRequest(url: server.url("/metrics?token=fixture-secret#fragment"))
    request.httpMethod = "POST"
    request.httpBody = LocalHTTPServer.payload
    let (data, _) = try await session.data(for: request)
    let entry = try #require(await entries(request.url!).first)
    #expect(entry.headers == nil && entry.requestBody == nil)
    #expect(entry.responseHeaders == nil && entry.responseBody == nil)
    #expect(entry.requestSize == Int64(LocalHTTPServer.payload.count))
    #expect(entry.responseSize == Int64(data.count))
    #expect(entry.responseStatus == 200)
    #expect((entry.duration ?? 0) > 0)
    #expect(entry.url?.contains("?") == false)
  }

  @Test func nativeMetricsPreservesCustomAuthRedirectAndCacheDelegates() async throws {
    let server = try await server()
    defer { server.stop() }
    let config = URLSessionConfiguration.ephemeral
    config.timeoutIntervalForResource = 5
    config.urlCache = URLCache(memoryCapacity: 4 * 1024 * 1024, diskCapacity: 0)
    let delegate = NativePolicyDelegate()
    let session = URLSession(configuration: config, delegate: delegate, delegateQueue: nil)
    defer { session.invalidateAndCancel() }
    let (_, redirect) = try await session.data(from: server.url("/redirect"))
    #expect((redirect as? HTTPURLResponse)?.statusCode == 302)
    #expect(server.count("/json") == 0)
    let (data, response) = try await session.data(from: server.url("/basic-auth"))
    #expect(data == LocalHTTPServer.payload)
    #expect((response as? HTTPURLResponse)?.statusCode == 200)
    // willCacheResponse is a data-delegate callback: use delegate data tasks,
    // not data(for:)'s completion-handler path.
    var completions = delegate.completions.makeAsyncIterator()
    session.dataTask(with: server.url("/cache")).resume()
    #expect(await completions.next() == true)
    session.dataTask(with: server.url("/cache")).resume()
    #expect(await completions.next() == true)
    #expect(server.count("/cache") == 2)
    let entry = try #require(await entries(server.url("/basic-auth")).first)
    #expect(entry.headers == nil && entry.requestBody == nil && entry.responseHeaders == nil)
  }

  @Test func manualEntriesPreserveExplicitSizesAndHonorFlags() async throws {
    for flag in 0..<8 {
      let config = NetworkLoggingConfig(
        logHeaders: flag & 1 != 0, logRequestBody: flag & 2 != 0, logResponseBody: flag & 4 != 0)
      let url = URL(string: "https://manual.example.test/\(flag)")!
      ZeroBugsReporter.logNetworkRequest(
        request: NetworkRequest(timestamp: Date(), method: "POST", url: url.absoluteString,
          headers: ["Authorization": "Bearer fixture-secret"], body: LocalHTTPServer.payload, size: 12345),
        response: NetworkResponse(body: LocalHTTPServer.payload, taskDuration: 0.75,
          statusCode: 200, headers: ["Set-Cookie": "fixture-secret"], size: 67890),
        loggingConfig: config)
      let entry = try #require(await entries(url).first)
      #expect(entry.requestSize == 12345 && entry.responseSize == 67890)
      #expect(entry.duration == 0.75)
      #expect((entry.headers != nil) == config.logHeaders)
      #expect((entry.requestBody != nil) == config.logRequestBody)
      #expect((entry.responseBody != nil) == config.logResponseBody)
      #expect(!String(decoding: try JSONEncoder().encode(entry), as: UTF8.self).contains("fixture-secret"))
    }
  }

  @Test func limitsDefaultsAndStructuredRedactionAreFailClosed() throws {
    let defaults = NetworkLoggingConfig()
    #expect(!defaults.logRequestBody && !defaults.logResponseBody)
    #expect(NetworkLoggingConfig(maxBodySize: -1).bodyLimit == 0)
    #expect(NetworkLoggingConfig(maxBodySize: .max).bodyLimit == 10000)
    let json = Data(
      #"{"password":123,"password_confirmation":"confirmation-secret","nested":{"access_token":["secret"]},"safe":"ok"}"#
        .utf8)
    let redacted = try #require(Sanitizer.body(json, limit: 1000))
    #expect(!redacted.contains("123") && !redacted.contains("secret"))
    #expect(!redacted.contains("confirmation-secret"))
    #expect(redacted.contains("ok"))
    #expect(Sanitizer.body(json, limit: 0) == nil)
    #expect((Sanitizer.body(json, limit: 3)?.utf8.count ?? 0) <= 3)
    #expect(Sanitizer.body(Data(#"{"password":"unterminated"#.utf8), limit: 1000) == nil)
    let headers = Sanitizer.extractHeaders(
      from: ["Authorization": "secret", "X-Long": "123456789"],
      configuration: NetworkLoggingConfig(maxHeaderValueLength: 3, maxHeadersCount: 1))
    #expect(headers?.count == 1)
    #expect(headers?.values.allSatisfy { $0.count <= 3 } == true)
    #expect(Sanitizer.sanitizeURL("https://user:password@example.test/path?anything=secret#secret")
      == "https://example.test/path")
    let unicode = Data(#"{"password":"s","safe":"👋👋"}"#.utf8)
    #expect((Sanitizer.body(unicode, limit: unicode.count)?.utf8.count ?? 0) <= unicode.count)
    let encodedForm = Data("%70assword=fixture%26secret&safe=visible".utf8)
    #expect(Sanitizer.body(encodedForm, limit: 1000)?.contains("secret") == false)
    #expect(Sanitizer.extractHeaders(from: [
      "Location": "https://user:password@example.test/path?credential=secret"
    ])?["Location"] == "https://example.test/path")
    let freeText = Sanitizer.redactSensitiveData(
      from: "Authorization: Basic dXNlcjpwYXNz; password=my secret, safe=visible")
    #expect(!freeText.contains("dXNlcjpwYXNz"))
    #expect(!freeText.contains("my secret"))
    #expect(freeText.contains("safe=visible"))
  }

  @Test func redactionCanBeExplicitlyDisabledWithoutDisablingBounds() throws {
    let config = NetworkLoggingConfig(
      logHeaders: true, logRequestBody: true, logResponseBody: true,
      redactSensitiveData: false, maxBodySize: 1000)
    let secret = "fixture-secret"
    let url = "https://user:password@example.test/path?token=\(secret)#fragment"
    let body = Data(#"{"password_confirmation":"fixture-secret"}"#.utf8)
    let entry = try #require(NetworkLoggerActor.makeEntry(
      request: NetworkRequest(
        timestamp: Date(), method: "POST", url: url,
        headers: ["Authorization": "Basic dXNlcjpwYXNz"], body: body, size: 41),
      response: NetworkResponse(
        body: body, taskDuration: 0.2, statusCode: 200,
        headers: ["Set-Cookie": "session=fixture-secret"], size: 41,
        error: NSError(
          domain: "fixture", code: 9,
          userInfo: [NSLocalizedDescriptionKey: "transport fixture-secret"])),
      configuration: config))
    #expect(entry.url == url)
    #expect(entry.headers?["Authorization"] == "Basic dXNlcjpwYXNz")
    #expect(entry.requestBody?.contains(secret) == true)
    #expect(entry.responseHeaders?["Set-Cookie"]?.contains(secret) == true)
    #expect(entry.responseBody?.contains(secret) == true)
    #expect(entry.error == "transport fixture-secret")

    let bounded = Sanitizer.body(
      Data(repeating: 65, count: 100), limit: 8, redacting: false)
    #expect((bounded?.utf8.count ?? 0) <= 8)
  }

  @Test func exclusionsBypassInterceptionAndBackgroundConfigurationIsUnchanged() async throws {
    let server = try await server()
    defer { server.stop() }
    let excluded = URLSession(configuration: configuration(
      NetworkLoggingConfig(excludedPaths: ["/excluded"])))
    defer { excluded.invalidateAndCancel() }
    let (data, _) = try await excluded.data(from: server.url("/excluded"))
    #expect(data == LocalHTTPServer.payload)
    #expect(await LogStorageActor.shared.getLogEntries().allSatisfy { $0.url != server.url("/excluded").absoluteString })
    let config = NetworkLoggingConfig(excludedDomains: ["LOCALHOST"])
    #expect(!config.includes(URL(string: "http://localhost/path")))
    let background = URLSessionConfiguration.background(withIdentifier: "ZeroBugs.fixture.background")
    NetworkLogger.enableLogging(for: background, loggingConfig: NetworkLoggingConfig())
    #expect(background.protocolClasses?.contains { $0 is ZeroBugsURLProtocol.Type } != true)
  }
}
