import SwiftUI

/// Why the plan does not fit the times on screen, and the bedtime that fixes
/// it. It has no close and no warning colour: it leaves once the times fit.
struct BBScheduleFit: View {
    let misfit: SleepScheduleMisfit
    /// Says that the times on screen are not saved yet.
    var isHeld = false
    /// Takes the bedtime the button names.
    let onMove: (_ bedtimeMinutes: Int) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
            BBSteppedText("schedule.fit_title".l)
                .foregroundStyle(BBTheme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            line((misfit.direction == .dayTooShort ? "schedule.fit_more" : "schedule.fit_less").l)
            value("schedule.fit_row_plan".l, minutes: misfit.neededDayMinutes)
            value("schedule.fit_row_schedule".l, minutes: misfit.scheduledDayMinutes)
            value("dayplan.row_difference".l, minutes: misfit.differenceMinutes)
            if isHeld { line("schedule.fit_not_saved".l) }
            if let bedtime = misfit.fixBedtimeMinutes {
                Button { onMove(bedtime) } label: {
                    BBActionLabel(ReportFormat.sentence("schedule.move_bedtime_fmt".l,
                                                        value: SleepPlanText.clock(bedtime)))
                }
                // Without it, the whole List row takes the tap.
                .buttonStyle(.borderless)
                .accessibilityIdentifier("schedule.fit.move")
            } else {
                line("schedule.fit_change_wake".l)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("schedule.fit")
    }

    private func line(_ text: String) -> some View {
        Text(text)
            .font(Self.textFont)
            .foregroundStyle(BBTheme.Colors.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func value(_ label: String, minutes: Int) -> some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
            Text(label)
                .font(Self.textFont)
                .foregroundStyle(BBTheme.Colors.textSecondary)
            BBTheme.Typography.metricSmall(DurationText.minutes(minutes))
                .foregroundStyle(BBTheme.Colors.textPrimary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }

    private static var textFont: Font {
        BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded)
    }
}
