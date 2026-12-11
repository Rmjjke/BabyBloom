import Foundation

/// One tap of "Put down now" and the nap it was for: the next one after the
/// sleep that had ended last.
struct SleepPutDown: Codable, Equatable, Sendable {
    let at: Date
    /// When that sleep had ended, as logged; nil when none had.
    let lastSleepEnd: Date?
}

/// Today as the records have it, read for the plan and the Home card: the
/// facts the day's plan takes, the sleep that runs and what the night left.
///
/// Pure: the records and the clock come in, minutes from today's midnight
/// come out (a time on the day before is negative). The app and the widget
/// read the same records through it, so they cannot tell two stories.
struct SleepToday: Equatable, Sendable {
    /// The sleep the timer is on.
    enum Running: Equatable, Sendable {
        case nap(startMinutes: Int)
        /// `topUp`: a piece the night joined after a waking, begun at or
        /// after that night's morning edge.
        case night(startMinutes: Int, topUp: Bool)

        var startMinutes: Int {
            switch self {
            case .nap(let start), .night(let start, _): return start
            }
        }
    }

    /// Midnight of today.
    let day: Date
    /// The clock, in minutes from `day`.
    let nowMinutes: Int
    let facts: SleepDayFacts
    let running: Running?
    /// The start of the night a running night piece belongs to: its first
    /// piece's, so a piece resumed after a waking counts the whole night.
    let runningNightStartMinutes: Int?
    /// Today's morning edge: a waking before it stays inside the night.
    let edgeMinutes: Int

    /// The newest night is over and its morning edge is still ahead.
    let isNightWaking: Bool
    /// A night is filed on today.
    let hasNightToday: Bool
    /// Today's night is over and no sleep ended after it.
    let nightEndedLast: Bool
    /// The last thing logged is a sleep typed as a nap that began before
    /// today and ended today: the night logged as a nap.
    let nightLoggedAsNap: Bool
    /// A sleep typed as a nap that began before today reaches into it.
    let napCrossedIntoToday: Bool
    /// Some sleep began at or after today's morning edge.
    let startedSinceEdge: Bool
    /// The record of the sleep that ended last, as logged: the screens state
    /// its times as facts. The plan's last sleep can be the schedule's wake.
    let lastFinished: SleepPiece?
    /// How many logged sleeps ended today, by record: the plan joins naps
    /// that touch, and a running one can still be cancelled.
    let endedTodayCount: Int

    /// For `joinsNight(startMinutes:)`: the join rule, and the end of today's
    /// night while a new piece can still join it. nil once another sleep has
    /// begun after its last piece, which closes it.
    private let nightEndMinutes: Int?
    private let rule: SleepJoinRule

