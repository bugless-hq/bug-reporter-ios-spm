import Foundation

struct LogEntry: Codable, Sendable {
  let timestamp: String
  let level: LogLevel
  let message: String
  let file: String
  let line: UInt

  init(
    timestamp: Date,
    level: LogLevel,
    message: String,
    file: String,
    line: UInt
  ) {
    self.timestamp = DateFormatter.iso8601.string(from: timestamp)
    self.level = level
    self.message = message
    // Extract just the filename without extension
    let filename = NSString(string: file).lastPathComponent
    self.file = (filename as NSString).deletingPathExtension
    self.line = line
  }
}

// MARK: - Bug Report Model

public enum LogLevel: String, Sendable, Codable {
  case debug
  case info
  case warning
  case error = "err"
  case critical = "crit"

}
