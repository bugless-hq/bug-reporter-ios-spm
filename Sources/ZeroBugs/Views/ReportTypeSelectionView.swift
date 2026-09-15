import SwiftUI

struct ReportTypeSelectionView: View {
  @Binding var selectedType: ReportType?
  var locale: Locale?
  @AppStorage("isShakeToReportDisabled") private var isShakeToReportDisabled = false

  var body: some View {
    VStack(alignment: .leading, spacing: 28) {
      headerView
      optionsView
      shakeToggleView
    }
    .padding(.top, 24)
    .padding(.horizontal, 20)
    .padding(.bottom, 32)
  }

  private var headerView: some View {
    Text(
      String(
        format: ZeroBugsStrings.value("selection.title", locale: locale),
        locale: locale ?? .current,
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
          isSelected: selectedType == reportType,
          locale: locale
        ) {
          withAnimation {
            selectedType = reportType
          }
        }
      }
    }
  }

  private var shakeToggleView: some View {
    VStack(spacing: 16) {
      Divider()
        .foregroundStyle(Color.borderMuted)
      HStack {
        VStack(alignment: .leading, spacing: 2) {
          Text(ZeroBugsStrings.value("selection.shake.title", locale: locale))
            .fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(.primary)
            .font(.body)
          Text(ZeroBugsStrings.value("selection.shake.subtitle", locale: locale))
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
  let locale: Locale?
  let onTap: () -> Void

  var body: some View {
    if #available(iOS 17.0, *) {
      Button(action: onTap) {
        HStack {
          Text(reportType.displayName(in: locale))
            .font(.body)
            .fontWeight(.semibold)
            .foregroundStyle(.primary)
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
      .buttonStyle(.plain)
      .background(.background.secondary, in: Capsule())
    } else {
      Button(action: onTap) {
        HStack {
          Text(reportType.displayName(in: locale))
            .font(.body)
            .fontWeight(.semibold)
            .foregroundStyle(.primary)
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
      .buttonStyle(.plain)
      .background(Color.bgMuted, in: Capsule())
    }
  }
}

#Preview {
  ReportTypeSelectionView(
    selectedType: .constant(.bug), locale: nil
  )
}
