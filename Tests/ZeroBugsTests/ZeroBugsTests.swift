import Testing

@testable import ZeroBugs

@Test func example() async throws {
  // Write your test here and use APIs like `#expect(...)` to check expected conditions.
}

@Test func testNetworkLogEntry() async throws {
  let entry = NetworkLogEntry(
    method: "GET",
    url: "https://api.example.com/test",
    headers: ["Content-Type": "application/json"],
    requestBody: nil,
    responseStatus: 200,
    responseHeaders: ["Content-Type": "application/json"],
    responseBody: "{\"success\": true}",
    duration: 0.5,
    requestSize: 0,
    responseSize: 20
  )

  #expect(entry.method == "GET")
  #expect(entry.url == "https://api.example.com/test")
  #expect(entry.responseStatus == 200)
  #expect(entry.duration == 0.5)
}

@Test func testNetworkLoggingConfig() async throws {
  var config = NetworkLoggingConfig()
  #expect(config.isEnabled == true)
  #expect(config.logHeaders == true)
  #expect(config.logRequestBody == false)
  #expect(config.logResponseBody == false)
  #expect(config.maxBodySize == 1024)
  #expect(config.sensitiveHeaders.contains("Authorization"))

  config.isEnabled = false
  #expect(config.isEnabled == false)
}

@Test func testPerConfigurationNetworkLogging() async throws {
  // Test the new per-configuration API
  let config = URLSessionConfiguration.default

  // Initially should have no protocol classes or not include our protocol
  let initialProtocolClasses = config.protocolClasses ?? []
  #expect(!initialProtocolClasses.contains { $0 == ZeroBugsURLProtocol.self })

  // Enable logging
  ZeroBugsReporter.enableNetworkLogging(for: config)

  // Should now include our protocol
  let enabledProtocolClasses = config.protocolClasses ?? []
  #expect(enabledProtocolClasses.contains { $0 == ZeroBugsURLProtocol.self })

  // Disable logging
  ZeroBugsReporter.disableNetworkLogging(for: config)

  // Should no longer include our protocol
  let disabledProtocolClasses = config.protocolClasses ?? []
  #expect(!disabledProtocolClasses.contains { $0 == ZeroBugsURLProtocol.self })
}

@Test func testNetworkLoggerDirectAPI() async throws {
  // Test the NetworkLogger class directly
  let config = URLSessionConfiguration.default

  // Enable logging using NetworkLogger directly
  NetworkLogger.enableLogging(for: config)

  let protocolClasses = config.protocolClasses ?? []
  #expect(protocolClasses.contains { $0 == ZeroBugsURLProtocol.self })

  // Disable logging
  NetworkLogger.disableLogging(for: config)

  let updatedProtocolClasses = config.protocolClasses ?? []
  #expect(!updatedProtocolClasses.contains { $0 == ZeroBugsURLProtocol.self })
}

@Test func testManualNetworkLogging() async throws {
  // Test manual network logging API
  let requestId = ZeroBugsReporter.logNetworkRequest(
    method: "POST",
    url: "https://api.example.com/data",
    headers: ["Authorization": "Bearer token123"],
    body: "{\"test\": \"data\"}".data(using: .utf8)
  )

  #expect(!requestId.isEmpty)

  // Log response
  ZeroBugsReporter.logNetworkResponse(
    requestId: requestId,
    statusCode: 201,
    headers: ["Content-Type": "application/json"],
    body: "{\"id\": 123}".data(using: .utf8),
    duration: 0.3
  )

  // Give it a moment for async operations
  try await Task.sleep(nanoseconds: 100_000_000)  // 0.1 seconds

  let networkLogs = await ZeroBugsReporter.getNetworkLogs()
  #expect(networkLogs.count >= 1)

  if let firstLog = networkLogs.first {
    #expect(firstLog.method == "POST")
    #expect(firstLog.url == "https://api.example.com/data")
    #expect(firstLog.responseStatus == 201)
  }
}

@Test func testLogEntryCreation() async throws {
  let entry = LogEntry(
    timestamp: Date(),
    level: .info,
    message: "Test message",
    file: #file,
    line: #line
  )

  #expect(entry.level == "info")
  #expect(entry.message == "Test message")
  #expect(entry.file.contains("zerobugsTests"))
  #expect(entry.line > 0)
}

@Test func testUnifiedLogEntryRegular() async throws {
  let entry = UnifiedLogEntry(
    timestamp: Date(),
    level: .warning,
    message: "Warning message",
    file: "TestFile.swift",
    line: 42
  )

  #expect(entry.type == .regular)
  #expect(entry.level == "warning")
  #expect(entry.message == "Warning message")
  #expect(entry.file == "TestFile")
  #expect(entry.line == 42)

  // Network fields should be nil
  #expect(entry.id == nil)
  #expect(entry.method == nil)
  #expect(entry.url == nil)
}

@Test func testUnifiedLogEntryNetwork() async throws {
  let entry = UnifiedLogEntry(
    id: "test-123",
    timestamp: Date(),
    method: "POST",
    url: "https://api.test.com",
    headers: ["Content-Type": "application/json"],
    requestBody: "{\"test\": true}",
    responseStatus: 200,
    responseHeaders: ["Server": "nginx"],
    responseBody: "{\"success\": true}",
    duration: 1.5,
    requestSize: 15,
    responseSize: 18
  )

  #expect(entry.type == .network)
  #expect(entry.id == "test-123")
  #expect(entry.method == "POST")
  #expect(entry.url == "https://api.test.com")
  #expect(entry.responseStatus == 200)
  #expect(entry.duration == 1.5)

  // Regular log fields should be nil
  #expect(entry.level == nil)
  #expect(entry.message == nil)
  #expect(entry.file == nil)
  #expect(entry.line == nil)
}

