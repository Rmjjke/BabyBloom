import Foundation

/// A baby's stored fields that the sleep terms of a date come from. A past
/// date is read by the corrected age it had then, with the schedule's set
/// times as they are now: a schedule is not versioned, and nothing derived is
/// stored.
struct SleepBabyTerms: Hashable, Sendable {
    var birthDate: Date
    var gestationalWeeks: Int?
    var wakeMinutes: Int?
    var bedtimeMinutes: Int?
    var napCountManual: Int?

    /// The corrected age in months at the date's midnight: the age the day
    /// begins with, so a baby born at midnight is the new age all day of its
    /// month birthday.
    func month(on date: Date) -> Int {
        SleepUsualTable.correctedAgeMonths(birthDate: birthDate, gestationalWeeks: gestationalWeeks, now: date)
    }

    /// The night join of the night filed on the date. Every night of a
    /// period asks it, so it builds the rule alone, not the plan.
    func rule(on date: Date) -> SleepJoinRule {
        let month = month(on: date)
        return SleepJoinRule(schedule: schedule(month), correctedAgeMonths: month)
    }

    func terms(on date: Date) -> SleepDateTerms {
        let month = month(on: date)
        let schedule = schedule(month)
        // Past the table the plan is night only; the last row's cap still
        // bounds the day's time awake.
        let capRow = SleepUsualTable.row(month: min(month, SleepUsualTable.lastMonth))!
        return SleepDateTerms(
            month: month,
            rule: SleepJoinRule(schedule: schedule, correctedAgeMonths: month),
            planNaps: SleepBasePlan.make(row: SleepUsualTable.row(month: month), schedule: schedule).napCount,
            windowCap: capRow.windowCap,
            bedtimeMinutes: schedule.bedtimeMinutes)
    }

    private func schedule(_ month: Int) -> SleepSchedule {
        SleepSchedule.resolve(wakeMinutes: wakeMinutes, bedtimeMinutes: bedtimeMinutes,
                              napCountManual: napCountManual, hintsOn: nil, correctedAgeMonths: month)
    }
}

/// What one date is read by, all from its own corrected age.
struct SleepDateTerms: Equatable, Sendable {
    var month: Int
    /// The night join of the night filed on the date.
    var rule: SleepJoinRule
    /// The plan's naps: the parent's count when set, else the table's.
    var planNaps: Int
    /// The age's wake-window cap, in minutes.
    var windowCap: Int
    /// The schedule's bedtime at the date's age, minutes from midnight.
    var bedtimeMinutes: Int
}

/// A date of the history with its full-day verdict and the terms it was read by.
struct SleepHistoryDay: Equatable, Sendable {
    var day: SleepDay
    var terms: SleepDateTerms
    var isFull: Bool
    /// The day's windows and naps; nil without a morning wake or a night start.
    var shape: SleepDayShape? = nil
    /// The evening's night start (the earliest night filed on the next date);
    /// nil with the shape.
    var nightStart: Date? = nil
}

/// A day as it went, in whole minutes: the windows from the morning wake to
/// the night start, one more than the naps.
struct SleepDayShape: Equatable, Sendable {
    var windows: [Int]
    var naps: [Int]

    var napCount: Int { naps.count }
    var daySleep: Int { naps.reduce(0, +) }
}

/// The one definition of a full day, read by the fitted plan, the feed's
/// marks, the trends, the score and the analytics' count. Day D is full when:
/// - it has D's morning wake (a finished night filed on D) and D's evening
///   night start (a night filed on D + 1), so yesterday is full only from
///   yesterday's bedtime on;
/// - no time awake from that wake to that night start, the last stretch
///   included, is longer than the age's window cap plus `overCapMinutes`;
/// - it has at least the plan's naps for the date minus `napsUnderPlan`.
/// Today is never full. Each date is read by its own corrected age.
///
/// The carry-over keeps its own, older test (`SleepDay.carryOverReads`).
enum SleepFullDay {
    static let overCapMinutes = 90
    static let napsUnderPlan = 1

    /// - Parameter nextNights: the nights filed on the next date.
    static func isFull(_ day: SleepDay, nextNights: [SleepNight], terms: SleepDateTerms, now: Date,
                       calendar: Calendar) -> Bool {
        guard let (wake, nightStart) = bounds(day, nextNights: nextNights, now: now, calendar: calendar)
        else { return false }
        return isFull(wake: wake, nightStart: nightStart,
                      naps: joinedNaps(day, wake: wake, nightStart: nightStart, now: now), terms: terms)
    }

    /// The day's morning wake and evening night start; nil for today or when
    /// either is missing.
    static func bounds(_ day: SleepDay, nextNights: [SleepNight], now: Date,
                       calendar: Calendar) -> (wake: Date, nightStart: Date)? {
        guard day.date < calendar.startOfDay(for: now),
              let wake = day.nights.filter({ !$0.isRunning }).map(\.end).max(),
              let nightStart = nextNights.map(\.start).min(), nightStart > wake else { return nil }
        return (wake, nightStart)
    }

