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

/// Severity assigned to a captured diagnostic message.
public enum LogLevel: String, Sendable, Codable {
  /// Diagnostic information useful during development.
  case debug
  /// General runtime information.
  case info
  /// A recoverable condition that may need attention.
  case warning
  /// A failed operation.
  case error = "err"
  /// A severe failure requiring immediate attention.
  case critical = "crit"

}
