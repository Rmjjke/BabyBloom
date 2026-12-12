import SwiftUI

/// The add form's "the baby is still asleep" switch, with what it does below.
/// The description is an element of its own and takes the full width: in the
/// switch's label at AX2 the Russian one ran to seven lines.
struct SleepStillAsleepField: View {
    @Binding var isOn: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
            stillAsleepSwitch
            Text("sleeprecord.still_asleep_hint".l)
                .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded))
                .foregroundStyle(BBTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Beside its title while every word keeps whole there, else under it, as
    /// the medication reminder's switch stands.
    private var stillAsleepSwitch: some View {
        let text = "sleeprecord.still_asleep".l
        return ViewThatFits(in: .horizontal) {
            ProbedIdealWidth {
                Toggle(isOn: $isOn) { title(text) }
                    .toggleStyle(.bbRow)
                    .tint(BBTheme.Colors.primary)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("sleep.add.still_going")
                // The same row one word a line: its ideal width is the
                // narrowest the drawn row keeps every word whole at.
                Toggle(isOn: .constant(false)) { title(text.oneWordALine) }
                    .toggleStyle(.bbRow)
                    .hidden()
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
                // The switch carries the title for VoiceOver.
                title(text)
                    .accessibilityHidden(true)
                Toggle(isOn: $isOn) { Text(text) }
                    .labelsHidden()
                    .fixedSize()
                    .tint(BBTheme.Colors.primary)
                    .accessibilityIdentifier("sleep.add.still_going")
            }
        }
        .wordFitTypesetting()
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .font(BBTheme.Typography.scaled(17, relativeTo: .body, weight: .regular, design: .rounded))
            .foregroundStyle(BBTheme.Colors.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
    }
}