    /// - Parameters:
    ///   - pieces: the records from `SleepDays.lookBack` before today's
    ///     midnight on; later ones than `now` are left out here.
    ///   - earliest: the oldest record the baby has, for the first day; `nil`
    ///     takes the oldest of `pieces`.
    ///   - expectedNaps: the base plan's count, for yesterday's "full day".
    ///   - putDown: "Put down now", when the parent tapped it today. It
    ///     counts only while the sleep that ended last ends when it did then.
    static func read(pieces: [SleepPiece], earliest: SleepPiece? = nil, rule: SleepJoinRule, expectedNaps: Int,
                     putDown: SleepPutDown? = nil, now: Date, calendar: Calendar) -> SleepToday {
        let held = hold(pieces, at: now)
        let today = calendar.startOfDay(for: now)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        func minutes(_ date: Date) -> Int { Self.minutes(date, from: today, calendar: calendar) }

        let days = SleepDays.make(held, from: yesterday, through: today, rule: rule, expectedNaps: expectedNaps,
                                  now: now, calendar: calendar)
        let (before, current) = (days[0], days[1])
        let nights = SleepDays.split(held, rule: rule, now: now, calendar: calendar).nights
        let edge = rule.morningEdgeMinutes

        let finishedNights = current.nights.filter { !$0.isRunning }
        let nightRuns = current.nights.contains { $0.isRunning }
        // The night logged as a nap ends the night as well, once past the edge.
        let crossing = held.filter { $0.type == .nap && $0.start < today && ($0.end.map { $0 >= today } ?? true) }
        let napNightEnd = crossing.compactMap(\.end).map(minutes).filter { $0 >= edge }.max()
        let wake = nightRuns ? nil : finishedNights.map { minutes($0.end) }.max() ?? napNightEnd

        // The day's naps from the wake on; a piece split out before it
        // belongs to the night's story, not the day's.
        let from = wake ?? edge
        var naps: [SleepDayFacts.Nap] = []
        for piece in current.naps.sorted(by: { $0.start < $1.start }) where minutes(piece.start) >= from {
            let start = minutes(piece.start), end = piece.end.map(minutes)
            if let last = naps.last, let lastEnd = last.end, start <= lastEnd {
                naps[naps.count - 1] = .init(start: last.start, end: end.map { max($0, lastEnd) })
            } else {
                naps.append(.init(start: start, end: end))
            }
        }

        let first = earliest.flatMap { $0.start <= now ? $0 : nil } ?? held.min { $0.start < $1.start }
        let history: SleepDayFacts.History
        if let first {
            let firstDay = first.type == .night ? SleepDays.nightDate(start: first.start, calendar: calendar)
                : calendar.startOfDay(for: first.start)
            history = firstDay >= today ? .firstDay : .days
        } else {
            history = .noRecord
        }

        let lastFinished = held.filter { !$0.isRunning }.max { $0.resolvedEnd(now: now) < $1.resolvedEnd(now: now) }
        // A sleep that now ended last makes another nap the next one. A
        // corrected end looks the same here, so it drops the tap as well. By
        // the minute, as the plan counts.
        let tap = putDown.flatMap { $0.lastSleepEnd.map(minutes) == lastFinished?.end.map(minutes) ? $0.at : nil }

        let facts = SleepDayFacts(
            wakeMinutes: wake, naps: naps, putDownMinutes: tap.map(minutes),
            yesterday: .init(daySleepMinutes: Int(before.napAsleep(now: now) / 60), isFull: before.carryOverReads),
            nightMinutes: current.night.flatMap { $0.isRunning ? nil : Int($0.asleep / 60) },
            history: history)

        var running: Running?
        var runningNightStart: Int?
        if let piece = held.first(where: \.isRunning) {
            if let night = nights.first(where: { $0.pieces.contains { $0.id == piece.id } }) {
                let nightEdge = SleepDays.clockTime(edge, on: night.date, calendar: calendar)
                let topUp = night.pieces.first?.id != piece.id && piece.start >= nightEdge
                running = .night(startMinutes: minutes(piece.start), topUp: topUp)
                runningNightStart = minutes(night.start)
            } else {
                running = .nap(startMinutes: minutes(piece.start))
            }
        }

        let newest = nights.max { $0.start < $1.start }
        let todayNight = current.nights.max { $0.start < $1.start }
        let openNight = todayNight.flatMap { night in
            held.last.map { last in night.pieces.contains { $0.id == last.id } } == true ? night : nil
        }
        let isNightWaking = newest.map { !$0.isRunning && now < SleepDays.clockTime(edge, on: $0.date, calendar: calendar) }
            ?? false
        let nightEndedLast = todayNight.map { night in
            !night.isRunning && lastFinished.map { last in night.pieces.contains { $0.id == last.id } } == true
        } ?? false
        let loggedAsNap = lastFinished.map { last in
            crossing.contains { $0.id == last.id } && !held.contains { $0.start > last.start }
        } ?? false
        let edgeDate = SleepDays.clockTime(edge, on: today, calendar: calendar)

        return SleepToday(day: today, nowMinutes: minutes(now), facts: facts, running: running,
                          runningNightStartMinutes: runningNightStart, edgeMinutes: edge,
                          isNightWaking: isNightWaking, hasNightToday: !current.nights.isEmpty,
                          nightEndedLast: nightEndedLast, nightLoggedAsNap: loggedAsNap,
                          napCrossedIntoToday: !crossing.isEmpty,
                          startedSinceEdge: held.contains { $0.start >= edgeDate }, lastFinished: lastFinished,
                          endedTodayCount: held.filter { $0.end.map { $0 >= today } ?? false }.count,
                          nightEndMinutes: openNight.map { minutes($0.end) }, rule: rule)
    }

    /// Whether a sleep begun at `startMinutes` belongs to the night: before
    /// the morning edge, or where the join rule would add it to today's
    /// night. That is soon enough after the night's last piece, by the latest
    /// join time, and with no other sleep in between.
    func joinsNight(startMinutes start: Int) -> Bool {
        if start < edgeMinutes { return true }
        guard let end = nightEndMinutes else { return false }
        return Double(start - end) * 60 < rule.joinGap && start <= rule.latestJoinMinutes
    }

    /// The records as they stood at `now`: one begun later is not there yet,
    /// one that ends later still runs. The app runs one timer, so of two
    /// running at once the earlier was stopped when the later began. A
    /// finished one with no length is left out.
    static func hold(_ pieces: [SleepPiece], at now: Date) -> [SleepPiece] {
        var held = pieces.filter { $0.start <= now }.sorted { $0.start < $1.start }
        for i in held.indices where held[i].end.map({ $0 > now }) ?? false { held[i].end = nil }
        let running = held.indices.filter { held[$0].isRunning }
        for i in running.dropLast() { held[i].end = now }
        // Only after the step above: read at its own start, a timer stopped
        // within that minute still runs, so the stop is asked about as usual.
        held.removeAll(where: hasNoLength)
        return held
    }

    /// A finished record that starts and ends in the same clock minute: Add
    /// Sleep saves one when its two times are left as they open. The plan
    /// counts whole minutes, so it would read a sleep that took none.
    static func hasNoLength(_ piece: SleepPiece) -> Bool {
        guard let end = piece.end else { return false }
        // Every time zone in use is a whole number of minutes off UTC, so a
        // minute counted from the reference date is a clock minute anywhere.
        func minute(_ date: Date) -> Double { (date.timeIntervalSinceReferenceDate / 60).rounded(.down) }
        return minute(piece.start) == minute(end)
    }

    /// Minutes from `day`'s midnight by the clock, so 07:00 is 420 on the
    /// day the clocks change too.
    static func minutes(_ date: Date, from day: Date, calendar: Calendar) -> Int {
        let days = calendar.dateComponents([.day], from: day, to: calendar.startOfDay(for: date)).day ?? 0
        let clock = calendar.dateComponents([.hour, .minute], from: date)
        return days * 1440 + (clock.hour ?? 0) * 60 + (clock.minute ?? 0)
    }
}
