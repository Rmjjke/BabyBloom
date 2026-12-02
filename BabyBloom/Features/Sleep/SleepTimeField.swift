import SwiftUI

/// Where VoiceOver goes after a refused time. Stacked, a time is two pickers,
/// and the focus goes to the one with the clock.
struct SleepTimeFocus: Hashable {
    let field: SleepRecordField
    let hasClock: Bool
}

/// A sleep's start or end in a form with the day plan on: a wall-clock value,
/// which Save resolves and checks, and nothing later than now.
struct SleepTimeField: View {
    let field: SleepRecordField
    @Binding var times: SleepFormTimes
    let focus: AccessibilityFocusState<SleepTimeFocus?>.Binding

    var body: some View {
        BBLabeledDateTimePicker((field == .start ? "form.start_time" : "form.end_time").l) { label, components in
            picker(label, components)
                .datePickerStyle(.compact).tint(BBTheme.Colors.primary)
                .accessibilityFocused(focus, equals: SleepTimeFocus(
                    field: field, hasClock: components.contains(.hourAndMinute)))
                .accessibilityIdentifier(identifier + (components.contains(.date) ? "" : ".clock"))
        }
        .sleepWallClock()
        .sleepFieldBox()
    }

    private var identifier: String { field == .start ? "sleep.start" : "sleep.end" }

    @ViewBuilder
    private func picker(_ label: String, _ components: DatePickerComponents) -> some View {
        switch field {
        case .start:
            DatePicker(label, selection: $times.start.shown, in: times.startRange(now: AppClock.now),
                       displayedComponents: components)
        case .end:
            DatePicker(label, selection: $times.end.shown, in: times.endRange(now: AppClock.now),
                       displayedComponents: components)
        }
    }
}

extension View {
    /// A field's box in the sleep forms.
    func sleepFieldBox() -> some View {
        padding(BBTheme.Spacing.md).background(BBTheme.Colors.surface)
            .cornerRadius(BBTheme.Radius.md).bbShadow(BBTheme.Shadow.card)
    }
}
