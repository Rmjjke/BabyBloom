import SwiftUI

/// The wake time and the bedtime, one row each: a `List` makes them two rows.
/// Their limits come from the schedule, so every page that sets one offers
/// the same times. The line that says the limits is `limits`.
struct BBScheduleTimes: View {
    let schedule: SleepSchedule
    let focus: AccessibilityFocusState<SleepScheduleEdit.Time?>.Binding
    /// The pickers' ids start with it: the schedule screen's and onboarding's
    /// page are told apart.
    var identifierPrefix = "schedule"
    let onChange: (SleepScheduleEdit.Time, Int) -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @TimeEntryChoice private var entry
    @State private var reasons: [SleepScheduleEdit.Time: String] = [:]

    var body: some View {
        row(.wake, label: "schedule.wake".l, identifier: identifierPrefix + ".wake")
        row(.bedtime, label: "schedule.bedtime".l, identifier: identifierPrefix + ".bedtime")
    }

    /// The limits in words, or a parent finds only that a picker stops.
    static var limits: SpokenText {
        let wake = SleepPlanText.clockRange(SleepScheduleLimits.wake)
        let others = [SleepPlanText.clock(SleepScheduleLimits.latestBedtime),
                      DurationText.minutes(SleepScheduleLimits.night.lowerBound),
                      DurationText.minutes(SleepScheduleLimits.night.upperBound)]
        let format = "schedule.limits_fmt".l
        return SpokenText(ReportFormat.sentence(format, values: [wake.shown] + others),
                          spoken: ReportFormat.sentence(format, values: [wake.spoken] + others))
    }

    private func row(_ time: SleepScheduleEdit.Time, label: String, identifier: String) -> some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
            line(time, label: label, identifier: identifier)
            if let reason = reasons[time] {
                BBTypedTimeReason(text: reason, identifier: identifier)
            }
        }
    }

    private func line(_ time: SleepScheduleEdit.Time, label: String, identifier: String) -> some View {
        let picker = picker(time, label: label, identifier: identifier)
        return Group {
            if dynamicTypeSize.isAccessibilitySize {
                stacked(label, picker)
            } else {
                // One picker while it fits: each one here is a UIDatePicker.
                BBFirstFit {
                    HStack(spacing: 0) {
                        title(label)
                        Spacer(minLength: BBTheme.Spacing.sm)
                        picker.fixedSize()
                    }
                } otherwise: {
                    stacked(label, picker)
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }

    private func stacked(_ label: String, _ picker: some View) -> some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
            title(label).fixedSize(horizontal: false, vertical: true)
            picker.fixedSize()
        }
    }

    /// The picker has the label for VoiceOver, so it is read once.
    private func title(_ label: String) -> some View {
        Text(label)
            .font(BBTheme.Typography.scaled(17, relativeTo: .body, weight: .regular, design: .rounded))
            .foregroundStyle(BBTheme.Colors.textPrimary)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private func picker(_ time: SleepScheduleEdit.Time, label: String, identifier: String) -> some View {
        if entry == .keypad {
            // The range is read at the entry's end from the schedule this
            // body was drawn with; any change of it draws the body again.
            let schedule = schedule
            BBTypedTimeField(target: .minutes(value: schedule[time], range: { schedule.choices(for: time) }) {
                onChange(time, $0)
            }, identifier: identifier, label: label) { reasons[time] = $0 }
            .accessibilityFocused(focus, equals: time)
        } else {
            wheels(time, label: label, identifier: identifier)
        }
    }

    private func wheels(_ time: SleepScheduleEdit.Time, label: String, identifier: String) -> some View {
        let choices = schedule.choices(for: time)
        return DatePicker(label,
                          selection: Binding(get: { Self.date(schedule[time]) },
                                             set: { onChange(time, Self.minutes($0)) }),
                          in: Self.date(choices.lowerBound)...Self.date(choices.upperBound),
                          displayedComponents: .hourAndMinute)
            .datePickerStyle(.compact)
            .labelsHidden()
            .tint(BBTheme.Colors.primary)
            .accessibilityFocused(focus, equals: time)
            .accessibilityIdentifier(identifier)
            .sleepWallClock()
    }

    /// Minutes after midnight on one fixed GMT day, which no clock change
    /// shifts; the picker counts in GMT too.
    private static func date(_ minutes: Int) -> Date {
        Date(timeIntervalSinceReferenceDate: TimeInterval(minutes * 60))
    }

    private static func minutes(_ date: Date) -> Int {
        Int(date.timeIntervalSinceReferenceDate / 60)
    }
}
