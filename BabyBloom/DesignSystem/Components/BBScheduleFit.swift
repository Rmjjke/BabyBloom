import SwiftUI

/// Why the plan does not fit the times on screen, and the bedtime that fixes
/// it. It has no close and no warning colour: it leaves once the times fit.
struct BBScheduleFit: View {
    let misfit: SleepScheduleMisfit
    /// Says that the times on screen are not saved yet.
    var isHeld = false
    /// The card's and its button's ids start with it.
    var identifierPrefix = "schedule"
    /// Takes the bedtime the button names.
    let onMove: (_ bedtimeMinutes: Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
            BBSteppedText("schedule.fit_title".l)
                .foregroundStyle(BBTheme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            line(misfit.reason)
            ForEach(misfit.rows, id: \.label) { value($0.label, $0.value) }
            if isHeld { line("schedule.fit_not_saved".l) }
            if let bedtime = misfit.fixBedtimeMinutes {
                Button { onMove(bedtime) } label: {
                    BBActionLabel(SleepPlanText.moveBedtime(to: bedtime))
                }
                // Without it, the whole List row takes the tap.
                .buttonStyle(.borderless)
                .accessibilityIdentifier(identifierPrefix + ".fit.move")
            } else {
                line("schedule.fit_change_wake".l)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifierPrefix + ".fit")
    }

    private func line(_ text: String) -> some View {
        Text(text)
            .font(Self.textFont)
            .foregroundStyle(BBTheme.Colors.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func value(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
            Text(label)
                .font(Self.textFont)
                .foregroundStyle(BBTheme.Colors.textSecondary)
            BBTheme.Typography.metricSmall(value)
                .foregroundStyle(BBTheme.Colors.textPrimary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private static var textFont: Font {
        BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded)
    }
}
