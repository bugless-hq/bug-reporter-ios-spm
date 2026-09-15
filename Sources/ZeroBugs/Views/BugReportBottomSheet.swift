import PhotosUI
import SwiftUI

enum SubmissionState: Equatable {
  case idle
  case submitting
}

struct SubmissionPresentation {
  let shouldDismiss: Bool
  let error: BugReporterError?
  var showsSuccess: Bool { error == nil }
}

func submissionPresentation(
  for result: Result<Void, BugReporterError>
) -> SubmissionPresentation {
  switch result {
  case .success:
    return SubmissionPresentation(shouldDismiss: false, error: nil)
  case .failure(let error):
    return SubmissionPresentation(shouldDismiss: false, error: error)
  }
}

enum ReportFlowStep: Equatable {
  case typeSelection
  case reportForm
  case success
}

struct BugReportBottomSheet: View {
  @Environment(\.dismiss) private var dismiss
  @State private var currentStep: ReportFlowStep = .typeSelection
  @State private var selectedReportType: ReportType?
  @State private var description: String = ""
  @State private var email: String = ""
  @State private var selectedImages: [UIImage] = []
  @State private var showImagePicker = false
  @State private var submissionState: SubmissionState = .idle
  @State private var submissionError: BugReporterError?
  private let accentColor: Color
  let locale: Locale?
  let successTitle: String
  let successSubtitle: String
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.locale) private var inheritedLocale
  @Environment(\.layoutDirection) private var inheritedLayoutDirection
  @FocusState private var focusedField: Field?

  @State private var useFullScreen = false
  @State private var height: CGFloat = 0
  var heightUpdateCallback: (CGFloat, Bool) -> Void = { _, _ in }

  private let maxDescriptionLength = 2500

  enum Field {
    case description
    case email
  }

  let prefillDescription: String?
  let prefillEmail: String?
  let prefillImage: UIImage?

  let onSubmit: (
    BugReportValues,
    @escaping (Result<Void, BugReporterError>) -> Void
  ) -> Void

  init(
    prefillDescription: String? = nil,
    prefillEmail: String? = nil,
    prefillImage: UIImage?,
    accentColor: Color,
    locale: Locale? = ZeroBugsReporter.locale,
    initialStep: ReportFlowStep = .typeSelection,
    onSubmit: @escaping (
      BugReportValues,
      @escaping (Result<Void, BugReporterError>) -> Void
    ) -> Void
  ) {
    self.prefillDescription = prefillDescription
    self.prefillEmail = prefillEmail
    self.prefillImage = prefillImage
    self.accentColor = accentColor
    self.locale = locale
    self.successTitle = ZeroBugsReporter.successTitle ?? ZeroBugsStrings.value("submission.success.title", locale: locale)
    self.successSubtitle = ZeroBugsReporter.successSubtitle ?? ZeroBugsStrings.value("submission.success.subtitle", locale: locale)
    self.onSubmit = onSubmit
    _currentStep = State(initialValue: initialStep)

    _description = State(
      initialValue: String((prefillDescription ?? "").prefix(maxDescriptionLength)))
    _email = State(initialValue: prefillEmail ?? "")
  }

  var body: some View {
    contentView
      .environment(\.locale, locale ?? inheritedLocale)
      .environment(\.layoutDirection, reportLayoutDirection)
      .tint(accentColor)
      .overlay(
        GeometryReader { geo in
          Color.clear
            .preference(key: SizePreferenceKey.self, value: geo.size)
        }
      )
      .onPreferenceChange(SizePreferenceKey.self) { newSize in
        guard currentStep != .success else { return }
        withAnimation {
          height = newSize.height
          heightUpdateCallback(height, useFullScreen)
        }
      }
      .sheet(
        isPresented: $showImagePicker
      ) {
        ImagePicker(selectedImages: $selectedImages, maxImages: 3)
      }
      .onChange(of: selectedReportType) { _ in
        if selectedReportType != nil {
          withAnimation(.spring()) {
            currentStep = .reportForm
            useFullScreen = true
            heightUpdateCallback(height, useFullScreen)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
              guard currentStep == .reportForm else { return }
              focusedField = .description
            }
          }
        }
      }
      .onAppear {
        heightUpdateCallback(height, useFullScreen)
        if let prefillImage {
          selectedImages.append(prefillImage)
        }
      }
      .alert(
        localized("submission.error.title"),
        isPresented: Binding(
          get: { submissionError != nil },
          set: { if !$0 { submissionError = nil } }
        ),
        actions: {
          Button(localized("common.ok"), role: .cancel) {}
        },
        message: {
          Text(submissionError?.description(in: locale) ?? "")
        }
      )
  }

  @ViewBuilder
  private var contentView: some View {
    reportFlowView
      .animation(
        reduceMotion ? nil : .spring(
          response: 0.35,
          dampingFraction: 0.86),
        value: currentStep
      )
  }

  @ViewBuilder
  private var reportFlowView: some View {
    switch currentStep {
    case .reportForm:
      formView
    case .typeSelection:
      reportTypeSelector
    case .success:
      successView
    }
  }

  private var successView: some View {
    ZStack {
      VStack(spacing: 16) {
        Image(systemName: "checkmark.circle.fill")
          .font(.system(size: 76, weight: .regular))
          .foregroundStyle(accentColor)
          .accessibilityHidden(true)
        Text(successTitle)
          .font(.title2.bold())
          .accessibilityAddTraits(.isHeader)
        Text(successSubtitle)
          .font(.body)
          .foregroundStyle(.secondary)
        successButton
          .controlSize(.large)
          .padding(.top, 8)
          .frame(maxWidth: .infinity)
      }
      .multilineTextAlignment(.center)
      .padding(.horizontal, 20)
      .padding(.top, 24)
      .padding(.bottom, 16)
      .background(GeometryReader { geometry in
        Color.clear
          .onAppear { reportSuccessHeight(geometry.size.height) }
          .onChange(of: geometry.size.height) { reportSuccessHeight($0) }
      })
    }
    .onAppear {
      UIAccessibility.post(notification: .screenChanged, argument: successTitle)
    }
  }

  @ViewBuilder
  private var successButton: some View {
    if #available(iOS 26.0, *) {
      successActionButton.buttonStyle(.glassProminent)
    } else {
      successActionButton.buttonStyle(.borderedProminent)
    }
  }

  private func reportSuccessHeight(_ height: CGFloat) {
    guard height > 0, height.isFinite else { return }
    heightUpdateCallback(height, false)
  }

  private var successActionButton: some View {
    Button(action: { dismiss() }) {
      Text(localized("submission.success.understood"))
        .font(.body.weight(.semibold))
        .foregroundStyle(Color.bgDefault)
    }
    .tint(accentColor)
  }

  @ViewBuilder
  private var formView: some View {
    if #available(iOS 16.0, *) {
      NavigationStack {
        formContent
      }
    } else {
      NavigationView {
        formContent
      }
      .navigationViewStyle(.stack)
    }
  }

  private var formContent: some View {
    ScrollView(.vertical, showsIndicators: false) {
      VStack(spacing: 20) {
        emailField
        descriptionField
        imageAttachments
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .padding(.horizontal, 20)
      .padding(.vertical, 20)
    }
    .navigationTitle(titleForReportType)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .cancellationAction) {
        Button(action: { dismiss() }) {
          Image(systemName: "xmark")
        }
        .buttonStyle(.plain)
        .accessibilityLabel(localized("common.close"))
      }
      ToolbarItem(placement: .confirmationAction) {
        sendButton
      }
    }
  }

  private var reportTypeSelector: some View {
    ReportTypeSelectionView(
      selectedType: $selectedReportType, locale: locale
    )
  }

  @ViewBuilder
  private var sendButton: some View {
    if #available(iOS 26.0, *) {
      sendActionButton
        .buttonStyle(.glassProminent)
        .tint(canSubmit ? accentColor.opacity(0.8) : Color.fgMuted)
        .disabled(!canSubmit)
    } else {
      sendActionButton
        .tint(canSubmit ? accentColor : Color.bgMuted)
    }
  }

  private var sendActionButton: some View {
    Button(
      action: {
        withAnimation {
          submissionState = .submitting
        }
        onSubmit(
          .init(
            description: description,
            email: email,
            images: selectedImages,
            reportType: selectedReportType ?? .bug
          )
        ) { result in
          DispatchQueue.main.async {
            guard submissionState == .submitting else { return }
            let presentation = submissionPresentation(for: result)
            if presentation.showsSuccess {
              focusedField = nil
              UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
              useFullScreen = false
              withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                currentStep = .success
              }
            }
            submissionError = presentation.error
            submissionState = .idle
          }
        }
      },
      label: {
        if submissionState == .submitting {
          ProgressView()
        } else {
          Text(localized("common.send"))
        }
      }
    )
    .foregroundStyle(canSubmit ? Color.bgDefault : Color.fgMuted)
    .disabled(!canSubmit)
  }

  private func fieldTitle(text: String) -> some View {
    Text(text)
      .font(.subheadline)
      .foregroundStyle(Color.fgMuted)
  }

  private var emailField: some View {
    VStack(alignment: .leading, spacing: 2) {
      fieldTitle(text: localized("form.email.title"))
      TextField(localized("form.email.placeholder"), text: $email)
        .font(.body)
        .tint(accentColor)
        .keyboardType(.emailAddress)
        .textContentType(.emailAddress)
        .autocapitalization(.none)
        .padding(.bottom, 5)
        .focused($focusedField, equals: .email)
        .onSubmit {
          focusedField = nil
        }
      Divider()
    }
  }

  private var descriptionField: some View {
    VStack(alignment: .leading, spacing: 2) {
      HStack {
        fieldTitle(text: localized("form.description.title"))
      }

      ZStack(alignment: .topLeading) {
        if description.isEmpty {
          Text(descriptionPlaceholder)
            .font(.body)
            .foregroundStyle(Color.fgSubtle)
        }
        CustomTextEditor(
          text: $description,
          minHeight: 120,
          maxLength: maxDescriptionLength,
          accentColor: UIColor(accentColor)
        )
        .frame(minHeight: 60)
        .focused($focusedField, equals: .description)
        .onSubmit {
          focusedField = .email
        }
      }
    }
  }

  private var imageAttachments: some View {
    imageGrid
      .frame(maxWidth: .infinity)
  }

  private var imageGrid: some View {
    HStack {
      ForEach(selectedImages, id: \.self) {
        imageGridItem(image: $0)
      }
      Spacer()
      //
      //      if selectedImages.count < 3 {
      //        addMoreButton
      //      }
    }
  }

  private func imageGridItem(image: UIImage) -> some View {
    ZStack(alignment: .topTrailing) {
      Image(uiImage: image)
        .resizable()
        .aspectRatio(contentMode: .fit)
        .frame(maxHeight: 450)
        .frame(width: 200)
        .clipped()
        .cornerRadius(8)
    }

//      if index > 0 {
//        Button(
//          action: {
//            withAnimation {
//              _ = selectedImages.remove(at: index)
//            }
//          }
//        ) {
//          Image(systemName: "xmark.circle.fill")
//            .font(.system(size: 20))
//            .foregroundColor(.white)
//            .background(Color.black.opacity(0.6))
//            .clipShape(Circle())
//        }
//        .offset(x: -4, y: 4)
//      }
  }

  private var addMoreButton: some View {
    Button(action: { showImagePicker = true }) {
      VStack(spacing: 8) {
        Image(systemName: "plus")
          .imageScale(.small)
      }
      .frame(width: 75, height: 75)
      .frame(maxWidth: .infinity)
      .background(
        RoundedRectangle(cornerRadius: 8)
          .fill(Color(.systemGray6))
      )
    }
    .buttonStyle(PlainButtonStyle())
  }

  private var submittingView: some View {
    VStack(spacing: 16) {
      if #available(iOS 14, *) {
        ProgressView()
          .scaleEffect(1.2)
      }
      Text(localized("submission.sending"))
        .font(.body)
        .foregroundColor(.secondary)
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 24)
  }

  private var canSubmit: Bool {
    !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      && submissionState != .submitting
      && ReportEmail.isValid(email)
  }

  private var titleForReportType: String {
    switch selectedReportType {
    case .bug, .none: return localized("report_type.bug")
    case .question: return localized("report_type.question")
    case .suggestion: return localized("report_type.suggestion")
    }
  }

  private var descriptionPlaceholder: String {
    switch selectedReportType {
    case .bug, .none:
      return localized("form.description.bug_placeholder")
    case .suggestion:
      return localized("form.description.suggestion_placeholder")
    case .question:
      return localized("form.description.question_placeholder")
    }
  }

  private func localized(_ key: String) -> String {
    ZeroBugsStrings.value(key, locale: locale)
  }

  var reportLayoutDirection: LayoutDirection {
    guard let locale else { return inheritedLayoutDirection }
    return ["ar", "he"].contains(locale.languageCode ?? "") ? .rightToLeft : .leftToRight
  }
}