    /// The day's naps between the wake and the night start, those that touch
    /// or overlap as one: the plan reads two records with no time awake
    /// between as one nap.
    static func joinedNaps(_ day: SleepDay, wake: Date, nightStart: Date, now: Date) -> [(start: Date, end: Date)] {
        var naps: [(start: Date, end: Date)] = []
        for piece in day.naps.sorted(by: { $0.start < $1.start })
        where piece.start >= wake && piece.start < nightStart {
            let end = min(piece.resolvedEnd(now: now), nightStart)
            guard end > piece.start else { continue }
            if let last = naps.last, piece.start <= last.end {
                naps[naps.count - 1].end = max(last.end, end)
            } else {
                naps.append((piece.start, end))
            }
        }
        return naps
    }

    /// The day in whole minutes: the windows from the wake to the night
    /// start, one more than the naps.
    static func shape(wake: Date, nightStart: Date, naps: [(start: Date, end: Date)]) -> SleepDayShape {
        func minutes(_ from: Date, _ to: Date) -> Int { Int((to.timeIntervalSince(from) / 60).rounded()) }
        var windows: [Int] = [], awakeSince = wake
        for nap in naps {
            windows.append(minutes(awakeSince, nap.start))
            awakeSince = nap.end
        }
        windows.append(minutes(awakeSince, nightStart))
        return SleepDayShape(windows: windows, naps: naps.map { minutes($0.start, $0.end) })
    }

    private static func isFull(wake: Date, nightStart: Date, naps: [(start: Date, end: Date)],
                               terms: SleepDateTerms) -> Bool {
        let limit = TimeInterval((terms.windowCap + overCapMinutes) * 60)
        var awakeSince = wake
        for nap in naps {
            if nap.start.timeIntervalSince(awakeSince) > limit { return false }
            awakeSince = nap.end
        }
        return nightStart.timeIntervalSince(awakeSince) <= limit && naps.count >= terms.planNaps - napsUnderPlan
    }

    /// The dates `first` through `last`, each read by its own date's terms.
    /// `pieces` should reach `SleepDays.lookBack` before `first` and on to
    /// `now`; they are held at `now`, so a later record is not there yet.
    static func days(_ pieces: [SleepPiece], from first: Date, through last: Date, baby: SleepBabyTerms,
                     now: Date = AppClock.now, calendar: Calendar) -> [SleepHistoryDay] {
        let firstDate = calendar.startOfDay(for: first)
        let lastDate = calendar.startOfDay(for: last)
        guard firstDate <= lastDate, let after = calendar.date(byAdding: .day, value: 1, to: lastDate) else { return [] }
        var termsByDate: [Date: SleepDateTerms] = [:]
        func terms(_ date: Date) -> SleepDateTerms {
            if let known = termsByDate[date] { return known }
            let read = baby.terms(on: date)
            termsByDate[date] = read
            return read
        }
        var rule = terms(lastDate).rule
        rule.byDate = baby
        // One date past the last: its nights hold the last date's night start.
        let made = SleepDays.make(SleepToday.hold(pieces, at: now), from: firstDate, through: after, rule: rule,
                                  expectedNaps: { terms($0).planNaps }, now: now, calendar: calendar)
        return zip(made, made.dropFirst()).map { day, next in
            let dateTerms = terms(day.date)
            guard let (wake, nightStart) = bounds(day, nextNights: next.nights, now: now, calendar: calendar) else {
                return SleepHistoryDay(day: day, terms: dateTerms, isFull: false)
            }
            let naps = joinedNaps(day, wake: wake, nightStart: nightStart, now: now)
            return SleepHistoryDay(day: day, terms: dateTerms,
                                   isFull: isFull(wake: wake, nightStart: nightStart, naps: naps, terms: dateTerms),
                                   shape: shape(wake: wake, nightStart: nightStart, naps: naps),
                                   nightStart: nightStart)
        }
    }
}

/// The plan's history window: the last `windowDays` sleep days before today,
/// full days only. Every reader takes its days from here.
enum SleepHistory {
    static let windowDays = 7

    /// The full days of the window, oldest first: at most `windowDays`.
    /// `pieces` should reach from `fetchStart(now:calendar:)` on.
    static func window(_ pieces: [SleepPiece], baby: SleepBabyTerms, now: Date = AppClock.now,
                       calendar: Calendar) -> [SleepHistoryDay] {
        let today = calendar.startOfDay(for: now)
        guard let first = calendar.date(byAdding: .day, value: -windowDays, to: today),
              let yesterday = calendar.date(byAdding: .day, value: -1, to: today) else { return [] }
        return SleepFullDay.days(pieces, from: first, through: yesterday, baby: baby, now: now, calendar: calendar)
            .filter(\.isFull)
    }

    /// The earliest sleep start the window reads: the night that began the
    /// evening before its first date belongs to that date.
    static func fetchStart(now: Date = AppClock.now, calendar: Calendar) -> Date {
        let today = calendar.startOfDay(for: now)
        let first = calendar.date(byAdding: .day, value: -windowDays, to: today) ?? today
        return first.addingTimeInterval(-SleepDays.lookBack)
    }
}
