import Foundation
import OSLog
import Darwin

/// Both capture sources are disabled until explicitly enabled by the host app.
public struct LogCaptureConfiguration: Sendable {
  /// Collects current-process Apple unified log entries.
  public var collectAppleLogs = false
  /// Captures text written to standard output.
  public var captureStandardOutput = false
  /// Captures text written to standard error.
  public var captureStandardError = false
  /// Best-effort credential redaction. Disable only when the host app explicitly
  /// accepts retaining and uploading unredacted diagnostic content.
  public var redactSensitiveData = true
  /// Maximum age, in seconds, of Apple log entries to collect.
  public var lookback: TimeInterval = 300
  /// Maximum number of automatically captured entries to retain.
  public var maxEntries = 200
  /// Maximum total bytes of automatically captured entries to retain.
  public var maxBytes = 256 * 1024
  /// Apple log subsystems to include, or all subsystems when empty.
  public var subsystems: Set<String> = []
  /// Apple log categories to include, or all categories when empty.
  public var categories: Set<String> = []
  /// Log levels eligible for automatic capture.
  public var levels: Set<LogLevel> = [.debug, .info, .warning, .error, .critical]
  /// Called on the capture queue. Return nil to omit a message. Must not log.
  public var filter: @Sendable (String) -> String? = { $0 }
  /// Creates a configuration with automatic capture disabled.
  public init() {}

  func acceptsApple(subsystem: String, category: String) -> Bool {
    (subsystems.isEmpty || subsystems.contains(subsystem))
      && (categories.isEmpty || categories.contains(category))
  }
}

struct CapturedMessage: Sendable {
  var date: Date
  var level: LogLevel
  var message: String
  var source: String
}

struct CaptureBuffer {
  var entries: [CapturedMessage] = []
  mutating func append(_ entry: CapturedMessage, configuration: LogCaptureConfiguration) {
    guard configuration.levels.contains(entry.level),
      let filtered = configuration.filter(entry.message) else { return }
    var safe = entry
    // Bound each entry before retaining it, even if the custom filter expands it.
    let bounded = String(filtered.prefix(4000))
    safe.message = configuration.redactSensitiveData ? Self.redact(bounded) : bounded
    safe.source = String(safe.source.prefix(256))
    entries.append(safe)
    entries.sort { $0.date < $1.date }
    let count = min(max(configuration.maxEntries, 0), 750)
    let bytes = min(max(configuration.maxBytes, 0), 1024 * 1024)
    while entries.count > count || entries.reduce(0, { $0 + $1.message.utf8.count + $1.source.utf8.count }) > bytes {
      entries.removeFirst()
    }
  }

  static func redact(_ message: String) -> String {
    let patterns = [
      #"(?i)\b(?:Bearer|Basic)\s+[^\s\"',;]+"#,
      #"(?i)\b[a-z0-9_.-]*(?:authorization|cookie|password|secret|token|api[_-]?key|x-zerobugs-project-key)[a-z0-9_.-]*[\"']?\s*[:=]\s*(?:\"[^\"]*\"|'[^']*'|[^\s,;]+)"#,
      #"\bzb_pk_[A-Za-z0-9_-]+"#
    ]
    return patterns.reduce(message) { value, pattern in
      value.replacingOccurrences(of: pattern, with: "[REDACTED]", options: .regularExpression)
    }
  }
}

/// All mutable state and stream ownership are confined to queue.
final class AutomaticLogCapture: @unchecked Sendable {
  static let shared = AutomaticLogCapture()
  private let queue = DispatchQueue(label: "com.zerobugs.log-capture", qos: .utility)
  private var configuration = LogCaptureConfiguration()
  private var buffer = CaptureBuffer()
  private var streams: [ConsoleStream] = []
  private var enabledAt = Date()

  func configure(_ configuration: LogCaptureConfiguration) {
    queue.sync {
      streams.forEach { $0.stop() }
      streams.removeAll()
      self.configuration = configuration
      buffer = CaptureBuffer()
      enabledAt = Date()
      for (fd, enabled, source) in [(STDOUT_FILENO, configuration.captureStandardOutput, "stdout"),
                                    (STDERR_FILENO, configuration.captureStandardError, "stderr")] where enabled {
        if let stream = ConsoleStream(fd: fd, queue: queue, receive: { [weak self] message in
          guard let self else { return }
          self.buffer.append(.init(date: Date(), level: source == "stderr" ? .error : .info,
                                   message: message, source: source), configuration: self.configuration)
        }) { streams.append(stream) }
      }
    }
  }

  func clear() {
    queue.sync {
      streams.forEach { $0.discardPending() }
      buffer = CaptureBuffer()
      enabledAt = Date()
    }
  }

