import SwiftUI
import UIKit

/// Configures ZeroBugs and presents the in-app report flow.
public class ZeroBugsReporter {
  /// Tint used by subsequently presented report sheets. Set on the main actor.
  @MainActor public static var accentColor: Color = .blue
  /// Set already-localized host strings; nil uses the SDK's localized defaults.
  @MainActor public static var successTitle: String?
  @MainActor public static var successSubtitle: String?
  /// Language used by future report sheets; nil follows the app's selected language.
  @MainActor public static var locale: Locale? {
    get { ZeroBugsStrings.localeStore.current }
    set { ZeroBugsStrings.localeStore.set(newValue) }
  }

  private static let reportIngestionURL = URL(
    string: "https://zerobugs-api-production.up.railway.app/api/reports"
  )!
  private static let configurationStore = ReporterConfigurationStore()
  static let reporterEmailStore = ReporterEmailStore()

  private init() {}

  /// Configures the SDK with the project's app token.
  public static func configure(sdkToken: String) {
    configurationStore.set(sdkToken: sdkToken)
  }

  /// Prefills future report forms, or clears the email when passed nil.
  public static func set(userEmail: String?) {
    reporterEmailStore.set(userEmail)
  }

  /// Sets or removes a custom reporter attribute.
  public static func setAttribute(key: String, value: String?) {
    Task {
      await MetadataStorageActor.shared.setAttribute(key: key, value: value)
    }
  }

  /// Sets an asynchronous provider for report attachments.
  public static func set(gatherAttachmentsBlock: @Sendable @escaping () async -> [Attachment]) {
    Task {
      await MetadataStorageActor.shared.set(gatherAttachmentsBlock: gatherAttachmentsBlock)
    }
  }

  /// Sets a callback invoked after a report is submitted successfully.
  public static func set(submissionCallback: @Sendable @escaping () -> Void) {
    Task {
      await MetadataStorageActor.shared.set(submissionCallback: submissionCallback)
    }
  }

  /// Clears stored reporter metadata and callbacks.
  public static func reset() {
    reporterEmailStore.set(nil)
    Task {
      await MetadataStorageActor.shared.reset()
    }
  }

  /// Sets the reporter's numeric identifier for future reports.
  public static func set(userId: Int) {
    Task {
      await MetadataStorageActor.shared.set(userId: userId)
    }
  }

  // MARK: - Network Logging Configuration
  /// Enables isolated network capture for sessions created from the configuration.
  public static func configureNetworkLogging(
    urlSessionConfig: URLSessionConfiguration,
    loggingConfig: NetworkLoggingConfig
  ) {
    NetworkLogger.enableLogging(for: urlSessionConfig, loggingConfig: loggingConfig)
  }

  /// Disables network capture for sessions created from the configuration.
  public static func disableNetworkLogging(for sessionConfig: URLSessionConfiguration) {
    NetworkLogger.disableLogging(for: sessionConfig)
  }

  // MARK: - Log Management
  /// Replaces the active automatic log-capture configuration.
  public static func configureLogCapture(_ configuration: LogCaptureConfiguration) {
    AutomaticLogCapture.shared.configure(configuration)
  }

  /// Clears manually and automatically captured diagnostic history.
  public static func clearAllLogs() {
    AutomaticLogCapture.shared.clear()
    Task {
      await LogStorageActor.shared.clear()
    }
  }
  // MARK: - Logging

  /// Adds an application message to the next report's diagnostic history.
  public static func log(
    _ message: String,
    level: LogLevel = .info,
    file: String = #file,
    line: UInt = #line
  ) {
    let date = Date()
    Task {
      await LogStorageActor.shared.addLogEntry(
        .init(
          log:
            LogEntry(
              timestamp: date,
              level: level,
              message: message,
              file: file,
              line: line
            )
        )
      )
    }
  }

  // MARK: - Manual Network Logging

  /// Stores a completed network entry using the supplied capture policy.
  public static func logNetworkRequest(
    request: NetworkRequest,
    response: NetworkResponse,
    loggingConfig: NetworkLoggingConfig = NetworkLoggingConfig()
  ) {
    // Strip disabled payloads and sanitize bounded enabled fields before queueing:
    // the asynchronous storage operation must not retain the caller's raw bodies.
    guard let entry = NetworkLoggerActor.makeEntry(
      request: request, response: response, configuration: loggingConfig) else { return }
    Task { await LogStorageActor.shared.addLogEntry(.init(networkLog: entry)) }
  }

  // MARK: - UI Helper Methods

  /// Presents the report form from the application's top view controller.
  public static func presentBugReportForm(
    application: UIApplication? = nil,
    completion: (@Sendable () -> Void)?
  ) {
    Task { @MainActor in
      let attachments = await MetadataStorageActor.shared.gatherAttachmentsBlock()
      let initialScreenshot = captureScreenshot()
      let app = application ?? UIApplication.shared

      // Get the top-most view controller
      guard
        let topViewController = app.topMostViewController,
        !(topViewController is SheetViewController)
      else {
        return
      }

      UIApplication.shared.sendAction(
        #selector(UIResponder.resignFirstResponder),
        to: nil,
        from: nil,
        for: nil
      )

      let formController = SheetViewController(
        prefillEmail: reporterEmailStore.current,
        prefillImage: initialScreenshot
      ) {
        values, formCompletion in
        Task {
          let report = BugReport(
            description: values.description,
            reportType: values.reportType,
            logEntries: await LogStorageActor.shared.getLogEntries()
              + AutomaticLogCapture.shared.snapshot(),
            screenshots: values.images.compactMap { $0.jpegData(compressionQuality: 0.8) },
            attachments: attachments,
            userId: await MetadataStorageActor.shared.userId,
            userEmail: ReportEmail.normalized(values.email),
            userCountry: await MetadataStorageActor.shared.userCountry,
            userAttributes: await MetadataStorageActor.shared.userAttributes
          )

          do {
            _ = try await submitBugReport(report)
            await MainActor.run {
              formCompletion(.success(()))
              completion?()
            }
            if completion == nil {
              await MetadataStorageActor.shared.submissionCallback()
            }
          } catch {
            let reporterError = normalizedSubmissionError(error)
            await MainActor.run {
              formCompletion(.failure(reporterError))
            }
          }
        }
      }

      topViewController.present(
        formController,
        animated: true
      )
    }
  }

