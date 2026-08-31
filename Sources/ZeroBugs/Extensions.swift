import UIKit

extension UIApplication {
  var keyWindow: UIWindow? {
    guard
      let windowScene =
        connectedScenes
        .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene
    else {
      return nil
    }

    return windowScene.windows.first(where: { $0.isKeyWindow })
  }

  var topMostViewController: UIViewController? {
    keyWindow?.topMostViewController
  }
}

extension UIWindow {
  fileprivate var topMostViewController: UIViewController? {
    guard let rootViewController else { return nil }
    return searchForForwardMostViewController(
      fromViewController: rootViewController
    )
  }

  private func searchForForwardMostViewController(
    fromViewController viewController: UIViewController
  ) -> UIViewController {
    if let presentedViewController = viewController.presentedViewController {
      return searchForForwardMostViewController(fromViewController: presentedViewController)
    }

    if let splitViewController = viewController as? UISplitViewController {
      if let lastViewController = splitViewController.viewControllers.last {
        return searchForForwardMostViewController(fromViewController: lastViewController)
      }

      return viewController
    }

    if let navController = viewController as? UINavigationController {
      if let topViewController = navController.topViewController {
        return searchForForwardMostViewController(fromViewController: topViewController)
      }

      return viewController
    }

    if let tabBarController = viewController as? UITabBarController {
      if let selectedViewController = tabBarController.selectedViewController {
        return searchForForwardMostViewController(fromViewController: selectedViewController)
      }

      return viewController
    }

    return viewController
  }
}

extension DateFormatter {
  static let iso8601: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSZ"
    formatter.timeZone = TimeZone(secondsFromGMT: 0)
    formatter.locale = Locale(identifier: "en_US_POSIX")
    return formatter
  }()
}

@MainActor private var _cachedModelID: String?

extension UIDevice {
  var cachedModelID: String {
    if let cachedModelID = _cachedModelID {
      return cachedModelID
    }

    let id = modelID
    _cachedModelID = id

    return id
  }

  // MARK: Private Properties

  private var modelID: String {
    var systemInfo = utsname()
    uname(&systemInfo)
    let machineMirror = Mirror(reflecting: systemInfo.machine)
    return machineMirror.children.reduce("") { identifier, element in
      guard let value = element.value as? Int8, value != 0 else { return identifier }
      return identifier + String(UnicodeScalar(UInt8(value)))
    }
  }
}

extension UIDevice {
  static let deviceDidShakeNotification = Notification.Name(rawValue: "deviceDidShakeNotification")
}

//  Override the default behavior of shake gestures to present the bug report form.
extension UIWindow {
  override open func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
    super.motionEnded(motion, with: event)
    guard shouldPresentBugReport(
      for: motion,
      isDisabled: UserDefaults.standard.bool(forKey: "isShakeToReportDisabled")
    ) else {
      return
    }
    Task { @MainActor in
      ZeroBugsReporter.presentBugReportForm(
        completion: {
          Task {
            await MetadataStorageActor.shared.submissionCallback()
          }
        }
      )
    }
  }
}

func shouldPresentBugReport(
  for motion: UIEvent.EventSubtype,
  isDisabled: Bool
) -> Bool {
  motion == .motionShake && !isDisabled
}
