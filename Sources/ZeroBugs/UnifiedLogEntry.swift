import Foundation

/// Kind of diagnostic entry stored with a report.
public enum LogEntryType: String, Codable, Sendable {
  /// Application log message.
  case regular = "regular"
  /// Network request and response metadata.
  case network = "network"
}

/// Encoded diagnostic entry attached to a report.
public struct UnifiedLogEntry: Codable, Sendable {
  // MARK: - Constants

  private static let maxEntrySizeBytes = 35 * 1024  // 35KB
  private static let maxMessageLength = 5000
  private static let maxBodyLength = 10000

  // MARK: - Properties

  /// ISO-8601 timestamp for the entry.
  public let timestamp: String
  /// Diagnostic entry kind.
  public let type: LogEntryType

  // Regular log fields
  /// Severity for a regular log entry.
  public let level: LogLevel?
  /// Message for a regular log entry.
  public let message: String?
  /// Source filename for a regular log entry.
  public let file: String?
  let line: UInt?

  // Network log fields
  let method: String?
  let url: String?
  let headers: [String: String]?
  let requestBody: String?
  let responseStatus: Int?
  let responseHeaders: [String: String]?
  let responseBody: String?
  let duration: TimeInterval?
  let error: String?
  let requestSize: Int64?
  let responseSize: Int64?

  // MARK: - Codable Keys

  private enum CodingKeys: String, CodingKey {
    case url
    case timestamp = "ts"
    case type = "ty"
    case level = "lvl"
    case message = "msg"
    case file = "fl"
    case line = "ln"
    case method = "mtd"
    case responseStatus = "res"
    case duration = "dur"
    case error = "err"
    case requestBody = "rqbd"
    case headers = "rqhd"
    case responseHeaders = "rshd"
    case responseBody = "rsbd"
    case requestSize = "rqsz"
    case responseSize = "rpsz"
  }

  init(
    timestamp: String,
    type: LogEntryType,
    level: LogLevel? = nil,
    message: String? = nil,
    file: String? = nil,
    line: UInt? = nil,
    method: String? = nil,
    url: String? = nil,
    headers: [String : String]? = nil,
    requestBody: String? = nil,
    responseStatus: Int? = nil,
    responseHeaders: [String : String]? = nil,
    responseBody: String? = nil,
    duration: TimeInterval? = nil,
    error: String? = nil,
    requestSize: Int64? = nil,
    responseSize: Int64? = nil
  ) {
   self.timestamp = timestamp
   self.type = type
   self.level = level
   self.message = message
   self.file = file
   self.line = line
   self.method = method
   self.url = url
   self.headers = headers
   self.requestBody = requestBody
   self.responseStatus = responseStatus
   self.responseHeaders = responseHeaders
   self.responseBody = responseBody
   self.duration = duration
   self.error = error
   self.requestSize = requestSize
   self.responseSize = responseSize
 }

  init(capturedMessage: CapturedMessage) {
    self.init(
      timestamp: DateFormatter.iso8601.string(from: capturedMessage.date),
      type: .regular,
      level: capturedMessage.level,
      message: capturedMessage.message,
      file: capturedMessage.source,
      line: 0
    )
  }

  /// Returns a copy truncated to the SDK entry-size limit.
  public func sizeLimited() -> UnifiedLogEntry {
    guard let size = calculateSize() else {
      return self
    }
    if size <= Self.maxEntrySizeBytes {
      return self
    }
    return truncateToFit()
  }

  /// Indicates whether the encoded entry fits the SDK size limit.
  public var isWithinSizeLimit: Bool {
    guard let size = calculateSize() else { return true }
    return size <= Self.maxEntrySizeBytes
  }

  // MARK: - Size Calculation

  /// Calculate the approximate JSON size of this log entry
  private func calculateSize() -> Int? {
    let encoder = JSONEncoder()
    do {
      let data = try encoder.encode(self)
      return data.count
    } catch {
      return nil
    }
  }