// MARK: - Image Picker

struct ImagePicker: UIViewControllerRepresentable {
  @Binding var selectedImages: [UIImage]
  let maxImages: Int
  @Environment(\.dismiss) private var dismiss

  func makeUIViewController(context: Context) -> UIViewController {
    if #available(iOS 14, *) {
      var config = PHPickerConfiguration()
      config.selectionLimit = maxImages - selectedImages.count
      config.filter = .images

      let picker = PHPickerViewController(configuration: config)
      picker.delegate = context.coordinator
      return picker
    } else {
      let picker = UIImagePickerController()
      picker.sourceType = .photoLibrary
      picker.delegate = context.coordinator
      picker.allowsEditing = false
      return picker
    }
  }

  func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}

  func makeCoordinator() -> Coordinator {
    Coordinator(self)
  }

  class Coordinator: NSObject, PHPickerViewControllerDelegate, UINavigationControllerDelegate,
    UIImagePickerControllerDelegate
  {
    let parent: ImagePicker

    init(_ parent: ImagePicker) {
      self.parent = parent
    }

    // PHPicker (iOS 14+)
    @available(iOS 14, *)
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
      parent.dismiss()

      for result in results {
        result.itemProvider.loadObject(ofClass: UIImage.self) { image, error in
          if let image = image as? UIImage {
            DispatchQueue.main.async {
              self.parent.selectedImages.append(image)
            }
          }
        }
      }
    }

    // UIImagePicker (iOS 13)
    func imagePickerController(
      _ picker: UIImagePickerController,
      didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
    ) {
      parent.dismiss()

      if let image = info[.originalImage] as? UIImage {
        DispatchQueue.main.async {
          self.parent.selectedImages.append(image)
        }
      }
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
      parent.dismiss()
    }
  }
}

