import Foundation

enum ZeroBugsStrings {
  static var hostAppName: String {
    Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
      ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
      ?? "the app"
  }

  static func value(_ key: String) -> String {
    String(localized: String.LocalizationValue(key), bundle: .module)
  }
}
