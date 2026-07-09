import PhotosUI
import StationheadDesignSystem
import SwiftUI

enum SubmissionState: Equatable {
  case idle
  case submitting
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
  @FocusState private var focusedField: Field?

  @State private var useFullScreen = false
  @State private var height: CGFloat = 364
  var heightUpdateCallback: (CGFloat, Bool) -> Void = { _, _ in }

  private let maxDescriptionLength = 2500

  enum Field {
    case description
    case email
  }

  let prefillDescription: String?
  let prefillEmail: String?
  let prefillImage: UIImage?

  let onSubmit: (BugReportValues, @escaping () -> Void) -> Void

  init(
    prefillDescription: String? = nil,
    prefillEmail: String? = nil,
    prefillImage: UIImage?,
    onSubmit: @escaping (BugReportValues, @escaping () -> Void) -> Void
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
      .overlay(
        GeometryReader { geo in
          Color.clear
            .preference(key: SizePreferenceKey.self, value: geo.size)
        }
      )
      .onPreferenceChange(SizePreferenceKey.self) { newSize in
        withAnimation {
          height = newSize.height
        }
      }
      .background(Color.bgDefault)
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
              focusedField = email.isEmpty ? .email : .description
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
      .preferredColorScheme(.dark)
  }

  @ViewBuilder
  private var contentView: some View {
    reportFlowView
      .animation(
        .spring(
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
    }
  }

  private var formView: some View {
    VStack {
      headerView
      VStack(spacing: 16) {
        emailField
        descriptionField
        Spacer()
        imageAttachments
      }
      .frame(maxHeight: .infinity)
      .padding(.horizontal, 16)
      .padding(.bottom, 16)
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
            IconImage(.close, size: .init(width: 24, height: 24))
              .foregroundStyle(Color.fgDefault)
          }
        )
        Spacer()
        sendButton
      }
      .padding(.horizontal, 16)
      .padding(.vertical, 12)
      .frame(maxWidth: .infinity)
      Text(titleForReportType)
        .foregroundStyle(.primary)
        .font(.body.bold())
    }
    .frame(height: 56)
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
        ) {
          dismiss()
          submissionState = .idle
        }
      },
      label: {
        if submissionState == .submitting {
          ProgressView()
            .padding(.horizontal, 16)
            .frame(height: 32)
            .background(
              canSubmit ? Color.bgAccentEmphasis : Color.bgMuted,
              in: Capsule()
            )
        } else {
          Text("Send")
            .font(.footnote)
            .fontWeight(.semibold)
            .foregroundStyle(canSubmit ? Color.fgDefault : Color.fgSubtle)
            .padding(.horizontal, 16)
            .frame(height: 32)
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
      .font(.footnote)
      .foregroundStyle(Color.fgMuted)
  }

  private var emailField: some View {
    VStack(alignment: .leading, spacing: 2) {
      fieldTitle(text: "Email Address")
      TextField("Your email address", text: $email)
        .font(.callout)
        .tint(Color.fgAccent)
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
        fieldTitle(text: "Description")
      }

      ZStack(alignment: .topLeading) {
        if description.isEmpty {
          Text(descriptionPlaceholder)
            .font(.callout)
            .foregroundStyle(Color.fgSubtle)
        }
        CustomTextEditor(
          text: $description,
          minHeight: 120,
          maxLength: maxDescriptionLength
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
        .aspectRatio(contentMode: .fill)
        .frame(width: 40, height: 64)
        .clipped()
        .cornerRadius(4)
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
      Text("Sending report...")
        .font(.subheadline)
        .foregroundColor(.secondary)
    }
    .frame(maxWidth: .infinity)
    .padding(.vertical, 24)
  }

  private var canSubmit: Bool {
    !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      && submissionState != .submitting
      && email.isValidEmail
  }

  private var titleForReportType: String {
    switch selectedReportType {
    case .bug, .none: return "Report an issue"
    case .question: return "Ask a question"
    case .suggestion: return "Suggest a feature"
    }
  }

  private var descriptionPlaceholder: String {
    switch selectedReportType {
    case .bug, .none:
      return "Briefly explain the issue you're experiencing, or describe what's not working."
    case .suggestion:
      return "Briefly describe a feature you would like to see added to the app."
    case .question:
      return "Ask your question here."
    }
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
    textView.font = UIFont.systemFont(ofSize: 16)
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
