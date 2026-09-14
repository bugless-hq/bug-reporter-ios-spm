import Foundation

enum ReportEmail {
  static func normalized(_ email: String?) -> String? {
    guard
      let value = email?.trimmingCharacters(in: .whitespacesAndNewlines),
      !value.isEmpty
    else { return nil }
    return value
  }

  static func isValid(_ email: String) -> Bool {
    guard let value = normalized(email) else { return true }
    let pattern = "[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}"
    return value.count <= 191
      && NSPredicate(format: "SELF MATCHES %@", pattern).evaluate(with: value)
  }
}
