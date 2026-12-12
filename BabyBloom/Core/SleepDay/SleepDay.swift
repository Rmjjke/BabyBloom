import Foundation

/// One sleep record as the day reads it. The record itself is never changed:
/// a night is joined from these pieces every time sleep is read, so nothing
/// is stored or migrated for it.
struct SleepPiece: Equatable, Sendable, Identifiable {
    var id: UUID
    var start: Date
    /// `nil` while the sleep is running.
    var end: Date?
    var type: SleepEntry.SleepType

    init(id: UUID = UUID(), start: Date, end: Date?, type: SleepEntry.SleepType) {
        self.id = id
        self.start = start
        self.end = end
        self.type = type
    }

    init(_ entry: SleepEntry) {
        self.init(id: entry.id, start: entry.startTime, end: entry.endTime, type: entry.type)
    }

    var isRunning: Bool { end == nil }

    /// A running piece counts up to `now`; an end stored before the start
    /// (older Add Sleep forms could save one) reads as no sleep.
    func resolvedEnd(now: Date) -> Date { max(start, end ?? max(start, now)) }

    func asleep(now: Date) -> TimeInterval { resolvedEnd(now: now).timeIntervalSince(start) }
}

/// The thresholds that decide whether a morning piece still belongs to the
/// night. Parameters, not constants: the age's shortest wake window and the
/// schedule's wake time come from their providers.
struct SleepJoinRule: Equatable, Sendable {
    /// The shortest usual wake window for the baby's age.
    var minWakeWindow: TimeInterval
    /// The schedule's wake time, minutes from local midnight.
    var scheduleWakeMinutes: Int

    /// Half the shortest window, never under 25 nor over 90 minutes.
    var joinGap: TimeInterval { min(max(minWakeWindow / 2, 25 * 60), 90 * 60) }
    /// Before this a waking of any length stays inside the night.
    var morningEdgeMinutes: Int { min(6 * 60, scheduleWakeMinutes) }
    /// After the edge a piece may still join if it starts by this time.
    var latestJoinMinutes: Int { min(max(7 * 60, scheduleWakeMinutes), 9 * 60 + 30) }
    /// When set, each night is joined by the rule of its own date's corrected
    /// age, so a past night reads as it did on its day, not by today's age.
    var byDate: SleepBabyTerms?

    init(minWakeWindow: TimeInterval, scheduleWakeMinutes: Int, byDate: SleepBabyTerms? = nil) {
        self.minWakeWindow = minWakeWindow
        self.scheduleWakeMinutes = scheduleWakeMinutes
        self.byDate = byDate
    }

    /// The rule for the night filed on `date` (its midnight).
    func on(_ date: Date) -> SleepJoinRule { byDate?.rule(on: date) ?? self }
}

/// One night: the night-typed pieces joined from its first start to its
/// morning, filed on the date of that morning.
struct SleepNight: Equatable, Sendable {
    var pieces: [SleepPiece]
    /// Midnight of the date the night belongs to.
    var date: Date
    var start: Date
    /// Up to `now` while the last piece runs.
    var end: Date
    var isRunning: Bool
    /// Time asleep: overlapping pieces count once, the wakings not at all.
    var asleep: TimeInterval
    /// Gaps between the pieces; two pieces that touch or overlap are one sleep.
    var wakings: Int

    var awake: TimeInterval { max(0, end.timeIntervalSince(start) - asleep) }
}

/// A calendar date of sleep: the nights whose morning it is and the naps that
/// start on it.
struct SleepDay: Equatable, Sendable {
    /// Midnight of the date.
    var date: Date
    var nights: [SleepNight]
    /// Nap-typed pieces, and night-typed morning pieces that did not join.
    var naps: [SleepPiece]
    /// "A day the carry-over reads": a finished night filed on the date, a
    /// night filed on the next one and at least half the expected naps; only
    /// such a day may carry a shortfall over to the next one. Not the full day
    /// everything else reads (`SleepFullDay`): its rule on time awake would
    /// drop the day with the last nap skipped, the day the carry-over is for.
    var carryOverReads: Bool

    /// The night the day's plan reads. A nap typed before the morning edge
    /// splits the night in two; the longer part is the night.
    var night: SleepNight? {
        nights.max { $0.asleep < $1.asleep || ($0.asleep == $1.asleep && $0.start < $1.start) }
    }

