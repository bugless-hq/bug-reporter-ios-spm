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
  private var selectorHeightConstraint: NSLayoutConstraint?
  private var formBottomConstraint: NSLayoutConstraint?
  private var didPlayPresentationHaptic = false
  private let presentationHaptic: () -> Void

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
    presentationHaptic: @escaping () -> Void = { UIImpactFeedbackGenerator(style: .rigid).impactOccurred() }
  ) {
    self.application = application
    self.presentationHaptic = presentationHaptic
    hostingController = UIHostingController(
      rootView: view
        ?? .init(
          prefillDescription: prefillDescription,
          prefillEmail: prefillEmail,
          prefillImage: prefillImage,
          accentColor: ZeroBugsReporter.accentColor,
          onSubmit: onSubmit
        ))

    super.init(nibName: nil, bundle: nil)
    hostingController.rootView.heightUpdateCallback = { [weak self] height, useFullHeight in
      guard let self else { return }
      DispatchQueue.main.async {
        self.loadViewIfNeeded()
        guard let sheetController = self.sheetPresentationController else { return }
        if useFullHeight {
          self.selectorHeightConstraint?.isActive = false
          self.formBottomConstraint?.isActive = true
        } else if height > 0, height.isFinite {
          self.formBottomConstraint?.isActive = false
          let bottomInset = self.application.keyWindow?.safeAreaInsets.bottom ?? 0
          self.selectorHeightConstraint?.constant = min(height + bottomInset, (self.view.window?.bounds.height ?? height) * 0.75)
          self.selectorHeightConstraint?.isActive = true
        }
        sheetController.animateChanges {
          if useFullHeight {
            sheetController.detents = [
              .large()
            ]
            sheetController.selectedDetentIdentifier = .large
          } else {
            sheetController.detents = [.custom(height: height)]
            if #available(iOS 16.0, *) {
              sheetController.selectedDetentIdentifier = customIdentifier
            } else {
              sheetController.selectedDetentIdentifier = .medium
            }
          }
        }
        self.view.layoutIfNeeded()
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
    sheetPresentationController?.prefersGrabberVisible = false

    guard let hostedView = hostingController.view else { return }
    hostedView.translatesAutoresizingMaskIntoConstraints = false
    // Reuse these constraints; selector sizing must not survive into the form.
    selectorHeightConstraint = hostedView.heightAnchor.constraint(equalToConstant: 0)
    formBottomConstraint = hostedView.bottomAnchor.constraint(equalTo: view.bottomAnchor)

    NSLayoutConstraint.activate([
      hostedView.topAnchor.constraint(equalTo: view.topAnchor),
      hostedView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
      hostedView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
    ])

    hostingController.didMove(toParent: self)
  }

  override func viewWillAppear(_ animated: Bool) {
    super.viewWillAppear(animated)
    guard !didPlayPresentationHaptic else { return }
    didPlayPresentationHaptic = true
    presentationHaptic()
  }
}

private let customIdentifier: UISheetPresentationController.Detent.Identifier = .init("custom")

extension UISheetPresentationController.Detent {
  fileprivate static func custom(height: CGFloat) -> UISheetPresentationController.Detent {
    if #available(iOS 16.0, *) {
      return .custom(identifier: customIdentifier) { context in
        min(height, context.maximumDetentValue * 0.75)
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
