import Foundation
import Testing
@testable import ZeroBugs

struct ReportEmailTests {
  @Test(arguments: [
    ["en", "Email address (optional)"],
    ["es", "Correo electrónico (opcional)"],
    ["ca", "Correu electrònic (opcional)"],
    ["uk", "Електронна адреса (необов’язково)"],
  ])
  func placeholderStatesEmailIsOptional(translation: [String]) throws {
    let path = try #require(Bundle.module.path(forResource: translation[0], ofType: "lproj"))
    let bundle = try #require(Bundle(path: path))
    let value = bundle.localizedString(
      forKey: "form.email.placeholder",
      value: nil,
      table: nil
    )
    #expect(value == translation[1])
  }

  @Test func emailIsOptionalButValidatedWhenProvided() {
    for email in ["", "  \n", "customer@example.com", " customer@example.com "] {
      #expect(ReportEmail.isValid(email))
    }
    for email in ["invalid", "name@", String(repeating: "a", count: 192) + "@example.com"] {
      #expect(!ReportEmail.isValid(email))
    }
  }

  @Test @MainActor func blankEmailIsOmittedAndHandleIsOnlyACustomAttribute() {
    for email: String? in [nil, "", " \n "] {
      let report = BugReport(
        description: "Issue",
        logEntries: [],
        userEmail: email,
        userAttributes: ["user_handle": "customer"]
      )
      let body = String(decoding: report.multipartData, as: UTF8.self)
      #expect(!body.contains("name=\"user_email\""))
      #expect(!body.contains("name=\"user_handle\""))
      #expect(body.contains("name=\"user_attributes\""))
      #expect(body.contains("\"user_handle\":\"customer\""))
    }
  }

  @Test func emailPrefillClearsBeforeThePublicMethodReturns() {
    ZeroBugsReporter.set(userEmail: " customer@example.com ")
    #expect(ZeroBugsReporter.reporterEmailStore.current == "customer@example.com")

    ZeroBugsReporter.set(userEmail: nil)
    #expect(ZeroBugsReporter.reporterEmailStore.current == nil)

    ZeroBugsReporter.set(userEmail: "next@example.com")
    ZeroBugsReporter.reset()
    #expect(ZeroBugsReporter.reporterEmailStore.current == nil)
  }
}
