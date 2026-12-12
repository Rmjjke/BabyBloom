import SwiftUI

/// Which "N min ago" rows the sleep timer's "Earlier…" offers: any number of
/// them, none included.
struct EarlierTimesView: View {
    @Binding var minutes: [Int]

    var body: some View {
        List {
            BBScreenListHeading(title: "sleeplog.earlier_times".l)
            Section {
                ForEach(SleepPlanDeviceSettings.earlierChoices, id: \.self, content: row)
            } footer: {
                SleepScheduleFooter("sleeplog.earlier_times_footer".l)
            }
        }
        .bbReadableList()
        .bbScreenTitle("sleeplog.earlier_times".l)
    }

    private func row(_ choice: Int) -> some View {
        let isOn = minutes.contains(choice)
        return Button { toggle(choice) } label: {
            HStack(spacing: 0) {
                Text(PluralFamily.sleepLogAgo.text(choice).gluingNumbersToUnits)
                    .font(BBTheme.Typography.scaled(17, relativeTo: .body, weight: .regular, design: .rounded))
                    .foregroundStyle(BBTheme.Colors.textPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: BBTheme.Spacing.sm)
                // Always there, so a row does not rewrap when it is chosen.
                Image(systemName: "checkmark")
                    .font(BBTheme.Typography.scaled(17, relativeTo: .body, weight: .semibold))
                    .foregroundStyle(BBTheme.Colors.primary)
                    .opacity(isOn ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("schedule.earlier.\(choice)")
    }

    private func toggle(_ choice: Int) {
        let settings = SleepPlanDeviceSettings()
        settings.setEarlierMinutes(minutes.contains(choice) ? minutes.filter { $0 != choice } : minutes + [choice])
        minutes = settings.earlierMinutes
    }
}
