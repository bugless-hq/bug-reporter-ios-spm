import Foundation
import UIKit

struct BugReport {
  let description: String
  let reportType: ReportType
  let logEntries: [UnifiedLogEntry]
  let screenshots: [Data]?
  let attachments: [Attachment]?
  let platform: String
  let appVersion: String
  let userId: Int?
  let userHandle: String?
  let userCountry: String?
  let userAttributes: [String: String]
  let userEmail: String?

  let boundary = "Boundary-\(UUID().uuidString)"

  init(
    description: String,
    reportType: ReportType = .bug,
    logEntries: [UnifiedLogEntry],
    screenshots: [Data]? = nil,
    attachments: [Attachment]? = nil,
    userId: Int? = nil,
    userHandle: String? = nil,
    userEmail: String? = nil,
    userCountry: String? = nil,
    userAttributes: [String: String] = [:]
  ) {
    self.description = description
    self.reportType = reportType
    self.logEntries = logEntries
    self.screenshots = screenshots
    self.attachments = attachments
    self.userId = userId
    self.userHandle = userHandle
    self.userEmail = userEmail
    self.userCountry = userCountry
    self.userAttributes = userAttributes
    platform = "iOS"
    let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown"
    let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown"
    appVersion = "\(version) (\(build))"
  }

  @MainActor
  var multipartData: Data {
    var body = Data()

    // Build multipart form data
    body.append(contentsOf: buildBasicFields())
    body.append(contentsOf: buildUserFields())
    body.append(contentsOf: buildLogsField())
    body.append(contentsOf: buildScreenshotsField())
    body.append(contentsOf: buildAttachmentsField())

    // Close multipart form
    if let closingData = "--\(boundary)--\r\n".data(using: .utf8) {
      body.append(closingData)
    }
    return body
  }

  // MARK: - Form Data Building Methods

  @MainActor
  private func buildBasicFields() -> Data {
    var data = Data()

    if let descriptionFormField = createFormField(
      name: "description", value: description, boundary: boundary
    ) {
      data.append(descriptionFormField)
    }
    if let reportTypeFormField = createFormField(
      name: "report_type", value: reportType.rawValue, boundary: boundary
    ) {
      data.append(reportTypeFormField)
    }
    if let platformFormField = createFormField(
      name: "platform", value: platform, boundary: boundary
    ) {
      data.append(platformFormField)
    }
    if let appVersionFormField = createFormField(
      name: "app_version", value: appVersion, boundary: boundary
    ) {
      data.append(appVersionFormField)
    }
    if let osVersionFormField = createFormField(
      name: "os_version",
      value: UIDevice.current.systemVersion,
      boundary: boundary
    ) {
      data.append(osVersionFormField)
    }
    if let deviceInfoFormField = createFormField(
      name: "device_info",
      value: UIDevice.current.cachedModelID,
      boundary: boundary
    ) {
      data.append(deviceInfoFormField)
    }

    return data
  }

  @MainActor
  private func buildUserFields() -> Data {
    var data = Data()

    if let userId = userId {
      if let userIdFormField = createFormField(
        name: "user_id", value: String(userId), boundary: boundary)
      {
        data.append(userIdFormField)
      }
    }

    if let userHandle = userHandle {
      if let userHandleFormField = createFormField(
        name: "user_handle", value: userHandle, boundary: boundary
      ) {
        data.append(userHandleFormField)
      }
    }

    if let userEmail = userEmail {
      if let userEmailFormField = createFormField(
        name: "user_email", value: String(userEmail), boundary: boundary)
      {
        data.append(userEmailFormField)
      }
    }

    if let userCountry {
      if let userСountryFormField = createFormField(
        name: "user_country", value: String(userCountry), boundary: boundary)
      {
        data.append(userСountryFormField)
      }
    }

    // Add user attributes as JSON
    if !userAttributes.isEmpty {
      do {
        let encoder = JSONEncoder()
        let userAttributesData = try encoder.encode(userAttributes)
        if let userAttributesString = String(data: userAttributesData, encoding: .utf8) {
          if let userAttributesFormField = createFormField(
            name: "user_attributes",
            value: userAttributesString,
            boundary: boundary
          ) {
            data.append(userAttributesFormField)
          }
        }
      } catch {
        // If encoding fails, we'll continue without user attributes
        // This is not critical enough to fail the entire submission
      }
    }

    return data
  }

