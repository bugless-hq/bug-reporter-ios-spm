import SwiftUI

struct ReportTypeSelectionView: View {
  @Binding var selectedType: ReportType?
  @AppStorage("isShakeToReportDisabled") private var isShakeToReportDisabled = false

  var body: some View {
    ScrollView(.vertical, showsIndicators: false) {
      VStack(alignment: .leading, spacing: 24) {
        headerView
        optionsView
        shakeToggleView
      }
      .padding(.top, 28)
      .padding(.horizontal, 20)
      .padding(.bottom, 24)
    }
    .background(Color.bgDefault)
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
    .foregroundStyle(Color.fgDefault)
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
      .padding(.top, 16)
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
        Image(systemName: reportType.iconName)
          .font(.body.weight(.semibold))
          .frame(width: 36, height: 36)
          .foregroundStyle(reportType.color)
          .background(reportType.color.opacity(0.14), in: Circle())
        Text(reportType.displayName)
          .font(.body)
          .fontWeight(.semibold)
          .foregroundStyle(Color.fgDefault)
        Spacer()
        Image(systemName: "chevron.right")
          .font(.footnote.weight(.semibold))
          .foregroundStyle(Color.fgSubtle)
      }
      .padding(.vertical, 12)
      .padding(.horizontal, 14)
      .frame(minHeight: 60)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .background(
      Color.bgSubtle,
      in: RoundedRectangle(cornerRadius: 16, style: .continuous)
    )
    .overlay {
      RoundedRectangle(cornerRadius: 16, style: .continuous)
        .stroke(
          isSelected ? reportType.color : Color.borderMuted.opacity(0.35),
          lineWidth: isSelected ? 1.5 : 1
        )
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(reportType.displayName)
  }
}

#Preview {
  ReportTypeSelectionView(
    selectedType: .constant(.bug)
  )
}
