import SwiftUI

/// Where VoiceOver goes after a refused time. Stacked, a time is two pickers,
/// and the focus goes to the one with the clock.
struct SleepTimeFocus: Hashable {
    let field: SleepRecordField
    let hasClock: Bool
}

/// A sleep's start or end in a form: a wall-clock value,
/// which Save resolves and checks, and nothing later than now.
struct SleepTimeField: View {
    let field: SleepRecordField
    @Binding var times: SleepFormTimes
    let focus: AccessibilityFocusState<SleepTimeFocus?>.Binding

    var body: some View {
        BBLabeledDateTimePicker((field == .start ? "form.start_time" : "form.end_time").l,
                                time: BBTimeEntryTime(target: target, identifier: identifier + ".clock") {
            AnyView($0.accessibilityFocused(focus, equals: SleepTimeFocus(field: field, hasClock: true)))
        }) { label, components in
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

    /// Keypad's field over the same wall-clock value and range as the
    /// picker's, read at the entry's end. A time the form's zone skips is
    /// wrong: the wall clock counts in GMT, which skips none.
    private var target: TypedTimeTarget {
        let times = $times
        switch field {
        case .start:
            return .dateTime(selection: $times.start.shown, lower: { nil },
                             upper: { times.wrappedValue.startRange(now: AppClock.now).upperBound },
                             timeZone: SleepWallTime.gmt,
                             isSkipped: { times.wrappedValue.isSkipped(.start, shown: $0) })
        case .end:
            return .dateTime(selection: $times.end.shown,
                             lower: { times.wrappedValue.endRange(now: AppClock.now).lowerBound },
                             upper: { times.wrappedValue.endRange(now: AppClock.now).upperBound },
                             timeZone: SleepWallTime.gmt,
                             isSkipped: { times.wrappedValue.isSkipped(.end, shown: $0) })
        }
    }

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
