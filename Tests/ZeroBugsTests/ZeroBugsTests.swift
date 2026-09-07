import Foundation
import Testing
import UIKit

@testable import ZeroBugs

@Suite(.serialized)
struct ZeroBugsTests {
  @Test func configuredRequestIncludesSDKToken() throws {
    let endpoint = try #require(URL(
      string: "https://zerobugs-api-production.up.railway.app/api/reports"
    ))
    ZeroBugsReporter.configure(sdkToken: "zb_pk_test")

    let request = try ZeroBugsReporter.makeRequest(
      body: Data("body".utf8),
      boundary: "test-boundary"
    )

    #expect(request.url == endpoint)
    #expect(request.httpMethod == "POST")
    #expect(request.value(forHTTPHeaderField: "X-ZeroBugs-Project-Key") == "zb_pk_test")
    #expect(
      request.value(forHTTPHeaderField: "Content-Type")
        == "multipart/form-data; boundary=test-boundary"
    )
    #expect(request.httpBody == Data("body".utf8))
  }

  @Test @MainActor func multipartReportContainsRequiredFields() {
    let report = BugReport(
      description: "Oli local shake report",
      reportType: .bug,
      logEntries: [],
      userEmail: "oli@zerobugs.local"
    )

    let body = String(decoding: report.multipartData, as: UTF8.self)

    #expect(body.contains("name=\"description\"\r\n\r\nOli local shake report"))
    #expect(body.contains("name=\"report_type\"\r\n\r\nbug"))
    #expect(body.contains("name=\"platform\"\r\n\r\niOS"))
    #expect(body.contains("name=\"user_email\"\r\n\r\noli@zerobugs.local"))
  }

  @Test @MainActor func multipartReportIncludesJPEGScreenshot() {
    let screenshot = Data([0xFF, 0xD8, 0x01, 0x02, 0xFF, 0xD9])
    let report = BugReport(
      description: "Screenshot report",
      logEntries: [],
      screenshots: [screenshot]
    )

    let body = report.multipartData
    let text = String(decoding: body, as: UTF8.self)

    #expect(text.contains("name=\"screenshots\"; filename=\"screenshot_1.jpg\""))
    #expect(text.contains("Content-Type: image/jpeg"))
    #expect(body.range(of: screenshot) != nil)
  }

  @Test func redactsSensitiveHeadersQueryItemsAndBodies() throws {
    let headers = Sanitizer.extractHeaders(from: [
      "Authorization": "Bearer auth-secret",
      "Cookie": "session=cookie-secret",
      "X-ZeroBugs-Project-Key": "zb_pk_secret",
      "Accept": "application/json",
    ])
    let url = Sanitizer.sanitizeURL(
      "https://user:password@example.test/report?project_key=zb_pk_secret&view=full#token"
    )
    let json = try #require(Sanitizer.sanitizeBody(Data(
      "{\"password\":\"secret\",\"access_token\":\"token-secret\",\"safe\":\"visible\"}"
        .utf8
    )))
    let form = try #require(Sanitizer.sanitizeBody(Data(
      "username=oli&password=secret&project_key=zb_pk_secret".utf8
    )))

    #expect(headers?["Authorization"] == "[REDACTED]")
    #expect(headers?["Cookie"] == "[REDACTED]")
    #expect(headers?["X-ZeroBugs-Project-Key"] == "[REDACTED]")
    #expect(headers?["Accept"] == "application/json")
    #expect(!url.contains("password"))
    #expect(!url.contains("zb_pk_secret"))
    #expect(!url.contains("#token"))
    #expect(json.contains("[REDACTED]"))
    #expect(!json.contains("token-secret"))
    #expect(json.contains("visible"))
    #expect(!form.contains("secret"))
    #expect(form.contains("username=oli"))
  }

  @Test func serverErrorPreservesHTTPStatusAndResponse() async throws {
    let endpoint = try #require(URL(string: "https://api.example.test/api/reports"))
    let response = try #require(HTTPURLResponse(
      url: endpoint,
      statusCode: 403,
      httpVersion: nil,
      headerFields: ["Content-Type": "application/json"]
    ))
    let responseBody = Data(
      "{\"error\":\"Tenant suspended\",\"code\":\"tenant_suspended\"}".utf8
    )
    ZeroBugsReporter.configure(sdkToken: "zb_pk_test")

    await #expect {
      try await ZeroBugsReporter.performNetworkRequest(
        body: Data(),
        boundary: "test-boundary",
        send: { _ in (responseBody, response) }
      )
    } throws: { error in
      guard case BugReporterError.serverError(let status, let message) = error else {
        return false
      }
      return status == 403 && message.contains("tenant_suspended")
    }
  }

  @Test func failedSubmissionStaysOpenAndSurfacesTransportError() {
    let normalized = ZeroBugsReporter.normalizedSubmissionError(
      URLError(.notConnectedToInternet)
    )
    let presentation = submissionPresentation(for: .failure(normalized))

    #expect(!presentation.shouldDismiss)
    #expect(presentation.error != nil)
    #expect(presentation.error?.localizedDescription.isEmpty == false)
  }

  @Test(
    "Core report UI string is available in every supported language",
    arguments: ["en", "es", "ca", "uk"]
  )
  func localizedSendLabelIsAvailable(language: String) {
    let value = String(
      localized: "common.send",
      bundle: .module,
      locale: Locale(identifier: language)
    )

    #expect(value != "common.send")
    #expect(!value.isEmpty)
  }

  @Test(
    "Close accessibility label is available in every supported language",
    arguments: ["en", "es", "ca", "uk"]
  )
  func localizedCloseLabelIsAvailable(language: String) {
    let value = String(
      localized: "common.close",
      bundle: .module,
      locale: Locale(identifier: language)
    )

    #expect(value != "common.close")
    #expect(!value.isEmpty)
  }

  @Test @MainActor func reportSheetHostFillsControllerAndRenders() throws {
    let sheet = BugReportBottomSheet(prefillImage: nil) { _, completion in
      completion(.success(()))
    }
    let controller = SheetViewController(
      prefillImage: nil,
      onSubmit: { _, _ in },
      view: sheet
    )

    controller.loadViewIfNeeded()
    controller.view.frame = CGRect(
      x: 0,
      y: 0,
      width: 390,
      height: ReportSheetLayout.initialHeight
    )
    controller.view.layoutIfNeeded()

    let hostedController = try #require(controller.children.first)
    let hostedView = try #require(hostedController.view)

    #expect(!controller.view.hasAmbiguousLayout)
    #expect(abs(hostedView.frame.minX) < 0.5)
    #expect(abs(hostedView.frame.minY) < 0.5)
    #expect(abs(hostedView.frame.width - controller.view.bounds.width) < 0.5)
    #expect(abs(hostedView.frame.height - controller.view.bounds.height) < 0.5)

    let renderer = UIGraphicsImageRenderer(bounds: controller.view.bounds)
    let renderedImage = renderer.image { context in
      controller.view.layer.render(in: context.cgContext)
    }
    #expect(renderedImage.pngData()?.isEmpty == false)
  }

  @Test func reportSheetContentHeightPreferenceUsesLatestMeasurement() {
    var height = ReportSheetContentHeightPreferenceKey.defaultValue

    ReportSheetContentHeightPreferenceKey.reduce(value: &height) { 412 }
    #expect(height == 412)

    ReportSheetContentHeightPreferenceKey.reduce(value: &height) { 468 }
    #expect(height == 468)
  }

  @Test func reportTypeSelectionScrollsOnlyWhenContentOverflows() {
    #expect(!reportTypeSelectionNeedsScrolling(contentHeight: 360, availableHeight: 468))
    #expect(!reportTypeSelectionNeedsScrolling(contentHeight: 468, availableHeight: 468))
    #expect(reportTypeSelectionNeedsScrolling(contentHeight: 520, availableHeight: 468))
  }

  @Test func reportTypesMapToBackendValues() {
    #expect(ReportType.bug.rawValue == "bug")
    #expect(ReportType.suggestion.rawValue == "suggestion")
    #expect(ReportType.question.rawValue == "question")
  }

  @Test func onlyShakeMotionPresentsReport() throws {
    let nonShakeMotion = try #require(UIEvent.EventSubtype(rawValue: 0))

    #expect(shouldPresentBugReport(for: .motionShake, isDisabled: false))
    #expect(!shouldPresentBugReport(for: .motionShake, isDisabled: true))
    #expect(!shouldPresentBugReport(for: nonShakeMotion, isDisabled: false))
  }
}
