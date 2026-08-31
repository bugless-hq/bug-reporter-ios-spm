import SwiftUI

struct ReportTypeSelectionView: View {
  @Binding var selectedType: ReportType?
  @AppStorage("isShakeToReportDisabled") private var isShakeToReportDisabled = false

  var body: some View {
    VStack(alignment: .leading, spacing: 28) {
      headerView
      optionsView
      shakeToggleView
    }
    .padding(.top, 36)
    .padding(.horizontal, 20)
  }

  private var headerView: some View {
    Text(
      String(
        format: ZeroBugsStrings.value("selection.title"),
        locale: .current,
        ZeroBugsStrings.hostAppName
      )
    )
    .font(.title3)
    .fontWeight(.semibold)
    .foregroundStyle(.primary)
    .multilineTextAlignment(.center)
  }

  private var optionsView: some View {
    VStack {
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
        .foregroundStyle(Color.borderMuted)
      HStack {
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
      HStack {
        Text(reportType.displayName)
          .font(.body)
          .fontWeight(.semibold)
          .foregroundStyle(Color.fgMuted)
        Spacer()
        // Icon
        Image(systemName: reportType.iconName)
          .font(.body)
          .frame(width: 28, height: 28)
          .foregroundStyle(reportType.color)
      }
      .padding(.vertical, 16)
      .padding(.horizontal, 24)
      .contentShape(Rectangle())
    }
    .background(Color.bgAccentEmphasis, in: Capsule())
  }
}

#Preview {
  ReportTypeSelectionView(
    selectedType: .constant(.bug)
  )
}
