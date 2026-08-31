import SwiftUI
import UIKit

extension Color {
  static let bgDefault = Color(uiColor: .systemBackground)
  static let bgSubtle = Color(uiColor: .tertiarySystemBackground)
  static let bgAccentEmphasis = Color(uiColor: .label)
  static let bgMuted = Color(uiColor: .tertiarySystemFill)
  static let fgDefault = Color(uiColor: .label)
  static let fgOnAccent = Color(uiColor: .systemBackground)
  static let fgSubtle = Color(uiColor: .tertiaryLabel)
  static let fgMuted = Color(uiColor: .secondaryLabel)
  static let fgAccent = Color(uiColor: .systemBlue)
  static let fgWarning = Color(uiColor: .systemOrange)
  static let fgSuccess = Color(uiColor: .systemGreen)
  static let borderMuted = Color(uiColor: .opaqueSeparator)
}

extension UIColor {
  static let bgDefault = UIColor.systemBackground
  static let fgAccent = UIColor.systemBlue
}
