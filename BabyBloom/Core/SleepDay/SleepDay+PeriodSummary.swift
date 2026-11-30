import Foundation

/// The sleep-day reading of a period for `PeriodSummary`. Each piece is
/// passed on its own, so the totals stay time asleep and the longest sleep
/// stays the longest stretch; only the date it is filed on changes: a night's
/// pieces go to the night's morning, a nap to its own date.
///
/// The app target only: the widget does not build `PeriodSummary`.
extension SleepDays {
    /// - Parameters:
    ///   - notBefore: sleep before this moment is cut off. A period that
    ///     starts mid-day (the report, since the last visit) passes its start;
    ///     one that starts at midnight passes nil, because its first day's
    ///     night began the evening before and is that day's in full.
    ///   - includeRunning: whether a sleep still running counts up to `now`.
    ///     It joins its night either way.
    static func periodSleeps(_ days: [SleepDay], notBefore: Date? = nil, includeRunning: Bool = true,
                             now: Date = AppClock.now) -> [(day: Date, start: Date, end: Date)] {
        days.flatMap { day in
            (day.nights.flatMap(\.pieces) + day.naps).compactMap { piece in
                guard includeRunning || !piece.isRunning else { return nil }
                let start = max(piece.start, notBefore ?? piece.start)
                let end = piece.resolvedEnd(now: now)
                guard end > start else { return nil }
                return (day: day.date, start: start, end: end)
            }
        }
    }
}

extension PeriodSummary.Input {
    /// A period's input with its sleep read by sleep day. `pieces` should
    /// reach `SleepDays.lookBack` before `start`. A period that starts after
    /// its first midnight leaves out the sleep before `start`.
    init(feeds: [Date] = [], sleepPieces pieces: [SleepPiece], otherEntries: [Date] = [],
         start: Date, end: Date, rule: SleepJoinRule, includeRunning: Bool = true,
         now: Date = AppClock.now, calendar: Calendar) {
        let last = end > start ? end.addingTimeInterval(-1) : start
        let days = SleepDays.make(pieces, from: start, through: last, rule: rule, expectedNaps: 0,
                                  now: now, calendar: calendar)
        let midDay = start > calendar.startOfDay(for: start) ? start : nil
        self.init(feeds: feeds, otherEntries: otherEntries)
        sleepsOnDays = SleepDays.periodSleeps(days, notBefore: midDay, includeRunning: includeRunning, now: now)
    }
}
