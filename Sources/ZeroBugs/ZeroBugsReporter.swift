import SwiftUI
import UIKit

public class ZeroBugsReporter {

  nonisolated(unsafe) static var apiUrl: URL?

  private init() {}

  public static func configure(
    apiUrl: URL
  ) {
    self.apiUrl = apiUrl
  }

  public static func set(userEmail: String) {
    Task {
      await MetadataStorageActor.shared.set(userEmail: userEmail)
    }
  }

  public static func setAttribute(key: String, value: String?) {
    Task {
      await MetadataStorageActor.shared.setAttribute(key: key, value: value)
    }
  }

  public static func set(gatherAttachmentsBlock: @Sendable @escaping () async -> [Attachment]) {
    Task {
      await MetadataStorageActor.shared.set(gatherAttachmentsBlock: gatherAttachmentsBlock)
    }
  }

  public static func set(submissionCallback: @Sendable @escaping () -> Void) {
    Task {
      await MetadataStorageActor.shared.set(submissionCallback: submissionCallback)
    }
  }

  public static func reset() {
    Task {
      await MetadataStorageActor.shared.reset()
    }
  }

  public static func set(userId: Int) {
    Task {
      await MetadataStorageActor.shared.set(userId: userId)
    }
  }

  public static func set(username: String) {
    Task {
      await MetadataStorageActor.shared.set(username: username)
    }
  }

  // MARK: - Network Logging Configuration
  public static func configureNetworkLogging(
    urlSessionConfig: URLSessionConfiguration,
    loggingConfig: NetworkLoggingConfig
  ) {
    NetworkLogger.enableLogging(for: urlSessionConfig, loggingConfig: loggingConfig)
  }

  /// Disable network logging for a specific URLSessionConfiguration
  /// - Parameter config: The URLSessionConfiguration to disable logging for
  public static func disableNetworkLogging(for sessionConfig: URLSessionConfiguration) {
    NetworkLogger.disableLogging(for: sessionConfig)
  }

  // MARK: - Log Management
  public static func clearAllLogs() {
    Task {
      await LogStorageActor.shared.clear()
    }
  }
  // MARK: - Logging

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

  /// Handles network response and logs it automatically, similar to the commented handle method
  public static func logNetworkRequest(
    request: NetworkRequest,
    response: NetworkResponse
  ) {
    Task.detached {
      await NetworkLoggerActor.shared.logNetworkRequest(
        request: request,
        response: response
      )
    }
  }

  // MARK: - UI Helper Methods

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
        prefillEmail: await MetadataStorageActor.shared.userEmail,
        prefillImage: initialScreenshot
      ) {
        values, formCompletion in
        Task {
          let report = BugReport(
            description: values.description,
            reportType: values.reportType,
            logEntries: await LogStorageActor.shared.getLogEntries(),
            screenshots: values.images.compactMap { $0.jpegData(compressionQuality: 0.8) },
            attachments: attachments,
            userId: await MetadataStorageActor.shared.userId,
            userHandle: await MetadataStorageActor.shared.userName,
            userEmail: values.email.isEmpty ? nil : values.email,
            userCountry: await MetadataStorageActor.shared.userCountry,
            userAttributes: await MetadataStorageActor.shared.userAttributes
          )

          let _ = try? await submitBugReport(report)
          formCompletion()
          if let completion = completion {
            completion()
          } else {
            await MetadataStorageActor.shared.submissionCallback()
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

  private static func performNetworkRequest(body: Data, boundary: String) async throws -> String {
    guard let apiUrl else {
      throw BugReporterError.invalidURL
    }

    var request = URLRequest(url: apiUrl)
    request.httpMethod = "POST"
    request.setValue(
      "multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type"
    )
    request.httpBody = body

    // Submit request using async/await
    let (data, response) = try await URLSession.shared.data(for: request)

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
}
// MARK: - Response Models

private struct BugReportResponse: Codable {
  let reportId: String
}

// MARK: - Error Types

public enum BugReporterError: LocalizedError, Sendable {
  case invalidURL
  case invalidResponse
  case serverError(Int, String)
  case encodingError(Error)

  public var errorDescription: String? {
    switch self {
    case .invalidURL:
      return "Invalid API URL"
    case .invalidResponse:
      return "Invalid response from server"
    case .serverError(let code, let message):
      return "Server error with code: \(code), message: \(message)"
    case .encodingError(let error):
      return "Failed to encode data: \(error.localizedDescription)"
    }
  }
}
