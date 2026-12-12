import Foundation

/// The day that has just ended, shown from the start of its night sleep to
/// the next morning's wake: its naps, its day sleep and its time awake, all
/// as logged.
///
/// Pure. The day is read as the plan read it at the night's start, so a nap
/// that two records touch counts once and a sleep the night joined is not a
/// nap.
struct SleepDaySummary: Equatable, Sendable {
    /// Midnight of the day that ended.
    let day: Date
    /// That day's morning wake as logged, in minutes from `day`; nil when no
    /// night ended that morning.
    let wakeMinutes: Int?
    /// That day's naps, in minutes from `day`, in order.
    let naps: [SleepDayFacts.Nap]
    /// The start of the night, in minutes from `day`: past 1440 after midnight.
    let nightStartMinutes: Int
    /// The plan could not follow that day at the night's start: a gap may
    /// hold a sleep nobody logged.
    let abandoned: Bool
    /// That day was the first one logged: its total covers only part of it.
    let firstDay: Bool
    /// That day's plan had no naps to read a day's sleep against.
    let nightOnly: Bool

    var daySleepMinutes: Int { naps.reduce(0) { $0 + ($1.end ?? nightStartMinutes) - $1.start } }

    /// From the morning wake to the night's start, the naps left out; nil when
    /// a gap may hold a sleep or the wake is not logged.
    var awakeMinutes: Int? {
        guard !abandoned, let wake = wakeMinutes else { return nil }
        return max(0, nightStartMinutes - wake - daySleepMinutes)
    }

    /// The totals are only what was logged: "Time awake" is absent.
    var countsLoggedOnly: Bool { awakeMinutes == nil }

    /// nil unless the newest night has begun and the morning has not: the
    /// night runs from its first sleep, or it has ended before its morning
    /// edge, which keeps a waking inside it.
    /// - Parameters:
    ///   - pieces: the records from `SleepDays.lookBack` before today's
    ///     midnight on, as `SleepToday` takes them.
    ///   - fit: the reading's fit, so the ended day is read by the plan in use.
    static func read(pieces: [SleepPiece], earliest: SleepPiece?, row: SleepUsualRow?, schedule: SleepSchedule,
                     fit: SleepFit?, rule: SleepJoinRule, expectedNaps: Int, now: Date, calendar: Calendar) -> SleepDaySummary? {
        let held = SleepToday.hold(pieces, at: now)
        let split = SleepDays.split(held, rule: rule, now: now, calendar: calendar)
        guard let newest = split.nights.max(by: { $0.start < $1.start }) else { return nil }
        // A nap typed inside the night splits it; the night still starts with
        // its first part.
        let night = split.nights.filter { $0.date == newest.date }.min { $0.start < $1.start } ?? newest
        let edge = SleepDays.clockTime(rule.morningEdgeMinutes, on: newest.date, calendar: calendar)
        // A piece the night took after its morning wake tops it up: the
        // morning has come.
        let sleptOn = newest.isRunning && newest.pieces.contains { $0.isRunning && $0.start < edge }
        guard now < edge || sleptOn else { return nil }
        guard let day = calendar.date(byAdding: .day, value: -1, to: newest.date) else { return nil }

        // As the plan stood at the night's start, within that day: a night
        // begun after midnight reads the day at its last minute.
        let lastMinute = calendar.date(byAdding: .day, value: 1, to: day)?.addingTimeInterval(-60) ?? night.start
        let at = min(night.start, lastMinute)
        let ended = SleepToday.read(pieces: pieces, earliest: earliest, rule: rule, expectedNaps: expectedNaps,
                                    now: at, calendar: calendar)
        let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: fit, facts: ended.facts, now: ended.nowMinutes)
        let nightStart = SleepToday.minutes(night.start, from: day, calendar: calendar)
        var naps = ended.facts.naps.filter { $0.start < nightStart }
        if night.start > lastMinute {
            // Read at the day's last minute, a nap across midnight still runs
            // there, and one begun after midnight is not in it yet.
            let late = split.naps.map {
                SleepDayFacts.Nap(start: SleepToday.minutes($0.start, from: day, calendar: calendar),
                                  end: min(nightStart, SleepToday.minutes($0.resolvedEnd(now: now), from: day,
                                                                          calendar: calendar)))
            }
            if let last = naps.last, last.end == nil, let piece = late.first(where: { $0.start == last.start }) {
                naps[naps.count - 1] = piece
            }
            naps += late.filter { $0.start >= 1440 && $0.start < nightStart }
        }
        return SleepDaySummary(day: day, wakeMinutes: ended.facts.wakeMinutes, naps: naps,
                               nightStartMinutes: nightStart, abandoned: plan.abandoned,
                               firstDay: ended.facts.history == .firstDay, nightOnly: plan.base.isNightOnly)
    }
}
