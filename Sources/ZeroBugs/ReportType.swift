import UIKit
import SwiftUI

/// Represents the type of report being submitted
public enum ReportType: String, CaseIterable {
  /// A problem or malfunction.
  case bug = "bug"
  /// A product or feature suggestion.
  case suggestion = "suggestion"
  /// A question from the reporter.
  case question = "question"

  /// Display name in the configured SDK language.
  public var displayName: String {
    switch self {
    case .bug:
      return ZeroBugsStrings.value("report_type.bug")
    case .suggestion:
      return ZeroBugsStrings.value("report_type.suggestion")
    case .question:
      return ZeroBugsStrings.value("report_type.question")
    }
  }

  func displayName(in locale: Locale?) -> String {
    switch self {
    case .bug:
      return ZeroBugsStrings.value("report_type.bug", locale: locale)
    case .suggestion:
      return ZeroBugsStrings.value("report_type.suggestion", locale: locale)
    case .question:
      return ZeroBugsStrings.value("report_type.question", locale: locale)
    }
  }

  /// Icon name for UI
  public var iconName: String {
    switch self {
    case .bug:
      return "exclamationmark.triangle.fill"
    case .suggestion:
      return "lightbulb.fill"
    case .question:
      return "questionmark.circle.fill"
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
