import PhotosUI
import SwiftUI

enum ReportSheetLayout {
  static let initialHeight: CGFloat = 468
}

enum SubmissionState: Equatable {
  case idle
  case submitting
}

struct SubmissionPresentation {
  let shouldDismiss: Bool
  let error: BugReporterError?
}

func submissionPresentation(
  for result: Result<Void, BugReporterError>
) -> SubmissionPresentation {
  switch result {
  case .success:
    return SubmissionPresentation(shouldDismiss: true, error: nil)
  case .failure(let error):
    return SubmissionPresentation(shouldDismiss: false, error: error)
  }
}

enum ReportFlowStep: Equatable {
  case typeSelection
  case reportForm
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
  @FocusState private var focusedField: Field?

  @State private var useFullScreen = false
  @State private var height: CGFloat = ReportSheetLayout.initialHeight
  var heightUpdateCallback: (CGFloat, Bool) -> Void = { _, _ in }

  private let maxDescriptionLength = 2500

  enum Field: Hashable {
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
    onSubmit: @escaping (
      BugReportValues,
      @escaping (Result<Void, BugReporterError>) -> Void
    ) -> Void
  ) {
    self.prefillDescription = prefillDescription
    self.prefillEmail = prefillEmail
    self.prefillImage = prefillImage
    self.onSubmit = onSubmit

    _description = State(
      initialValue: String((prefillDescription ?? "").prefix(maxDescriptionLength)))
    _email = State(initialValue: prefillEmail ?? "")
  }

