import Foundation

/// Sleep read by sleep day for every reader that counts it: Home's today, the
/// weekly card, the report, the PDF summary, the offer cards and the Sleep
/// tab's Today tiles and bars all build their period from this one value, so
/// a day's total cannot differ between them. A night's pieces are filed on its morning, whole; a nap on its date.
///
/// The rules of the reading, the same for every reader:
/// - a running piece joins its night but counts in no total, as before;
/// - a piece is held at `now`: one that starts later is dropped and one that
///   ends later counts up to `now`, so a clock pinned behind the real one
///   cannot count sleep that has not happened;
/// - a period that starts mid-day leaves out the sleep before its start.
///
/// The app target only, like the adapter it feeds (the widget has
/// `SleepDays.lastSleep`). A reader given no reading counts as 1.4.0 did.
struct SleepDayReading: Sendable {
    /// Every piece the period may need: from `SleepDays.lookBack` before its
    /// first midnight on.
    var pieces: [SleepPiece]
    var rule: SleepJoinRule
    var now: Date

    func summaryInput(feeds: [Date] = [], otherEntries: [Date] = [], start: Date, end: Date,
                      calendar: Calendar) -> PeriodSummary.Input {
        PeriodSummary.Input(feeds: feeds, sleepPieces: held, otherEntries: otherEntries,
                            start: start, end: end, rule: rule, includeRunning: false,
                            now: now, calendar: calendar)
    }

    func summary(start: Date, end: Date, calendar: Calendar) -> PeriodSummary {
        PeriodSummary.make(start: start, end: end,
                           input: summaryInput(start: start, end: end, calendar: calendar),
                           calendar: calendar)
    }

    /// The sleep of the calendar day holding `day`: its night (filed on its
    /// morning) and its naps. Tonight's sleep belongs to tomorrow.
    func total(day: Date, calendar: Calendar) -> TimeInterval {
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start) else { return 0 }
        return summary(start: start, end: end, calendar: calendar).totalSleep
    }

    /// Sleeps filed in `[start, end)`: each night once, however many pieces it
    /// has, and each nap. A running one counts, as a record did. A period
    /// that starts mid-day counts only what ends after its start.
    func sleepCount(start: Date, end: Date, calendar: Calendar) -> Int {
        guard end > start else { return 0 }
        let days = SleepDays.make(held, from: start, through: end.addingTimeInterval(-1), rule: rule,
                                  expectedNaps: 0, now: now, calendar: calendar)
        let midDay = start > calendar.startOfDay(for: start)
        let ends = days.flatMap { day in day.nights.map(\.end) + day.naps.map { $0.resolvedEnd(now: now) } }
        return ends.filter { !midDay || $0 > start }.count
    }

    /// The pieces filed on the calendar day holding `day`: its night's pieces
    /// (a night with one waking is two) and its naps. Unlike `sleepCount`,
    /// each record counts, as the Sleep tab's "episodes" counted records. A
    /// running one counts too.
    func pieceCount(day: Date, calendar: Calendar) -> Int {
        let date = calendar.startOfDay(for: day)
        let days = SleepDays.make(held, from: date, through: date, rule: rule, expectedNaps: 0, now: now,
                                  calendar: calendar)
        return days.reduce(0) { count, day in
            count + day.nights.reduce(0) { $0 + $1.pieces.count } + day.naps.count
        }
    }

    /// The pieces as they stand at `now`.
    private var held: [SleepPiece] {
        pieces.compactMap { piece in
            guard piece.start < now else { return nil }
            var piece = piece
            if let end = piece.end, end > now { piece.end = now }
            return piece
        }
    }
}

extension SleepDayReading {
    /// The reading the store bridges pass on: nil with the day plan off, so
    /// every reader keeps its 1.4.0 count. `since` keeps a view's whole
    /// history out of the split it runs on every redraw; it should reach
    /// `SleepDays.lookBack` before the first day the reader shows.
    static func current(baby: Baby?, sleeps: [SleepEntry], now: Date = AppClock.now, since: Date? = nil,
                        on: Bool = DayPlanFlag.isOn) -> SleepDayReading? {
        guard on, let baby else { return nil }
        let kept = since.map { since in sleeps.filter { $0.startTime >= since } } ?? sleeps
        return SleepDayReading(pieces: kept.map(SleepPiece.init), rule: baby.sleepJoinRule, now: now)
    }
}