  private func buildLogsField() -> Data {
    var data = Data()

    // Add unified logs (combining regular logs and network logs)
    let unifiedLogs = logEntries.map { $0.sizeLimited() }
    if !unifiedLogs.isEmpty {
      do {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let unifiedLogsData = try encoder.encode(unifiedLogs)
        if let unifiedLogsString = String(data: unifiedLogsData, encoding: .utf8) {
          if let unifiedLogsFormField = createFormField(
            name: "logs",
            value: unifiedLogsString,
            boundary: boundary
          ) {
            data.append(unifiedLogsFormField)
          }
        }
      } catch {
        // If JSON encoding fails, try to send logs as plain text
        let fallbackLogs = unifiedLogs.map { log in
          return
            "[\(log.timestamp)] [\(String(describing: log.level))] \(String(describing: log.message))"
        }.joined(separator: "\n")

        if let fallbackLogsFormField = createFormField(
          name: "logs",
          value: fallbackLogs,
          boundary: boundary
        ) {
          data.append(fallbackLogsFormField)
        }
      }
    }

    return data
  }

  private func buildScreenshotsField() -> Data {
    var data = Data()

    // Add screenshots (using 'screenshots' field name for all screenshots)
    if let screenshots = screenshots {
      for (index, screenshot) in screenshots.enumerated() {
        // Only include screenshots under 5MB
        if screenshot.count <= 5 * 1024 * 1024 {
          if let screenshotFormField = createFormField(
            name: "screenshots",
            filename: "screenshot_\(index + 1).jpg",
            data: screenshot,
            mimeType: "image/jpeg",
            boundary: boundary
          ) {
            data.append(screenshotFormField)
          }
        }
      }
    }

    return data
  }

  private func buildAttachmentsField() -> Data {
    var data = Data()

    // Add attachments (using 'attachments' field name for all attachments)
    if let attachments = attachments {
      // Calculate total size of attachments
      let totalSize = attachments.reduce(0) { $0 + $1.data.count }

      // Only include attachments if total size is under 15MB
      if totalSize <= 15 * 1024 * 1024 {
        for attachment in attachments {
          if let attachmentFormField = createFormField(
            name: "attachments",
            filename: attachment.filename,
            data: attachment.data,
            mimeType: attachment.mimeType,
            boundary: boundary
          ) {
            data.append(attachmentFormField)
          }
        }
      }
    }

    return data
  }

  // MARK: - Helper Methods

  private func createFormField(name: String, value: String, boundary: String) -> Data? {
    guard
      let boundary = "--\(boundary)\r\n".data(using: .utf8),
      let name = "Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8),
      let value = "\(value)\r\n".data(using: .utf8)
    else {
      return nil
    }
    var fieldData = Data()
    fieldData.append(boundary)
    fieldData.append(name)
    fieldData.append(value)
    return fieldData
  }

  private func createFormField(
    name: String,
    filename: String,
    data: Data,
    mimeType: String,
    boundary: String
  ) -> Data? {
    guard
      let boundaryData = "--\(boundary)\r\n".data(using: .utf8),
      let nameData =
        "Content-Disposition: form-data; name=\"\(name)\"; filename=\"\(filename)\"\r\n"
        .data(using: .utf8),
      let mimeTypeData = "Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8),
      let endingData = "\r\n".data(using: .utf8)
    else {
      return nil
    }
    var fieldData = Data()
    fieldData.append(boundaryData)
    fieldData.append(nameData)
    fieldData.append(mimeTypeData)
    fieldData.append(data)  // Don't convert binary data to string!
    fieldData.append(endingData)
    return fieldData
  }
}

// MARK: - Attachment Model
/// Binary file attached to a submitted report.
public struct Attachment: Sendable {
  let data: Data
  let filename: String
  let mimeType: String

  /// Creates an attachment with an explicit MIME type.
  public init(data: Data, filename: String, mimeType: String) {
    self.data = data
    self.filename = filename
    self.mimeType = mimeType
  }

  /// Creates an attachment by inferring its MIME type from the filename.
  public init(data: Data, filename: String) {
    self.data = data
    self.filename = filename
    self.mimeType = Self.mimeTypeForFilename(filename)
  }

  // Determine MIME type based on file extension
  private static func mimeTypeForFilename(_ filename: String) -> String {
    let ext = (filename as NSString).pathExtension.lowercased()
    switch ext {
    case "pdf":
      return "application/pdf"
    case "txt":
      return "text/plain"
    case "json":
      return "application/json"
    case "xml":
      return "application/xml"
    case "csv":
      return "text/csv"
    case "log":
      return "text/plain"
    case "zip":
      return "application/zip"
    case "doc", "docx":
      return "application/msword"
    case "xls", "xlsx":
      return "application/vnd.ms-excel"
    case "ppt", "pptx":
      return "application/vnd.ms-powerpoint"
    default:
      return "application/octet-stream"
    }
  }
}
