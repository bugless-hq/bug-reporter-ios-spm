import Foundation
import Testing
@testable import ZeroBugs

private let supportedLanguages = [
  "en", "ar", "ca", "nl", "fr", "de", "he", "it", "ja", "ko",
  "pl", "pt", "pt-BR", "ro", "ru", "es", "th", "tr", "uk", "vi"
]
private let reportSheetKeys = [
  "common.close", "common.ok", "common.send", "error.encoding",
  "error.invalid_response", "error.not_configured", "error.server",
  "form.description.bug_placeholder", "form.description.question_placeholder",
  "form.description.suggestion_placeholder", "form.description.title",
  "form.email.placeholder", "form.email.title", "report_type.bug",
  "report_type.question", "report_type.suggestion", "selection.shake.subtitle",
  "selection.shake.title", "selection.title", "submission.error.title",
  "submission.sending", "submission.success.subtitle", "submission.success.title",
  "submission.success.understood"
]

@Test(arguments: supportedLanguages)
func allReportSheetStringsAreTranslated(language: String) throws {
  let path = try #require(Bundle.module.path(forResource: language, ofType: "lproj"))
  let bundle = try #require(Bundle(path: path))
  for key in reportSheetKeys {
    let text = bundle.localizedString(forKey: key, value: nil, table: nil)
    #expect(text != key, "Missing \(key) in \(language)")
  }
  #expect(bundle.localizedString(forKey: "error.encoding", value: nil, table: nil).contains("%@"))
  let server = bundle.localizedString(forKey: "error.server", value: nil, table: nil)
  #expect(server.contains("%1$d"))
  #expect(server.contains("%2$@"))
  #expect(bundle.localizedString(forKey: "selection.title", value: nil, table: nil).contains("%@"))
}

@Test(arguments: zip(["en", "es", "ca", "uk"], ["Send", "Enviar", "Envia", "Надіслати"]))
func reportSheetStringsUseExplicitLocale(language: String, expected: String) {
  #expect(ZeroBugsStrings.value("common.send", locale: Locale(identifier: language)) == expected)
}

@Test func regionalLocaleUsesBaseTranslation() {
  #expect(ZeroBugsStrings.value("common.send", locale: Locale(identifier: "es_MX")) == "Enviar")
}

@Test func unsupportedLocaleFallsBackToEnglish() {
  #expect(ZeroBugsStrings.value("common.send", locale: Locale(identifier: "zh_CN")) == "Send")
}

@Test func brazilianPortugueseUsesItsRegionalTranslation() {
  #expect(ZeroBugsStrings.value("report_type.bug", locale: Locale(identifier: "pt_BR")) == "Relatar um problema")
}

@Test func reportErrorUsesSheetLocale() {
  let value = BugReporterError.notConfigured.description(in: Locale(identifier: "es"))
  #expect(value != BugReporterError.notConfigured.description(in: Locale(identifier: "en")))
}

@MainActor
@Test func sheetCapturesLocaleAndDefaultCopy() {
  let sheet = BugReportBottomSheet(
    prefillImage: nil, accentColor: .blue,
    locale: Locale(identifier: "uk"), initialStep: .success,
    onSubmit: { _, _ in }
  )
  #expect(sheet.locale?.identifier == "uk")
  #expect(sheet.successTitle == "Звіт надіслано")
}

@MainActor
@Test(arguments: ["ar", "he"])
func rtlOverrideMirrorsReportSheet(language: String) {
  let sheet = BugReportBottomSheet(prefillImage: nil, accentColor: .blue,
    locale: Locale(identifier: language), onSubmit: { _, _ in })
  #expect(sheet.reportLayoutDirection == .rightToLeft)
}

@MainActor
@Test func hostCanSetAndClearLocaleOverride() {
  let previous = ZeroBugsReporter.locale
  defer { ZeroBugsReporter.locale = previous }
  ZeroBugsReporter.locale = Locale(identifier: "ca")
  #expect(ZeroBugsReporter.locale?.identifier == "ca")
  let sheet = BugReportBottomSheet(prefillImage: nil, accentColor: .blue,
    initialStep: .success, onSubmit: { _, _ in })
  #expect(sheet.locale?.identifier == "ca")
  ZeroBugsReporter.locale = nil
  #expect(ZeroBugsReporter.locale == nil)
  #expect(ZeroBugsStrings.value("common.send", locale: sheet.locale) == "Envia")
}
