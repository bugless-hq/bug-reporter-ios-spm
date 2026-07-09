import UIKit
import SwiftUI
import StationheadDesignSystem

/// Represents the type of report being submitted
public enum ReportType: String, CaseIterable {
  case bug = "bug"
  case suggestion = "suggestion"
  case question = "question"

  /// Display name for UI
  public var displayName: String {
    switch self {
    case .bug:
      return "Report an issue"
    case .suggestion:
      return "Suggest a feature"
    case .question:
      return "Ask a question"
    }
  }

  /// Icon name for UI
  public var iconName: Icon {
    switch self {
    case .bug:
      return .warning
    case .suggestion:
      return .lightbulb
    case .question:
      return .help
    }
  }

  /// Color for UI
  public var color: Color {
    switch self {
    case .bug:
      return .fgWarning
    case .suggestion:
      return .fgSuccess
    case .question:
      return .fgAccent
    }
  }

  /// Tag name that will be automatically assigned
  public var tagName: String {
    switch self {
    case .bug:
      return "bug"
    case .suggestion:
      return "suggestion"
    case .question:
      return "question"
    }
  }
}

struct BugReportValues {
  let description: String
  let email: String
  let images: [UIImage]
  let reportType: ReportType
}
