import Foundation

enum ZeroBugsStrings {
  static let localeStore = ReporterLocaleStore()

  static var hostAppName: String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
      ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
      ?? "the app"
  }

  static func value(_ key: String) -> String {
    value(key, locale: localeStore.current)
  }

  static func value(_ key: String, locale: Locale?) -> String {
    guard let locale else {
      return String(localized: String.LocalizationValue(key), bundle: .module)
    }
    let available = Bundle.module.localizations.filter { $0 != "Base" }
    let language = Bundle.preferredLocalizations(
      from: available,
      forPreferences: [locale.identifier.replacingOccurrences(of: "_", with: "-")]
    ).first ?? "en"
    guard let path = Bundle.module.path(forResource: language, ofType: "lproj"),
      let bundle = Bundle(path: path) else {
      return String(localized: String.LocalizationValue(key), bundle: .module)
    }
    return String(localized: String.LocalizationValue(key), bundle: bundle)
  }
}

final class ReporterLocaleStore: @unchecked Sendable {
  private let lock = NSLock()
  private var locale: Locale?

  var current: Locale? {
    lock.lock()
    defer { lock.unlock() }
    return locale
  }

  func set(_ locale: Locale?) {
    lock.lock()
    defer { lock.unlock() }
    self.locale = locale
  }
}