// MARK: - Custom Text Editor for iOS 13+

struct CustomTextEditor: UIViewRepresentable {
  var accentColor: UIColor = .systemBlue
  @Binding var text: String
  let minHeight: CGFloat
  let maxLength: Int?

  init(text: Binding<String>, minHeight: CGFloat, maxLength: Int? = nil,
       accentColor: UIColor = .systemBlue) {
    self.accentColor = accentColor
    self._text = text
    self.minHeight = minHeight
    self.maxLength = maxLength
  }

  func makeUIView(context: Context) -> UITextView {
    let textView = UITextView()
    textView.delegate = context.coordinator
    textView.font = UIFont.preferredFont(forTextStyle: .body)
    textView.adjustsFontForContentSizeCategory = true
    textView.backgroundColor = UIColor.clear
    textView.isScrollEnabled = true
    textView.isEditable = true
    textView.tintColor = accentColor
    textView.textContainerInset = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
    textView.textContainer.lineFragmentPadding = 0
    textView.autocorrectionType = .yes
    textView.spellCheckingType = .yes
    return textView
  }

  func updateUIView(_ uiView: UITextView, context: Context) {
    uiView.tintColor = accentColor
    if uiView.text != text {
      uiView.text = text
    }
  }

  func makeCoordinator() -> Coordinator {
    Coordinator(self)
  }

  class Coordinator: NSObject, UITextViewDelegate {
    var parent: CustomTextEditor

    init(_ parent: CustomTextEditor) {
      self.parent = parent
    }

    func textViewDidChange(_ textView: UITextView) {
      parent.text = textView.text
    }

    func textView(
      _ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String
    ) -> Bool {
      guard let maxLength = parent.maxLength else { return true }

      let currentText = textView.text ?? ""
      let newLength = currentText.count + text.count - range.length

      return newLength <= maxLength
    }
  }
}

//#Preview {
//  BugReportBottomSheet(
//    prefillDescription: nil,
//    prefillEmail: nil,
//    prefillImage: UIImage(systemName: "person"),
//    onSubmit: { _, _ in }
//  )
//}
