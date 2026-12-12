import SwiftUI

/// The Time Entry in force, for a view: the one place a view reads the
/// setting, and redrawn when it changes.
@propertyWrapper
struct TimeEntryChoice: DynamicProperty {
    @AppStorage(TimeEntry.key) private var stored = TimeEntry.wheels

    var wrappedValue: TimeEntry { stored.inForce }
}

/// The time part of a date-and-time field under Keypad: what the typed field
/// works on and its id (the time chip's id in the stacked form).
struct BBTimeEntryTime {
    let target: TypedTimeTarget
    let identifier: String
    /// What the place puts on the typed field, as it does on its time chip
    /// (where VoiceOver goes after a refused save).
    var decorate: @MainActor (BBTypedTimeField) -> AnyView = { AnyView($0) }
}

extension TypedTimeTarget {
    /// The time of a `Date` on its own day. The bounds are the field's range
    /// cut to that day; a typed time is resolved to a moment (the first of a
    /// time shown twice) and compared as one, so a repeated hour cannot
    /// refuse a time the range holds.
    ///
    /// - Parameters:
    ///   - timeZone: the zone the binding counts in (GMT for the sleep
    ///     forms' wall clock, the device's elsewhere). A time that zone skips
    ///     is wrong.
    ///   - isSkipped: a further check of the place's own, for a wall clock
    ///     whose real zone is not `timeZone`.
    @MainActor
    static func dateTime(selection: Binding<Date>, lower: @escaping @MainActor () -> Date?,
                         upper: @escaping @MainActor () -> Date?, timeZone: TimeZone,
                         isSkipped: @escaping @MainActor (Date) -> Bool = { _ in false }) -> TypedTimeTarget {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let value = selection.wrappedValue
        // The day of the time shown, not of the binding: a value past a bound
        // shows the bound, and a typed time reads on that bound's day.
        let shown = clamp(value, lower(), upper())

        /// A bound as a moment, its minute taken whole: a lower bound inside
        /// a minute still lets that minute be typed.
        func resolved(_ minutes: Int) -> Date? {
            guard let date = TypedTimeDay.date(on: shown, minutes: minutes, calendar: calendar) else { return nil }
            let low = lower().map { calendar.dateInterval(of: .minute, for: $0)!.start }
            if let low, date < low { return nil }
            if let high = upper(), date > high { return nil }
            return clamp(date, lower(), upper())
        }

        return TypedTimeTarget(
            shown: TypedTimeDay.minutes(of: shown, calendar: calendar),
            revision: value,
            bounds: {
                let low = lower(), high = upper()
                guard low != nil || high != nil else { return nil }
                let day = calendar.dateInterval(of: .day, for: shown)!
                let first = low.map { $0 > day.start ? TypedTimeDay.minutes(of: $0, calendar: calendar) : 0 } ?? 0
                let last = high.map { $0 < day.end ? TypedTimeDay.minutes(of: $0, calendar: calendar) : 24 * 60 - 1 }
                    ?? 24 * 60 - 1
                return first...max(first, last)
            },
            evaluate: { minutes in
                guard let date = TypedTimeDay.date(on: shown, minutes: minutes, calendar: calendar),
                      !isSkipped(date) else { return .skipped }
                return resolved(minutes) == nil ? .outside : .accept(minutes)
            },
            apply: { minutes in
                if let date = resolved(minutes) { selection.wrappedValue = date }
            })
    }

    /// Minutes of a day (the schedule, My schedule, a reminder): a wall clock
    /// with no zone, so no time is skipped. `step` rounds before the check.
    @MainActor
    static func minutes(value: Int, range: @escaping @MainActor () -> ClosedRange<Int>, step: Int = 1,
                        apply: @escaping @MainActor (Int) -> Void) -> TypedTimeTarget {
        TypedTimeTarget(
            shown: value.clamped(to: range()),
            revision: value,
            bounds: { range() },
            evaluate: { minutes in
                let rounded = TypedTimeReading.round(minutes, step: step)
                return range().contains(rounded) ? .accept(rounded) : .outside
            },
            apply: apply)
    }

    private static func clamp(_ date: Date, _ lower: Date?, _ upper: Date?) -> Date {
        var date = date
        if let lower, date < lower { date = lower }
        if let upper, date > upper { date = upper }
        return date
    }
}