  @MainActor
  private static func submitBugReport(_ report: BugReport) async throws -> String {
    return try await performNetworkRequest(body: report.multipartData, boundary: report.boundary)
  }

  @MainActor
  static func captureScreenshot() -> UIImage? {
    guard let windowScene = UIApplication.shared.connectedScenes
      .compactMap({ $0 as? UIWindowScene })
      .first,
          let window = windowScene.keyWindow else {
      return nil
    }

    let format = UIGraphicsImageRendererFormat()
    format.scale = UIScreen.main.scale
    format.opaque = false

    return UIGraphicsImageRenderer(size: window.bounds.size, format: format)
      .image { _ in
        window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
      }
  }

  static func makeRequest(body: Data, boundary: String) throws -> URLRequest {
    guard let configuration = configurationStore.current else {
      throw BugReporterError.notConfigured
    }

    var request = URLRequest(url: reportIngestionURL)
    request.httpMethod = "POST"
    request.setValue(
      "multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type"
    )
    request.setValue(configuration.sdkToken, forHTTPHeaderField: "X-ZeroBugs-Project-Key")
    request.httpBody = body
    request.timeoutInterval = 30
    request.cachePolicy = .reloadIgnoringLocalCacheData
    return request
  }

  static func performNetworkRequest(
    body: Data,
    boundary: String,
    send: @escaping @Sendable (URLRequest) async throws -> (Data, URLResponse) = { request in
      try await URLSession.shared.data(for: request)
    }
  ) async throws -> String {
    let request = try makeRequest(body: body, boundary: boundary)

    let (data, response) = try await send(request)

    guard let httpResponse = response as? HTTPURLResponse else {
      throw BugReporterError.invalidResponse
    }

    guard (200...299).contains(httpResponse.statusCode) else {
      let responseString = String(data: data, encoding: .utf8) ?? "No response body"
      throw BugReporterError.serverError(httpResponse.statusCode, responseString)
    }

    // Parse the response to extract reportId
    do {
      let responseData = try JSONDecoder().decode(BugReportResponse.self, from: data)
      return responseData.reportId
    } catch {
      return "unknown"
    }
  }

  static func normalizedSubmissionError(_ error: Error) -> BugReporterError {
    (error as? BugReporterError) ?? .transportError(error.localizedDescription)
  }
}
// MARK: - Response Models

private struct BugReportResponse: Codable {
  let reportId: String
}

// MARK: - Error Types

/// Error produced while preparing or submitting a report.
public enum BugReporterError: LocalizedError, Sendable {
  /// The SDK has not been configured with an app token.
  case notConfigured
  /// The server returned an unreadable response.
  case invalidResponse
  /// The server rejected the report with a status code and message.
  case serverError(Int, String)
  /// The report payload could not be encoded.
  case encodingError(Error)
  /// The request failed before receiving a valid server response.
  case transportError(String)

  /// Localized description suitable for display to the reporter.
  public var errorDescription: String? {
    description(in: ZeroBugsStrings.localeStore.current)
  }

  func description(in locale: Locale?) -> String {
    switch self {
    case .notConfigured:
      return ZeroBugsStrings.value("error.not_configured", locale: locale)
    case .invalidResponse:
      return ZeroBugsStrings.value("error.invalid_response", locale: locale)
    case .serverError(let code, let message):
      return String(
        format: ZeroBugsStrings.value("error.server", locale: locale),
        locale: locale ?? .current,
        code,
        message
      )
    case .encodingError(let error):
      return String(
        format: ZeroBugsStrings.value("error.encoding", locale: locale),
        locale: locale ?? .current,
        error.localizedDescription
      )
    case .transportError(let message):
      return message
    }
  }
}

private struct ReporterConfiguration: Sendable {
  let sdkToken: String
}

private final class ReporterConfigurationStore: @unchecked Sendable {
  private let lock = NSLock()
  private var configuration: ReporterConfiguration?

  var current: ReporterConfiguration? {
    lock.lock()
    defer { lock.unlock() }
    return configuration
  }

  func set(sdkToken: String) {
    lock.lock()
    defer { lock.unlock() }
    configuration = ReporterConfiguration(sdkToken: sdkToken)
  }
}

final class ReporterEmailStore: @unchecked Sendable {
  private let lock = NSLock()
  private var email: String?

  var current: String? {
    lock.lock()
    defer { lock.unlock() }
    return email
  }

  func set(_ email: String?) {
    lock.lock()
    defer { lock.unlock() }
    self.email = ReportEmail.normalized(email)
  }
}