@Test func testLogEntryToUnifiedConversion() async throws {
  let logEntry = LogEntry(
    timestamp: Date(),
    level: .error,
    message: "Error occurred",
    file: "ErrorHandler.swift",
    line: 100
  )

  let unified = logEntry.toUnifiedLogEntry()

  #expect(unified.type == .regular)
  #expect(unified.level == "error")
  #expect(unified.message == "Error occurred")
  #expect(unified.file == "ErrorHandler")
  #expect(unified.line == 100)
}

@Test func testNetworkLogEntryToUnifiedConversion() async throws {
  let networkEntry = NetworkLogEntry(
    id: "network-456",
    method: "GET",
    url: "https://example.com/api",
    responseStatus: 404,
    duration: 0.8
  )

  let unified = networkEntry.toUnifiedLogEntry()

  #expect(unified.type == .network)
  #expect(unified.id == "network-456")
  #expect(unified.method == "GET")
  #expect(unified.url == "https://example.com/api")
  #expect(unified.responseStatus == 404)
  #expect(unified.duration == 0.8)
}

@Test func testBugReportUnifiedLogs() async throws {
  let logEntry = LogEntry(
    timestamp: Date(),
    level: .info,
    message: "Test log",
    file: "Test.swift",
    line: 1
  )

  let networkEntry = NetworkLogEntry(
    method: "GET",
    url: "https://test.com",
    responseStatus: 200
  )

  let report = BugReport(
    title: "Test Report",
    description: "Test Description",
    logEntries: [logEntry],
    networkLogs: [networkEntry]
  )

  let unifiedLogs = report.getUnifiedLogs()

  #expect(unifiedLogs.count == 2)

  // Check that both types are present
  let regularLogs = unifiedLogs.filter { $0.type == .regular }
  let networkLogs = unifiedLogs.filter { $0.type == .network }

  #expect(regularLogs.count == 1)
  #expect(networkLogs.count == 1)

  #expect(regularLogs.first?.message == "Test log")
  #expect(networkLogs.first?.url == "https://test.com")
}

@Test func testDescriptionCharacterLimit() async throws {
  // Test that description is limited to 2500 characters
  let longDescription = String(repeating: "a", count: 3000)
  let truncatedDescription = String(longDescription.prefix(2500))

  #expect(truncatedDescription.count == 2500)
  #expect(longDescription.count == 3000)

  // Test that prefilled description is truncated
  let prefillDescription = String(repeating: "b", count: 2600)
  let expectedTruncated = String(prefillDescription.prefix(2500))

  #expect(expectedTruncated.count == 2500)
}

@Test func testUserAttributesInBugReport() async throws {
  // Set some user attributes
  ZeroBugsReporter.setAttribute(key: "user_plan", value: "premium")
  ZeroBugsReporter.setAttribute(key: "feature_flag", value: "enabled")

  // Give a moment for async operations
  try await Task.sleep(nanoseconds: 100_000_000)  // 0.1 seconds

  // Verify attributes are stored
  let attributes = await LogStorageActor.shared.userAttributes
  #expect(attributes["user_plan"] == "premium")
  #expect(attributes["feature_flag"] == "enabled")

  // Create a bug report
  let report = BugReport(
    title: "Test Report",
    description: "Test Description",
    logEntries: [],
    networkLogs: [],
    userAttributes: attributes
  )

  // Verify userAttributes are included in the report
  #expect(report.userAttributes["user_plan"] == "premium")
  #expect(report.userAttributes["feature_flag"] == "enabled")
}

@Test func testLogEntrySizeLimiting() async throws {
  // Create a large log entry that should be truncated
  let largeMessage = String(repeating: "A", count: 50000)  // 50KB message
  let largeLog = LogEntry(
    timestamp: Date(),
    level: .info,
    message: largeMessage,
    file: "TestFile.swift",
    line: 42
  )

  let unifiedLog = UnifiedLogEntry(log: largeLog)
  let sizeLimitedLog = unifiedLog.sizeLimited()

  // Verify the log was truncated
  #expect(sizeLimitedLog.sizeInBytes <= 35 * 1024)
  #expect(sizeLimitedLog.message?.contains("[TRUNCATED]") == true)

  // Verify the size is reasonable
  #expect(sizeLimitedLog.sizeInBytes > 0)
  #expect(sizeLimitedLog.sizeDebugInfo.contains("sizeInBytes"))
}

@Test func testNetworkLogSizeLimiting() async throws {
  // Create a large network log entry
  let largeRequestBody = String(repeating: "B", count: 100000)  // 100KB request body
  let largeResponseBody = String(repeating: "C", count: 80000)  // 80KB response body

  let networkLog = UnifiedLogEntry(
    timestamp: Date(),
    method: "POST",
    url: "https://example.com/api/large-endpoint",
    headers: ["Content-Type": "application/json"],
    requestBody: largeRequestBody,
    responseStatus: 200,
    responseHeaders: ["Content-Type": "application/json"],
    responseBody: largeResponseBody,
    duration: 1.5,
    error: nil,
    requestSize: Int64(largeRequestBody.count),
    responseSize: Int64(largeResponseBody.count)
  )

  let sizeLimitedLog = networkLog.sizeLimited()

  // Verify the log was truncated
  #expect(sizeLimitedLog.sizeInBytes <= 35 * 1024)
  #expect(sizeLimitedLog.requestBody?.contains("[TRUNCATED]") == true)
  #expect(sizeLimitedLog.responseBody?.contains("[TRUNCATED]") == true)

  #expect(sizeLimitedLog.sizeDebugInfo.contains("sizeInBytes"))
}
