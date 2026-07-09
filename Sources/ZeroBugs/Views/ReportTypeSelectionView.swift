import StationheadDesignSystem
import SwiftUI

struct ReportTypeSelectionView: View {
  @Binding var selectedType: ReportType?
  @AppStorage("isShakeToReportDisabled") private var isShakeToReportDisabled = false

  var body: some View {
    VStack(spacing: 24) {
      headerView
      optionsView
      shakeToggleView
    }
    .preferredColorScheme(.dark)
    .padding(.top, 32)
    .padding(.horizontal, 16)
  }

  private var headerView: some View {
    Text("Send feedback to Stationhead")
      .font(.body)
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
          Text("Shake phone to send feedback")
            .foregroundStyle(.primary)
            .font(.subheadline)
          Text("Toggle off to disable")
            .foregroundStyle(Color.fgMuted)
            .font(.caption)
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
      .padding(16)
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
          .font(.subheadline)
          .fontWeight(.semibold)
          .foregroundColor(.primary)
        Spacer()
        // Icon
        IconImage(reportType.iconName, size: .init(width: 24, height: 24))
          .foregroundStyle(reportType.color)
      }
      .padding(.vertical, 14)
      .padding(.horizontal, 24)
      .contentShape(Rectangle())
    }
    .background(Color.bgSubtle, in: Capsule())
  }
}

#Preview {
  ReportTypeSelectionView(
    selectedType: .constant(.bug)
  )
}
