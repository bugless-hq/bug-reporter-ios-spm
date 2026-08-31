//
//  SheetViewController.swift
//  ZeroBugs
//
//  Created by Artem Misesin on 24/7/25.
//

import SwiftUI
import UIKit

class SheetViewController: UIViewController {
  // MARK: Private Properties

  private let hostingController: UIHostingController<BugReportBottomSheet>
  private let application: UIApplication

  // MARK: Public Methods

  init(
    prefillDescription: String? = nil,
    prefillEmail: String? = nil,
    prefillImage: UIImage?,
    onSubmit: @escaping (
      BugReportValues,
      @escaping (Result<Void, BugReporterError>) -> Void
    ) -> Void,
    view: BugReportBottomSheet? = nil,
    application: UIApplication = UIApplication.shared,
  ) {
    self.application = application
    hostingController = UIHostingController(
      rootView: view
        ?? .init(
          prefillDescription: prefillDescription,
          prefillEmail: prefillEmail,
          prefillImage: prefillImage,
          onSubmit: onSubmit
        ))

    super.init(nibName: nil, bundle: nil)
    hostingController.rootView.heightUpdateCallback = { [weak self] height, useFullHeight in
      guard let self else { return }
      DispatchQueue.main.async {
        guard let sheetController = self.sheetPresentationController else { return }
        sheetController.animateChanges {
          if useFullHeight {
            sheetController.detents = [
              .large()
            ]
            sheetController.selectedDetentIdentifier = .large
          } else {
            sheetController.detents = [.custom(height: height)]
            sheetController.selectedDetentIdentifier = customIdentifier
          }
        }
        UIView.animate(withDuration: 0.2) {
          DispatchQueue.main.async {
            guard
              let window = application.keyWindow,
              let hostingView = self.hostingController.view
            else {
              return
            }
            hostingView.translatesAutoresizingMaskIntoConstraints = false
            if useFullHeight {
              let fullHeight =
                window.bounds.height - window.safeAreaInsets.bottom - window.safeAreaInsets.top
              NSLayoutConstraint.activate([
                hostingView.heightAnchor.constraint(equalToConstant: fullHeight)
              ])
            } else {
              let adjustedHeight = height + window.safeAreaInsets.bottom * 2
              NSLayoutConstraint.activate([
                hostingView.heightAnchor.constraint(equalToConstant: adjustedHeight)
              ])
            }
          }
        }
      }
    }
  }

  @available(*, unavailable)
  required init?(coder aDecoder: NSCoder) {
    fatalError("init(coder:) has not been implemented")
  }

  override func viewDidLoad() {
    super.viewDidLoad()
    addChild(hostingController)
    view.addSubview(hostingController.view)
    view.backgroundColor = .bgDefault
    hostingController.view.backgroundColor = .clear
    isModalInPresentation = false
    sheetPresentationController?.prefersGrabberVisible = true

    guard let hostedView = hostingController.view else { return }
    hostedView.translatesAutoresizingMaskIntoConstraints = false

    NSLayoutConstraint.activate([
      hostedView.topAnchor.constraint(equalTo: view.topAnchor),
      hostedView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      hostedView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
      hostedView.heightAnchor.constraint(equalToConstant: ReportSheetLayout.initialHeight),
    ])

    hostingController.didMove(toParent: self)
  }
}

private let customIdentifier: UISheetPresentationController.Detent.Identifier = .init("custom")

extension UISheetPresentationController.Detent {
  fileprivate static func custom(height: CGFloat) -> UISheetPresentationController.Detent {
    if #available(iOS 16.0, *) {
      return .custom(identifier: customIdentifier) { _ in
        height
      }
    } else {
      return .medium()
    }
  }
}

struct SizePreferenceKey: PreferenceKey {
  static let defaultValue: CGSize = .zero
  static func reduce(value: inout CGSize, nextValue: () -> CGSize) { value = nextValue() }
}
