import SwiftUI

struct ReportTypeSelectionView: View {
  @Binding var selectedType: ReportType?
  @AppStorage("isShakeToReportDisabled") private var isShakeToReportDisabled = false
  @State private var contentHeight: CGFloat = 0

  var body: some View {
    VStack(alignment: .leading, spacing: 24) {
      headerView
      optionsView
      shakeToggleView
    }
    .padding(.top, 28)
    .padding(.horizontal, 20)
    .padding(.bottom, 24)
    .background {
      GeometryReader { geometry in
        Color.clear.preference(
          key: ReportSheetContentHeightPreferenceKey.self,
          value: geometry.size.height
        )
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .onPreferenceChange(ReportSheetContentHeightPreferenceKey.self) { measuredHeight in
      contentHeight = measuredHeight
    }
  }

  private var headerView: some View {
    Text(
      String(
        format: ZeroBugsStrings.value("selection.title"),
        locale: .current,
        ZeroBugsStrings.hostAppName
      )
    )
    .font(.title2.weight(.semibold))
    .multilineTextAlignment(.leading)
  }

  private var optionsView: some View {
    VStack(spacing: 10) {
      ForEach(ReportType.allCases, id: \.self) { reportType in
        ReportTypeOptionView(
          reportType: reportType,
          isSelected: selectedType == reportType
        ) {
          withAnimation {
            selectedType = reportType
          }
        }
      }
    }
  }

  private var shakeToggleView: some View {
    VStack(spacing: 0) {
      Divider()
        .overlay(Color.borderMuted.opacity(0.4))
      HStack(spacing: 16) {
        VStack(alignment: .leading, spacing: 2) {
          Text(ZeroBugsStrings.value("selection.shake.title"))
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(.primary)
            .font(.body)
          Text(ZeroBugsStrings.value("selection.shake.subtitle"))
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(Color.fgMuted)
            .font(.footnote)
        }
        Spacer()
        Toggle(
          "",
          isOn: .init(
            get: { !isShakeToReportDisabled },
            set: { newValue in
              isShakeToReportDisabled = !newValue
            }
          )
        )
          .labelsHidden()
          .tint(Color.fgAccent)
      }
    }
  }
}

struct ReportTypeOptionView: View {
  let reportType: ReportType
  let isSelected: Bool
  let onTap: () -> Void

  var body: some View {
    Button(action: onTap) {
      HStack(spacing: 14) {
        Text(reportType.displayName)
          .font(.body)
          .fontWeight(.semibold)
          .foregroundStyle(Color.fgMuted)
        Spacer()
        Image(systemName: reportType.iconName)
          .font(.body)
          .frame(width: 28, height: 28)
          .foregroundStyle(reportType.color)
      }
      .padding(.vertical, 16)
      .padding(.horizontal, 14)
      .contentShape(Capsule())
    }
    .background(
      Color.bgSubtle,
      in: Capsule()
    )
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(reportType.displayName)
  }
}

#Preview {
  ReportTypeSelectionView(
    selectedType: .constant(.bug)
  )
}
