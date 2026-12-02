import Foundation

/// A text on screen and what VoiceOver says for it: "≈" is read as a word,
/// and a dash as the words of a range.
struct SpokenText: Equatable, Sendable {
    let shown: String
    let spoken: String

    init(_ shown: String, spoken: String? = nil) {
        self.shown = shown
        self.spoken = spoken ?? shown
    }
}

/// The plan's times, lengths and ranges as text. A planned one is rounded
/// here and has "≈"; a time of the schedule is exact. What must stay on one
/// line (a time and its AM/PM, a number and its unit) is held together.
enum SleepPlanText {
    /// An exact clock time, from minutes after midnight.
    static func clock(_ minutes: Int) -> String {
        let day = AppClock.now
        let date = SleepBasePlan.Slot.date(minutes, on: day, calendar: .current)
        return clock(date ?? day)
    }

    /// The time a record was logged with.
    static func clock(_ date: Date) -> String { ReportFormat.glued(date.appTimeOfDay) }

    static func clockRange(_ range: ClosedRange<Int>) -> SpokenText {
        timeRange(from: SpokenText(clock(range.lowerBound)), to: SpokenText(clock(range.upperBound)))
    }

    static func clockRange(from start: Date, to end: Date) -> SpokenText {
        timeRange(from: SpokenText(clock(start)), to: SpokenText(clock(end)))
    }

    static func plannedTime(_ minutes: Int) -> SpokenText {
        approximate(clock(SleepPlanRounding.rounded(minutes)))
    }

    static func plannedRange(_ slot: SleepBasePlan.Slot) -> SpokenText {
        timeRange(from: plannedTime(slot.start), to: plannedTime(slot.end))
    }

    static func plannedLength(_ minutes: Int) -> SpokenText {
        approximate(DurationText.minutes(SleepPlanRounding.rounded(minutes)))
    }

    /// «1–2», or the number alone where both ends are the same.
    static func numbers(_ range: ClosedRange<Int>) -> SpokenText {
        guard range.lowerBound < range.upperBound else { return SpokenText("\(range.lowerBound)") }
        return SpokenText(String(format: "dayplan.range_numbers_fmt".l, range.lowerBound, range.upperBound),
                          spoken: String(format: "dayplan.a11y_span_fmt".l,
                                         "\(range.lowerBound)", "\(range.upperBound)"))
    }

    /// The running sleep's title.
    static func sleepingTitle(nightContinues: Bool) -> String {
        (nightContinues ? "nextsleep.night_continues" : "status.sleeping_now").l
    }

    /// The button that saves this bedtime.
    static func moveBedtime(to minutes: Int) -> String {
        ReportFormat.sentence("schedule.move_bedtime_fmt".l, value: clock(minutes))
    }

    private static func approximate(_ text: String) -> SpokenText {
        SpokenText(String(format: "dayplan.approx_fmt".l, text),
                   spoken: String(format: "dayplan.a11y_approx_fmt".l, text))
    }

    private static func timeRange(from start: SpokenText, to end: SpokenText) -> SpokenText {
        SpokenText(String(format: "dayplan.range_fmt".l, start.shown, end.shown),
                   spoken: String(format: "dayplan.a11y_range_fmt".l, start.spoken, end.spoken))
    }
}

/// The fit check in words: the same on Home and beside the schedule's times.
extension SleepScheduleMisfit {
    var reason: String { (direction == .dayTooShort ? "schedule.fit_more" : "schedule.fit_less").l }

    var rows: [(label: String, value: String)] {
        [("schedule.fit_row_plan".l, DurationText.minutes(neededDayMinutes)),
         ("schedule.fit_row_schedule".l, DurationText.minutes(scheduledDayMinutes)),
         ("dayplan.row_difference".l, DurationText.minutes(differenceMinutes))]
    }
}