  /// Truncate the log entry to fit within size limits
  private func truncateToFit() -> UnifiedLogEntry {
    var truncated = self

    // First, truncate the largest fields that are most likely to cause size issues
    if let requestBody = truncated.requestBody, requestBody.count > Self.maxBodyLength {
      truncated = truncated.withTruncatedRequestBody()
    }

    if let responseBody = truncated.responseBody, responseBody.count > Self.maxBodyLength {
      truncated = truncated.withTruncatedResponseBody()
    }

    if let message = truncated.message, message.count > Self.maxMessageLength {
      truncated = truncated.withTruncatedMessage()
    }

    return truncated
  }

  // MARK: - Truncation Helper Methods

  private func withTruncatedRequestBody() -> UnifiedLogEntry {
    guard let requestBody = requestBody else { return self }
    let truncated = String(requestBody.prefix(Self.maxBodyLength))
    return UnifiedLogEntry(
      timestamp: timestamp,
      type: type,
      level: level,
      message: message,
      file: file,
      line: line,
      method: method,
      url: url,
      headers: headers,
      requestBody: truncated + " [TRUNCATED]",
      responseStatus: responseStatus,
      responseHeaders: responseHeaders,
      responseBody: responseBody,
      duration: duration,
      error: error,
      requestSize: requestSize,
      responseSize: responseSize
    )
  }

  private func withTruncatedResponseBody() -> UnifiedLogEntry {
    guard let responseBody = responseBody else { return self }
    let truncated = String(responseBody.prefix(Self.maxBodyLength))
    return UnifiedLogEntry(
      timestamp: timestamp,
      type: type,
      level: level,
      message: message,
      file: file,
      line: line,
      method: method,
      url: url,
      headers: headers,
      requestBody: requestBody,
      responseStatus: responseStatus,
      responseHeaders: responseHeaders,
      responseBody: truncated + " [TRUNCATED]",
      duration: duration,
      error: error,
      requestSize: requestSize,
      responseSize: responseSize
    )
  }

  private func withTruncatedMessage() -> UnifiedLogEntry {
    guard let message = message else { return self }
    let truncated = String(message.prefix(Self.maxMessageLength))
    return UnifiedLogEntry(
      timestamp: timestamp,
      type: type,
      level: level,
      message: truncated + " [TRUNCATED]",
      file: file,
      line: line,
      method: method,
      url: url,
      headers: headers,
      requestBody: requestBody,
      responseStatus: responseStatus,
      responseHeaders: responseHeaders,
      responseBody: responseBody,
      duration: duration,
      error: error,
      requestSize: requestSize,
      responseSize: responseSize
    )
  }

  // MARK: - Initializers



  init(networkLog: NetworkLogEntry) {
    self.timestamp = networkLog.timestamp
    self.type = .network
    self.method = networkLog.method
    self.url = networkLog.url
    self.headers = networkLog.headers
    self.requestBody = networkLog.requestBody
    self.responseStatus = networkLog.responseStatus
    self.responseHeaders = networkLog.responseHeaders
    self.responseBody = networkLog.responseBody
    self.duration = networkLog.duration
    self.error = networkLog.error
    self.requestSize = networkLog.requestSize
    self.responseSize = networkLog.responseSize

    // Regular log fields are nil for network logs
    self.level = nil
    self.message = nil
    self.file = nil
    self.line = nil
  }

  init(log: LogEntry) {
    self.timestamp = log.timestamp
    self.type = .regular
    self.level = log.level
    self.message = log.message
    self.file = log.file
    self.line = log.line

    // Network fields are nil for regular logs
    self.method = nil
    self.url = nil
    self.headers = nil
    self.requestBody = nil
    self.responseStatus = nil
    self.responseHeaders = nil
    self.responseBody = nil
    self.duration = nil
    self.error = nil
    self.requestSize = nil
    self.responseSize = nil
  }
}
