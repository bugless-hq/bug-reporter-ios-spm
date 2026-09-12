import Foundation

struct NetworkLogEntry: Codable, Sendable {
  let timestamp: String
  let method: String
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

  init(
    timestamp: Date = Date(),
    method: String,
    url: String?,
    headers: [String: String]? = nil,
    requestBody: String? = nil,
    responseStatus: Int? = nil,
    responseHeaders: [String: String]? = nil,
    responseBody: String? = nil,
    duration: TimeInterval? = nil,
    error: String? = nil,
    requestSize: Int64? = nil,
    responseSize: Int64? = nil
  ) {
    self.timestamp = DateFormatter.iso8601.string(from: timestamp)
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

  // Convert to unified log entry
  func toUnifiedLogEntry() -> UnifiedLogEntry {
    return UnifiedLogEntry(
      timestamp: timestamp,
      type: .network,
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
}

public struct NetworkResponse: Sendable {
  public let body: Data
  public let taskDuration: TimeInterval
  public let statusCode: Int
  public let headers: [String: String]
  public let size: Int64
  public let error: Error?

  public init(body: Data, taskDuration: TimeInterval, statusCode: Int, headers: [String : String], size: Int64, error: Error? = nil) {
    self.body = body
    self.taskDuration = taskDuration
    self.statusCode = statusCode
    self.headers = headers
    self.size = size
    self.error = error
  }
}

public struct NetworkRequest: Sendable {
  public let timestamp: Date
  public let method: String?
  public let url: String?
  public let headers: [String: String]?
  public let body: Data?
  public let size: Int64

  public init(timestamp: Date, method: String?, url: String?, headers: [String : String]?, body: Data?, size: Int64) {
    self.timestamp = timestamp
    self.method = method
    self.url = url
    self.headers = headers
    self.body = body
    self.size = size
  }
}