    func napAsleep(now: Date) -> TimeInterval { naps.reduce(0) { $0 + $1.asleep(now: now) } }
}

enum SleepDays {
    /// How far before a period's first midnight its sleep has to be read: the
    /// night that started the evening before belongs to the first day.
    static let lookBack: TimeInterval = 36 * 3600

    /// A night that starts before noon belongs to its own date (a night begun
    /// after midnight); from noon on, to the next date.
    private static let nightDateCutHour = 12

    /// A night-typed piece that starts from noon on and ends before this hour
    /// on the same date is an afternoon sleep typed by mistake: it reads as a
    /// nap, or it would open a night that swallows the evening's bedtime.
    static let afternoonNapEndHour = 17
    /// Where that afternoon starts: the hour a night's date moves to the next day.
    static var afternoonNapStartHour: Int { nightDateCutHour }

    /// The nights and the naps of `pieces`, in start order.
    static func split(_ pieces: [SleepPiece], rule: SleepJoinRule, now: Date = AppClock.now,
                      calendar: Calendar) -> (nights: [SleepNight], naps: [SleepPiece]) {
        let sorted = pieces.sorted { ($0.start, $0.resolvedEnd(now: now)) < ($1.start, $1.resolvedEnd(now: now)) }
        var nights: [SleepNight] = []
        var naps: [SleepPiece] = []
        var open: OpenNight?

        func close() {
            if let night = open { nights.append(night.night(now: now)) }
            open = nil
        }

        for piece in sorted {
            // A nap-typed piece never joins, whoever set the type, and it
            // ends the night it falls in. So does an afternoon piece typed night.
            if piece.type == .nap || readsAsAfternoonNap(piece, calendar: calendar) {
                close()
                naps.append(piece)
                continue
            }
            if let night = open, night.takes(piece) {
                open?.add(piece, now: now)
                continue
            }
            close()
            let opened = OpenNight(first: piece, rule: rule, now: now, calendar: calendar)
            // A night-typed piece that starts in the morning, after the edge,
            // and joins nothing is a late top-up: it reads as a nap.
            if piece.start >= opened.edge, calendar.component(.hour, from: piece.start) < nightDateCutHour {
                naps.append(piece)
            } else {
                open = opened
            }
        }
        close()
        return (nights, naps)
    }

    /// One `SleepDay` per calendar date from `first` through `last` (both
    /// read as their dates). `pieces` should reach `lookBack` before `first`
    /// and on to `now`, so that the first day has its night and the last its
    /// evening.
    static func make(_ pieces: [SleepPiece], from first: Date, through last: Date,
                     rule: SleepJoinRule, expectedNaps: Int, now: Date = AppClock.now,
                     calendar: Calendar) -> [SleepDay] {
        make(pieces, from: first, through: last, rule: rule, expectedNaps: { _ in expectedNaps }, now: now,
             calendar: calendar)
    }

    /// The same with the expected naps of each date (its midnight).
    static func make(_ pieces: [SleepPiece], from first: Date, through last: Date,
                     rule: SleepJoinRule, expectedNaps: (Date) -> Int, now: Date = AppClock.now,
                     calendar: Calendar) -> [SleepDay] {
        let (nights, naps) = split(pieces, rule: rule, now: now, calendar: calendar)
        let nightsByDate = Dictionary(grouping: nights, by: \.date)
        let napsByDate = Dictionary(grouping: naps) { calendar.startOfDay(for: $0.start) }

        var days: [SleepDay] = []
        var date = calendar.startOfDay(for: first)
        let lastDate = calendar.startOfDay(for: last)
        while date <= lastDate {
            // Back to midnight: where the clocks change at midnight that date
            // begins at 01:00, and a plain step would keep 01:00 after it.
            guard let next = calendar.date(byAdding: .day, value: 1, to: date).map(calendar.startOfDay) else { break }
            let dayNights = nightsByDate[date] ?? []
            let dayNaps = napsByDate[date] ?? []
            let morningWake = dayNights.contains { !$0.isRunning }
            let nightStart = !(nightsByDate[next] ?? []).isEmpty
            let loggedNaps = dayNaps.filter { $0.asleep(now: now) > 0 }.count
            let reads = morningWake && nightStart && loggedNaps * 2 >= expectedNaps(date)
            days.append(SleepDay(date: date, nights: dayNights, naps: dayNaps, carryOverReads: reads))
            date = next
        }
        return days
    }

