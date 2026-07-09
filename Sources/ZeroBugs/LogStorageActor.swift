import Foundation

@globalActor
actor LogStorageActor {
  static let shared = LogStorageActor()

  private var logEntries: [UnifiedLogEntry] = []
  private let maxLogMessages = 750

  func addLogEntry(_ entry: UnifiedLogEntry) {
    logEntries.append(entry)

    // Trim if needed
    if logEntries.count > maxLogMessages {
      let itemsToRemove = logEntries.count - maxLogMessages
      logEntries.removeFirst(itemsToRemove)
    }
  }

  func getLogEntries() -> [UnifiedLogEntry] {
    return logEntries
  }

  func clear() {
    logEntries.removeAll()
  }
}