  func snapshot() async -> [UnifiedLogEntry] {
    await withCheckedContinuation { continuation in
      queue.async {
        self.streams.forEach { $0.flushPartial() }
        let config = self.configuration
        let lookback = config.lookback.isFinite ? min(max(config.lookback, 0), 3600) : 300
        let cutoff = max(self.enabledAt, Date().addingTimeInterval(-lookback))
        var result = CaptureBuffer()
        for entry in self.buffer.entries where entry.date >= cutoff {
          // Entries were filtered before storage; do not run host filters twice.
          var alreadyFiltered = config
          alreadyFiltered.filter = { $0 }
          result.append(entry, configuration: alreadyFiltered)
        }
        if config.collectAppleLogs {
          // A fresh bounded snapshot prevents retry accumulation. OSLogStore may
          // expose fewer entries than requested; missing logs never block reports.
          do {
            let store = try OSLogStore(scope: .currentProcessIdentifier)
            let entries = try store.getEntries(at: store.position(date: cutoff))
            for case let entry as OSLogEntryLog in entries {
              guard entry.date >= cutoff,
                config.acceptsApple(subsystem: entry.subsystem, category: entry.category) else { continue }
              let level: LogLevel
              switch entry.level {
              case .debug: level = .debug
              case .error: level = .error
              case .fault: level = .critical
              default: level = .info
              }
              result.append(.init(date: entry.date, level: level, message: entry.composedMessage,
                                  source: "apple:\(entry.subsystem):\(entry.category)"), configuration: config)
            }
          } catch { /* Diagnostic collection is best effort. Never log recursively. */ }
        }
        continuation.resume(returning: result.entries.sorted { $0.date < $1.date }.map {
          UnifiedLogEntry(log: LogEntry(timestamp: $0.date, level: $0.level,
                                       message: $0.message, file: $0.source, line: 0))
        })
      }
    }
  }
}

/// Newline framing retains split UTF-8 sequences and caps unterminated lines.
struct ConsoleLines {
  var pending = Data()
  var dropping = false
  mutating func consume(_ data: Data) -> [String] {
    var lines: [String] = []
    for byte in data {
      if byte == 10 {
        if !pending.isEmpty { lines.append(String(decoding: pending, as: UTF8.self)) }
        pending.removeAll(keepingCapacity: true)
        dropping = false
      } else if !dropping {
        if pending.count < 8192 { pending.append(byte) } else { dropping = true }
      }
    }
    return lines
  }
  mutating func flush() -> String? {
    guard !pending.isEmpty else { return nil }
    defer { pending.removeAll(keepingCapacity: true) }
    return String(decoding: pending, as: UTF8.self)
  }
}

final class ConsoleStream: @unchecked Sendable {
  private let fd: Int32
  private let original: Int32
  private let readFD: Int32
  private let source: DispatchSourceRead
  private let receive: (String) -> Void
  private var lines = ConsoleLines()
  private var stopped = false

  init?(fd: Int32, queue: DispatchQueue, receive: @escaping (String) -> Void) {
    self.fd = fd
    self.receive = receive
    original = dup(fd)
    guard original >= 0 else { return nil }
    var descriptors: [Int32] = [0, 0]
    guard pipe(&descriptors) == 0 else { close(original); return nil }
    readFD = descriptors[0]
    _ = fcntl(readFD, F_SETFL, O_NONBLOCK)
    guard dup2(descriptors[1], fd) >= 0 else {
      close(original); close(readFD); close(descriptors[1]); return nil
    }
    close(descriptors[1])
    source = DispatchSource.makeReadSource(fileDescriptor: readFD, queue: queue)
    source.setEventHandler { [weak self] in
      guard let self, !self.stopped else { return }
      self.drain()
    }
    let readDescriptor = readFD
    source.setCancelHandler { close(readDescriptor) }
    source.resume()
  }

  private func drain() {
    var bytes = [UInt8](repeating: 0, count: 4096)
    while true {
      let count = read(readFD, &bytes, bytes.count)
      guard count > 0 else { break }
      // Forward unchanged bytes directly to the saved descriptor, bypassing capture.
      bytes.withUnsafeBytes { pointer in
        var offset = 0
        while offset < count {
          let written = write(original, pointer.baseAddress!.advanced(by: offset), count - offset)
          if written < 0 && errno == EINTR { continue }
          guard written > 0 else { break }
          offset += written
        }
      }
      lines.consume(Data(bytes.prefix(count))).forEach(receive)
    }
  }
  func flushPartial() { drain(); if let message = lines.flush() { receive(message) } }
  func discardPending() { drain(); lines = ConsoleLines() }
  func stop() {
    guard !stopped else { return }
    stopped = true
    _ = dup2(original, fd)
    flushPartial()
    source.cancel()
    close(original)
  }
}