  var body: some View {
    contentView
      .onPreferenceChange(ReportSheetContentHeightPreferenceKey.self) { measuredHeight in
        guard
          measuredHeight > 0,
          abs(measuredHeight - height) > 0.5
        else {
          return
        }

        height = measuredHeight
        if !useFullScreen {
          heightUpdateCallback(measuredHeight, false)
        }
      }
      .sheet(
        isPresented: $showImagePicker
      ) {
        ImagePicker(selectedImages: $selectedImages, maxImages: 3)
      }
      .onChange(of: selectedReportType) { _ in
        if selectedReportType != nil {
          withAnimation(.easeOut(duration: 0.2)) {
            currentStep = .reportForm
          }
          useFullScreen = true
          heightUpdateCallback(height, useFullScreen)
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            focusedField = email.isEmpty ? .email : .description
          }
        }
      }
      .onAppear {
        heightUpdateCallback(height, useFullScreen)
        if let prefillImage, selectedImages.isEmpty {
          selectedImages.append(prefillImage)
        }
      }
      .alert(
        ZeroBugsStrings.value("submission.error.title"),
        isPresented: Binding(
          get: { submissionError != nil },
          set: { if !$0 { submissionError = nil } }
        ),
        actions: {
          Button(ZeroBugsStrings.value("common.ok"), role: .cancel) {}
        },
        message: {
          Text(submissionError?.localizedDescription ?? "")
        }
      )
  }

  @ViewBuilder
  private var contentView: some View {
    reportFlowView
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Color.bgDefault)
  }

  @ViewBuilder
  private var reportFlowView: some View {
    switch currentStep {
    case .reportForm:
      formView
    case .typeSelection:
      reportTypeSelector
    }
  }

  private var formView: some View {
    VStack(spacing: 0) {
      headerView
      Divider()
        .overlay(Color.borderMuted.opacity(0.4))
      ScrollViewReader { proxy in
        ScrollView(.vertical, showsIndicators: false) {
          VStack(spacing: 20) {
            emailField
              .id(Field.email)
            descriptionField
              .id(Field.description)
            imageAttachments
          }
          .padding(.horizontal, 20)
          .padding(.top, 20)
          .padding(.bottom, 32)
        }
        .onChange(of: focusedField) { field in
          guard let field else { return }
          DispatchQueue.main.async {
            withAnimation(.easeOut(duration: 0.2)) {
              proxy.scrollTo(field, anchor: .center)
            }
          }
        }
      }
    }
  }

  private var reportTypeSelector: some View {
    ReportTypeSelectionView(
      selectedType: $selectedReportType
    )
  }

  private var headerView: some View {
    ZStack {
      HStack {
        Button(
          action: { dismiss() },
          label: {
            Image(systemName: "xmark")
              .font(.body.weight(.semibold))
              .frame(width: 28, height: 28)
              .foregroundStyle(Color.fgDefault)
          }
        )
        .accessibilityLabel(ZeroBugsStrings.value("common.close"))
        Spacer()
        sendButton
      }
      .padding(.horizontal, 16)
      .frame(maxWidth: .infinity)
      Text(titleForReportType)
        .foregroundStyle(.primary)
        .font(.title3.weight(.semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.85)
    }
    .frame(height: 60)
  }

  private var sendButton: some View {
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
          let presentation = submissionPresentation(for: result)
          if presentation.shouldDismiss {
            dismiss()
          }
          submissionError = presentation.error
          submissionState = .idle
        }
      },
      label: {
        if submissionState == .submitting {
          ProgressView()
            .tint(Color.fgOnAccent)
            .padding(.horizontal, 18)
            .frame(height: 36)
            .background(
              Color.bgAccentEmphasis,
              in: Capsule()
            )
        } else {
          Text(ZeroBugsStrings.value("common.send"))
            .font(.callout)
            .fontWeight(.semibold)
            .foregroundStyle(canSubmit ? Color.fgOnAccent : Color.fgSubtle)
            .padding(.horizontal, 18)
            .frame(height: 36)
            .background(
              canSubmit ? Color.bgAccentEmphasis : Color.bgMuted,
              in: Capsule()
            )
        }
      }
    )
    .disabled(!canSubmit)
  }

  private func fieldTitle(text: String) -> some View {
    Text(text)
      .font(.subheadline)
      .foregroundStyle(Color.fgMuted)
  }

  private var emailField: some View {
    VStack(alignment: .leading, spacing: 8) {
      fieldTitle(text: ZeroBugsStrings.value("form.email.title"))
      TextField(ZeroBugsStrings.value("form.email.placeholder"), text: $email)
        .font(.body)
        .tint(Color.fgAccent)
        .keyboardType(.emailAddress)
        .textContentType(.emailAddress)
        .autocapitalization(.none)
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
        .background(
          Color.bgSubtle,
          in: RoundedRectangle(cornerRadius: 12, style: .continuous)
        )
        .overlay {
          RoundedRectangle(cornerRadius: 12, style: .continuous)
            .stroke(Color.borderMuted.opacity(0.35), lineWidth: 1)
        }
        .focused($focusedField, equals: .email)
        .onSubmit {
          focusedField = nil
        }
    }
  }

  private var descriptionField: some View {
    VStack(alignment: .leading, spacing: 8) {
      fieldTitle(text: ZeroBugsStrings.value("form.description.title"))

      ZStack(alignment: .topLeading) {
        if description.isEmpty {
          Text(descriptionPlaceholder)
            .font(.body)
            .foregroundStyle(Color.fgSubtle)
            .padding(.top, 1)
        }
        CustomTextEditor(
          text: $description,
          minHeight: 120,
          maxLength: maxDescriptionLength
        )
        .frame(height: 132)
        .focused($focusedField, equals: .description)
        .onSubmit {
          focusedField = .email
        }
      }
      .padding(14)
      .background(
        Color.bgSubtle,
        in: RoundedRectangle(cornerRadius: 12, style: .continuous)
      )
      .overlay {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .stroke(Color.borderMuted.opacity(0.35), lineWidth: 1)
      }
    }
  }

  private var imageAttachments: some View {
    Group {
      if !selectedImages.isEmpty {
        imageGrid
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

  private var imageGrid: some View {
    ScrollView(.horizontal, showsIndicators: false) {
      HStack(spacing: 12) {
        ForEach(selectedImages, id: \.self) {
          imageGridItem(image: $0)
        }
      }
    }
  }

  private func imageGridItem(image: UIImage) -> some View {
    Image(uiImage: image)
      .resizable()
      .aspectRatio(contentMode: .fill)
      .frame(width: 112, height: 144)
      .clipped()
      .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
      .overlay {
        RoundedRectangle(cornerRadius: 12, style: .continuous)
          .stroke(Color.borderMuted.opacity(0.35), lineWidth: 1)
      }
      .accessibilityHidden(true)
  }

  private var canSubmit: Bool {
    !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      && submissionState != .submitting
      && email.isValidEmail
  }

  private var titleForReportType: String {
    switch selectedReportType {
    case .bug, .none: return ZeroBugsStrings.value("report_type.bug")
    case .question: return ZeroBugsStrings.value("report_type.question")
    case .suggestion: return ZeroBugsStrings.value("report_type.suggestion")
    }
  }

  private var descriptionPlaceholder: String {
    switch selectedReportType {
    case .bug, .none:
      return ZeroBugsStrings.value("form.description.bug_placeholder")
    case .suggestion:
      return ZeroBugsStrings.value("form.description.suggestion_placeholder")
    case .question:
      return ZeroBugsStrings.value("form.description.question_placeholder")
    }
  }
}

struct ReportSheetContentHeightPreferenceKey: PreferenceKey {
  static let defaultValue: CGFloat = 0

  static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
    value = nextValue()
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
  @Binding var text: String
  let minHeight: CGFloat
  let maxLength: Int?

  init(text: Binding<String>, minHeight: CGFloat, maxLength: Int? = nil) {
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
    textView.tintColor = UIColor.fgAccent
    textView.textContainerInset = UIEdgeInsets(top: 0, left: 0, bottom: 0, right: 0)
    textView.textContainer.lineFragmentPadding = 0
    textView.autocorrectionType = .yes
    textView.spellCheckingType = .yes
    return textView
  }

  func updateUIView(_ uiView: UITextView, context: Context) {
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
extension String {
  var isValidEmail: Bool {
    let emailRegEx = "[A-Z0-9a-z._%+-]+@[A-Za-z0-9.-]+\\.[A-Za-z]{2,}"
    let emailTest = NSPredicate(format: "SELF MATCHES %@", emailRegEx)
    return emailTest.evaluate(with: self)
  }
}