    /// Whether a finished night-typed piece reads as a nap: begun from noon on
    /// and ended before `afternoonNapEndHour` on its start's date. The record
    /// keeps its type. A running piece is left out: until it ends nobody
    /// knows whether it is the night.
    static func readsAsAfternoonNap(_ piece: SleepPiece, calendar: Calendar) -> Bool {
        guard piece.type == .night, let end = piece.end,
              calendar.component(.hour, from: piece.start) >= nightDateCutHour else { return false }
        let limit = clockTime(afternoonNapEndHour * 60, on: calendar.startOfDay(for: piece.start), calendar: calendar)
        return end < limit
    }

    /// The widget's «last sleep»: the newest piece's whole night asleep when
    /// it belongs to a night (the wakings left out), else its own length.
    /// `pieces` should reach `lookBack` before the newest one.
    static func lastSleep(_ pieces: [SleepPiece], rule: SleepJoinRule, now: Date = AppClock.now,
                          calendar: Calendar) -> TimeInterval? {
        guard let newest = pieces.max(by: { $0.start < $1.start }) else { return nil }
        let nights = split(pieces, rule: rule, now: now, calendar: calendar).nights
        if let night = nights.first(where: { $0.pieces.contains { $0.id == newest.id } }) {
            return night.asleep
        }
        return newest.asleep(now: now)
    }

    /// Midnight of the date a night starting at `start` belongs to.
    static func nightDate(start: Date, calendar: Calendar) -> Date {
        let day = calendar.startOfDay(for: start)
        guard calendar.component(.hour, from: start) >= nightDateCutHour else { return day }
        return calendar.date(byAdding: .day, value: 1, to: day).map(calendar.startOfDay) ?? day
    }

    /// A clock time on a date. Set by hour and minute rather than added to
    /// midnight, so 06:00 is 06:00 on the day the clocks change.
    static func clockTime(_ minutes: Int, on date: Date, calendar: Calendar) -> Date {
        calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: date) ?? date
    }

    /// The night being joined while the pieces are walked.
    private struct OpenNight {
        var pieces: [SleepPiece]
        var date: Date
        /// The rule of the night's own date.
        var rule: SleepJoinRule
        var edge: Date
        var latestJoin: Date
        var lastEnd: Date

        init(first: SleepPiece, rule: SleepJoinRule, now: Date, calendar: Calendar) {
            pieces = [first]
            date = SleepDays.nightDate(start: first.start, calendar: calendar)
            let rule = rule.on(date)
            self.rule = rule
            edge = SleepDays.clockTime(rule.morningEdgeMinutes, on: date, calendar: calendar)
            latestJoin = SleepDays.clockTime(rule.latestJoinMinutes, on: date, calendar: calendar)
            lastEnd = first.resolvedEnd(now: now)
        }

        func takes(_ piece: SleepPiece) -> Bool {
            if piece.start < edge { return true }
            return piece.start.timeIntervalSince(lastEnd) < rule.joinGap && piece.start <= latestJoin
        }

        mutating func add(_ piece: SleepPiece, now: Date) {
            pieces.append(piece)
            lastEnd = max(lastEnd, piece.resolvedEnd(now: now))
        }

        func night(now: Date) -> SleepNight {
            var asleep: TimeInterval = 0
            var wakings = 0
            var reach: Date?
            for piece in pieces {
                let end = piece.resolvedEnd(now: now)
                // A record with no length (a double tap, an end before the
                // start) is no sleep, so it cannot make a waking either.
                guard end > piece.start else { continue }
                if let covered = reach {
                    if piece.start > covered { wakings += 1 }
                    asleep += max(0, end.timeIntervalSince(max(piece.start, covered)))
                    reach = max(covered, end)
                } else {
                    asleep = end.timeIntervalSince(piece.start)
                    reach = end
                }
            }
            return SleepNight(pieces: pieces, date: date, start: pieces[0].start, end: lastEnd,
                              isRunning: pieces.contains { $0.isRunning }, asleep: asleep, wakings: wakings)
        }
    }
}
