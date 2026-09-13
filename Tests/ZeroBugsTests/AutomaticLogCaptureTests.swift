import Foundation
import Testing
import Darwin
@testable import ZeroBugs

struct AutomaticLogCaptureTests {
  @Test func appleFiltersMustBothMatch() {
    var config = LogCaptureConfiguration()
    #expect(config.acceptsApple(subsystem: "app", category: "sync"))
    config.subsystems = ["app"]
    config.categories = ["sync"]
    #expect(config.acceptsApple(subsystem: "app", category: "sync"))
    #expect(!config.acceptsApple(subsystem: "other", category: "sync"))
    #expect(!config.acceptsApple(subsystem: "app", category: "auth"))
  }

  @Test func newestEntriesSurviveWhenAppleHistoryArrivesAfterConsole() {
    var config = LogCaptureConfiguration()
    config.maxEntries = 1
    var buffer = CaptureBuffer()
    buffer.append(.init(date: Date(timeIntervalSince1970: 20), level: .info, message: "console", source: "stdout"), configuration: config)
    buffer.append(.init(date: Date(timeIntervalSince1970: 10), level: .info, message: "apple", source: "apple"), configuration: config)
    #expect(buffer.entries.map(\.message) == ["console"])
  }

  @Test func disabledCollectionAndReconfigurationAreEmpty() async {
    let capture = AutomaticLogCapture()
    capture.configure(LogCaptureConfiguration())
    #expect(await capture.snapshot().isEmpty)
    capture.clear()
    capture.configure(LogCaptureConfiguration())
    #expect(await capture.snapshot().isEmpty)
  }

  @Test func splitUTF8AndPartialLines() {
    var lines = ConsoleLines()
    let bytes = Array("hello 🐛\nlast".utf8)
    #expect(lines.consume(Data(bytes.prefix(8))).isEmpty)
    #expect(lines.consume(Data(bytes.dropFirst(8))) == ["hello 🐛"])
    #expect(lines.flush() == "last")
    #expect(lines.flush() == nil)
  }

  @Test func unterminatedLinesAreBoundedAndRecoverAtNewline() {
    var lines = ConsoleLines()
    #expect(lines.consume(Data(repeating: 65, count: 100_000)).isEmpty)
    #expect(lines.pending.count == 8192)
    let result = lines.consume(Data("\nok\n".utf8))
    #expect(result.map(\.count) == [8192, 2])
  }

  @Test func filtersRedactionAndLimitsApplyBeforeRetention() {
    var config = LogCaptureConfiguration()
    config.maxEntries = 2
    config.maxBytes = 100
    config.filter = { $0 == "omit" ? nil : $0 }
    var buffer = CaptureBuffer()
    for text in ["old", "omit", "token=secret-value", "new"] {
      buffer.append(.init(date: Date(), level: .info, message: text, source: "stdout"), configuration: config)
    }
    #expect(buffer.entries.map(\.message) == ["[REDACTED]", "new"])
    config.levels = [.error]
    buffer.append(.init(date: Date(), level: .debug, message: "ignored", source: "stdout"), configuration: config)
    #expect(buffer.entries.count == 2)
    config.maxBytes = 0
    buffer.append(.init(date: Date(), level: .error, message: "error", source: "stderr"), configuration: config)
    #expect(buffer.entries.isEmpty)
  }

  @Test func redactionCoversReviewedCredentialFormatsAndCanBeDisabled() {
    let credentials = [
      "access_token=fixture-secret",
      "Authorization: Basic dXNlcjpwYXNz",
      #"password_confirmation="fixture-password""#,
    ]
    var config = LogCaptureConfiguration()
    var protected = CaptureBuffer()
    for credential in credentials {
      protected.append(.init(
        date: Date(), level: .info, message: credential, source: "stdout"
      ), configuration: config)
    }
    let protectedText = protected.entries.map(\.message).joined(separator: "\n")
    #expect(!protectedText.contains("fixture-secret"))
    #expect(!protectedText.contains("dXNlcjpwYXNz"))
    #expect(!protectedText.contains("fixture-password"))

    config.redactSensitiveData = false
    var unredacted = CaptureBuffer()
    for credential in credentials {
      unredacted.append(.init(
        date: Date(), level: .info, message: credential, source: "stdout"
      ), configuration: config)
    }
    #expect(unredacted.entries.map(\.message) == credentials)
  }

  @Test func capturedSourcePreservesAppleSubsystemAndCategory() {
    let source = "apple:com.example.app:network"
    let entry = UnifiedLogEntry(capturedMessage: .init(
      date: Date(), level: .info, message: "message", source: source
    ))
    #expect(entry.file == source)
  }

  @Test func streamPreservesOutputAndRestoresDescriptor() throws {
    let originalPipe = Pipe()
    let descriptor = dup(originalPipe.fileHandleForWriting.fileDescriptor)
    defer { close(descriptor) }
    let queue = DispatchQueue(label: "capture-test")
    // Exercise a private descriptor so concurrent tests' stdout is unaffected.
    try queue.sync {
      var received: [String] = []
      let stream = try #require(ConsoleStream(fd: descriptor, queue: queue) { received.append($0) })
      _ = "first\n".withCString { write(descriptor, $0, 6) }
      stream.flushPartial()
      #expect(received == ["first"])
      stream.stop()
      stream.stop()
      _ = "after\n".withCString { write(descriptor, $0, 6) }
      let forwarded = originalPipe.fileHandleForReading.readData(ofLength: 12)
      #expect(String(decoding: forwarded, as: UTF8.self) == "first\nafter\n")
      #expect(received == ["first"])
    }
  }
}
