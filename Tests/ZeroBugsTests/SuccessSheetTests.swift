import SwiftUI
import UIKit
import Testing
@testable import ZeroBugs

  @Test(arguments: zip(["en", "es", "ca", "uk"], ["Understood", "Entendido", "Entès", "Зрозуміло"]))
  func acknowledgementIsLocalized(language: String, expected: String) throws {
    let path = try #require(Bundle.module.path(forResource: language, ofType: "lproj"))
    let bundle = try #require(Bundle(path: path))
    #expect(bundle.localizedString(forKey: "submission.success.understood", value: nil, table: nil) == expected)
  }

@MainActor
@Suite(.serialized)
struct SuccessSheetTests {
  @Test(arguments: zip(["en", "es", "ca", "uk"], ["Understood", "Entendido", "Entès", "Зрозуміло"]))
  func acknowledgementIsLocalized(language: String, expected: String) throws {
    let path = try #require(Bundle.module.path(forResource: language, ofType: "lproj"))
    let bundle = try #require(Bundle(path: path))
    #expect(bundle.localizedString(forKey: "submission.success.understood", value: nil, table: nil) == expected)
  }

  @Test func successContentMeasuresCompact() async {
    var content = BugReportBottomSheet(prefillImage: nil, accentColor: .blue,
      initialStep: .success, onSubmit: { _, _ in })
    let measured: CGFloat? = await withCheckedContinuation { continuation in
      var completed = false
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
      content.heightUpdateCallback = { height, fullScreen in
        guard height > 0, !fullScreen, !completed else { return }
        completed = true
        continuation.resume(returning: height)
      }
      let host = UIHostingController(rootView: content)
      window.rootViewController = host
      window.makeKeyAndVisible()
      host.view.setNeedsLayout()
      host.view.layoutIfNeeded()
      DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
        if !completed { completed = true; continuation.resume(returning: nil) }
        window.isHidden = true
      }
    }
    #expect(measured != nil)
    #expect((measured ?? 0) > 200)
    #expect((measured ?? 1000) < 600)
  }

  @Test func successViewAcceptsLocalizedCustomCopy() {
    let previousTitle = ZeroBugsReporter.successTitle
    let previousSubtitle = ZeroBugsReporter.successSubtitle
    defer {
      ZeroBugsReporter.successTitle = previousTitle
      ZeroBugsReporter.successSubtitle = previousSubtitle
    }
    ZeroBugsReporter.successTitle = "Sent successfully"
    ZeroBugsReporter.successSubtitle = "Thank you for your feedback."
    let content = BugReportBottomSheet(prefillImage: nil, accentColor: .blue,
      initialStep: .success, onSubmit: { _, _ in })
    #expect(content.successTitle == "Sent successfully")
    #expect(content.successSubtitle == "Thank you for your feedback.")
  }
}
