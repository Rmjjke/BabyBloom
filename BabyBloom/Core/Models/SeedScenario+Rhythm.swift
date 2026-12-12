import Foundation

#if targetEnvironment(simulator)
/// The rhythm fixtures: a week or more of sleep history for the fitted plan,
/// the full-day edges, the nap transition, the week's shifts, the bedtime
/// advice, the score's reference days and a 120-day picture. Built on the
/// day-plan machinery (`seedDayPlan`), so `-BBNow` picks the moment and
/// `-BBKeepSeed true` steps a stored seed on.
///
/// Each date is shaped against the table's own plan for that date's age
/// (`SleepBasePlan.make`), computed at seed time: "naps 20 min longer" or "a
/// gap of the cap + 90" keeps its meaning when the table changes.
extension SeedScenario {
    /// Every rhythm scenario; the dispatch in `seed(into:)` reads it.
    static let rhythmScenarios: Set<SeedScenario> = [
        .rhythmDays0, .rhythmDays1, .rhythmDays2, .rhythmDays3, .rhythmDays5, .rhythmDays7, .rhythmDays7Same,
        .fullDayEdges, .napTransition, .napTransitionWrongAge, .napTransitionCap,
        .bedtimeShift, .bedtimeFewObs, .wakeSpread, .wakeShift, .bedtimeAdvice, .bedtimeAdviceBreaks,
        .calmAndHint1, .history120, .history120Preterm, .scoreRef2, .scoreRef3, .emptyBaby,
        .dayRhythmMix,
    ]

    /// One date of a rhythm fixture, in minutes from its midnight: its naps
    /// and the night that starts that evening. A night start past 1440 is
    /// after midnight; the night's end is in the next date's minutes. A nil
    /// night is a night not logged, so the next date has no morning wake.
    struct RhythmDay {
        var naps: [(start: Int, end: Int)]
        var night: (start: Int, end: Int)?
        /// Wakings of `nightWaking` minutes, spread evenly through the night:
        /// short enough that the pieces join into one night at every age.
        var nightWakings = 0

        static let nightWaking = 20

        /// The night as its records, from the date's midnight.
        func nightPieces(on day: Int) -> [DayPiece] {
            guard let night else { return [] }
            let end = 1440 + night.end
            let asleep = (end - night.start - nightWakings * Self.nightWaking) / (nightWakings + 1)
            return (0 ... nightWakings).map { index in
                let start = night.start + index * (asleep + Self.nightWaking)
                return DayPiece.night(day, start, index == nightWakings ? end : start + asleep)
            }
        }
    }

    /// A fixture's baby and the table's plan for any of its dates.
    struct RhythmBase {
        let terms: SleepBabyTerms
        let today: Date
        let calendar: Calendar

        func date(_ day: Int) -> Date { calendar.date(byAdding: .day, value: day, to: today)! }

        func month(_ day: Int) -> Int { terms.month(on: date(day)) }

        /// The row a date is read by; past the table, its last row.
        func row(_ day: Int) -> SleepUsualRow {
            SleepUsualTable.row(month: min(month(day), SleepUsualTable.lastMonth))!
        }

        /// The table's plan for the date; `napCount` replaces the schedule's count.
        func plan(_ day: Int, napCount: Int? = nil) -> SleepBasePlan {
            let month = month(day)
            var schedule = SleepSchedule.resolve(wakeMinutes: terms.wakeMinutes, bedtimeMinutes: terms.bedtimeMinutes,
                                                 napCountManual: terms.napCountManual, hintsOn: nil,
                                                 correctedAgeMonths: month)
            if let napCount { schedule.napCount = napCount }
            return SleepBasePlan.make(row: SleepUsualTable.row(month: month), schedule: schedule)
        }

        /// The date as the table plans it, its night to the next date's planned wake.
        func table(_ day: Int, napCount: Int? = nil) -> RhythmDay {
            let plan = plan(day, napCount: napCount)
            return RhythmDay(naps: plan.naps.map { ($0.start, $0.end) },
                             night: (plan.bedtimeMinutes, self.plan(day + 1).wakeMinutes))
        }
    }

    /// The baby and schedule of each rhythm fixture, before its records.
    private var rhythmProfile: DayFixture {
        switch self {
        case .rhythmDays1, .rhythmDays2, .rhythmDays3, .rhythmDays5, .rhythmDays7:
            // Added the day before the first full day: that day has the
            // evening's night start but no morning, so it is not full.
            return DayFixture(ageMonths: 6, pieces: [], addedDaysAgo: Self.fittedDays[self]! + 1)
        case .napTransition:
            // 8 months on a 13 h 30 min day (06:30 to 20:00): the plan keeps
            // 3 naps while 2, the lower count, is the age's usual one.
            return DayFixture(ageMonths: 8, pieces: [], wakeMinutes: 390, bedtimeMinutes: 1200)
        case .napTransitionCap: return DayFixture(ageMonths: 7, extraDays: 15, pieces: [])
        case .bedtimeAdvice:
            // 07:30 to 19:00: a night of 12 h 30 min, over the usual range at 6 months.
            return DayFixture(ageMonths: 6, pieces: [], wakeMinutes: 450, bedtimeMinutes: 1140)
        case .bedtimeAdviceBreaks:
            // The same night with one nap set by the parent: one nap cannot
            // hold the longer day of the later bedtime, so the trial misfits.
            return DayFixture(ageMonths: 6, pieces: [], wakeMinutes: 450, bedtimeMinutes: 1140, napCountManual: 1)
        case .history120: return DayFixture(ageMonths: 8, pieces: [], addedDaysAgo: 130)
        case .history120Preterm: return DayFixture(ageMonths: 8, pieces: [], addedDaysAgo: 130, gestationalWeeks: 32)
        case .dayRhythmMix:
            // Six months and 27 days: every date of the fixture reads the same
            // age, so only the shaped nights move a figure.
            return DayFixture(ageMonths: 6, extraDays: 27, pieces: [], addedDaysAgo: -DayRhythmMix.first + 1)
        case .emptyBaby:
            return DayFixture(ageMonths: 0, pieces: [], addedDaysAgo: 0, storesSchedule: false,
                              ageDays: SeedLevers.ageDays)
        default: return DayFixture(ageMonths: 6, pieces: [])
        }
    }

    /// The fixture with its records, for the calendar day `today`.
    func rhythmFixture(today: Date, calendar: Calendar) -> DayFixture {
        var fixture = rhythmProfile
        guard self != .emptyBaby else { return fixture }
        let birth = fixture.birthDate(today: today, calendar: calendar)!
        let terms = SleepBabyTerms(birthDate: birth, gestationalWeeks: fixture.gestationalWeeks,
                                   wakeMinutes: fixture.storedTimes?.wake, bedtimeMinutes: fixture.storedTimes?.bedtime,
                                   napCountManual: fixture.napCountManual)
        let base = RhythmBase(terms: terms, today: today, calendar: calendar)
        fixture.pieces = rhythmDays(base).sorted { $0.key < $1.key }.flatMap { day, shape in
            shape.naps.map { DayPiece(day, $0.start, $0.end) } + shape.nightPieces(on: day)
        }
        return fixture
    }

    /// The full days of each fitted fixture: the last N dates.
    static let fittedDays: [SeedScenario: Int] = [
        .rhythmDays1: 1, .rhythmDays2: 2, .rhythmDays3: 3, .rhythmDays5: 5, .rhythmDays7: 7,
    ]

    /// The dates `first` through yesterday made by `make`, the evening before
    /// `first` with its night only, and today with the table's naps.
    private static func history(_ base: RhythmBase, from first: Int,
                                _ make: (Int) -> RhythmDay) -> [Int: RhythmDay] {
        var days: [Int: RhythmDay] = [:]
        for day in first ... -1 { days[day] = make(day) }
        days[first - 1] = RhythmDay(naps: [], night: make(first - 1).night)
        days[0] = RhythmDay(naps: base.table(0).naps, night: nil)
        return days
    }

    private func rhythmDays(_ base: RhythmBase) -> [Int: RhythmDay] {
        let table = { base.table($0) }
        switch self {
        case .rhythmDays0:
            // Without the middle nap: the time awake around it passes the cap + 90.
            return Self.history(base, from: -7) { day in
                var shape = base.table(day)
                shape.naps.remove(at: 1)
                return shape
            }
        case .rhythmDays1, .rhythmDays2, .rhythmDays3, .rhythmDays5, .rhythmDays7:
            return Self.history(base, from: -Self.fittedDays[self]!) { Self.fitted(base, $0) }
        case .rhythmDays7Same, .bedtimeAdvice, .bedtimeAdviceBreaks:
            return Self.history(base, from: -7, table)
        case .fullDayEdges:
            return Self.fullDayEdges(base)
        case .napTransition, .napTransitionWrongAge:
            // Two days on the plan, then five a nap short, each laid out as
            // the table lays out the lower count.
            return Self.history(base, from: -7) { day in
                day >= -5 ? base.table(day, napCount: base.plan(day).napCount - 1) : base.table(day)
            }
        case .napTransitionCap:
            return Self.history(base, from: -7) { Self.twoNapsOverCap(base, $0) }
        case .bedtimeShift, .calmAndHint1, .bedtimeFewObs:
            let shift = SeedLevers.shiftMinutes(default: 30)
            var days = Self.history(base, from: -7) { day in
                var shape = base.table(day)
                shape.night?.start += shift
                return shape
            }
            if self == .bedtimeFewObs {
                // Two nights' starts logged; the other nights not at all.
                for day in days.keys where day != -3 && day != -2 { days[day]?.night = nil }
            }
            if self == .calmAndHint1 {
                // Today's naps short, so the early bedtime of 1.5 is due as well.
                days[0]?.naps = [(570, 600), (780, 810)]
            }
            return days
        case .wakeSpread:
            var days = Self.history(base, from: -7, table)
            for (index, day) in (-7 ... -1).enumerated() {
                days[day - 1]?.night?.end += Self.wakeSpreadOffsets[index]
            }
            return days
        case .wakeShift:
            let shift = SeedLevers.shiftMinutes(default: 45)
            var days = Self.history(base, from: -7) { day in
                var shape = base.table(day)
                shape.naps = shape.naps.map { ($0.start + shift, $0.end + shift) }
                return shape
            }
            for day in -8 ... -2 { days[day]?.night?.end += shift }
            return days
        case .scoreRef2, .scoreRef3:
            let full = self == .scoreRef2 ? 2 : 3
            return Self.history(base, from: -14) { day in
                day >= -full ? base.table(day) : RhythmDay(naps: [], night: base.table(day).night)
            }
        case .history120, .history120Preterm:
            return Self.history120(base)
        case .dayRhythmMix:
            return Self.dayRhythmMix(base)
        default: preconditionFailure("\(self) is not a rhythm seed")
        }
    }

    /// The morning wakes of `wakeSpread`, minutes from the schedule's wake,
    /// oldest date first: 105 min apart at most, the median on the schedule.
    static let wakeSpreadOffsets = [-45, 60, -30, 45, -15, 30, 0]

    /// A fitted day: each window 15 min shorter and each nap 20 min longer
    /// than the table's, then a last window of the cap + 30, which a fitted
    /// median passes before the cap repair while the day stays full.
    private static func fitted(_ base: RhythmBase, _ day: Int) -> RhythmDay {
        let plan = base.plan(day)
        var clock = plan.wakeMinutes
        var naps: [(start: Int, end: Int)] = []
        for (index, nap) in plan.naps.enumerated() {
            clock += plan.windows[index].minutes - 15
            naps.append((clock, clock + nap.minutes + 20))
            clock += nap.minutes + 20
        }
        return RhythmDay(naps: naps, night: (clock + base.row(day).windowCap + 30, base.plan(day + 1).wakeMinutes))
    }

    /// One full-day edge per date, at the window's two ends the edges that a
    /// missing night makes: one night is both a date's night start and the
    /// next date's morning wake.
    private static func fullDayEdges(_ base: RhythmBase) -> [Int: RhythmDay] {
        var days = history(base, from: -7) { base.table($0) }
        let limit = { (day: Int) in base.row(day).windowCap + SleepFullDay.overCapMinutes }
        days[-8]?.night = nil
        let capEdge = days[-6]!.naps.last!.end + limit(-6)
        let pastEdge = days[-5]!.naps.last!.end + limit(-5) + 1
        days[-6]?.night?.start = capEdge
        days[-5]?.night?.start = pastEdge
        // One nap fewer, laid out as the table lays out the lower count: only the count breaks the day.
        days[-4] = base.table(-4, napCount: base.plan(-4).napCount - 1)
        // One nap that leaves no time awake past the limit: only the count breaks the day.
        let plan = base.plan(-3)
        let napStart = plan.wakeMinutes + limit(-3) - 10, napEnd = plan.bedtimeMinutes - limit(-3) + 10
        precondition(napEnd - napStart >= 30, "fullDayEdges: the schedule leaves no room for one nap at -3")
        days[-3]?.naps = [(napStart, napEnd)]
        days[-1]?.night = nil
        days[0]?.naps = []
        return days
    }

    /// Two hour-long naps and the last two windows 20 min over the cap; the
    /// first window takes the rest of the day.
    private static func twoNapsOverCap(_ base: RhythmBase, _ day: Int) -> RhythmDay {
        let plan = base.plan(day)
        let over = base.row(day).windowCap + 20, nap = 60
        let first = plan.bedtimeMinutes - plan.wakeMinutes - 2 * nap - 2 * over
        precondition(first >= 45, "napTransitionCap: the schedule is too short for two windows over the cap")
        let firstNap = plan.wakeMinutes + first
        let secondNap = firstNap + nap + over
        return RhythmDay(naps: [(firstNap, firstNap + nap), (secondNap, secondNap + nap)],
                         night: (secondNap + nap + over, base.plan(day + 1).wakeMinutes))
    }

    /// The runs of `dayRhythmMix`, by date (days before today): the nights
    /// shortened by wakings, so start and end stay and every date stays full.
    enum DayRhythmMix {
        static let first = -25
        /// Five wakings (100 min less night and total): a figure in the 60s.
        static let littleDifferent = -10
        /// Eight wakings (160 min less): a figure in the 40s.
        static let noticeablyDifferent = -8
        /// No night logged the evening before: this date and the one before it are not full.
        static let missingMorning = -6
        /// Three nights in a row under the age's usual range: the chronic note.
        static let shortRun = -3 ... -1
    }

    /// 25 dates as the table plans them, with one date of each band, two
    /// dates not full and a run of short nights that ends yesterday.
    private static func dayRhythmMix(_ base: RhythmBase) -> [Int: RhythmDay] {
        var days = history(base, from: DayRhythmMix.first) { base.table($0) }
        // A date's night is the one that ends its morning: set on the date before.
        days[DayRhythmMix.littleDifferent - 1]?.nightWakings = 5
        days[DayRhythmMix.noticeablyDifferent - 1]?.nightWakings = 8
        days[DayRhythmMix.missingMorning - 1]?.night = nil
        for day in DayRhythmMix.shortRun {
            guard let night = days[day - 1]?.night else { continue }
            let length = 1440 + night.end - night.start
            let target = base.row(day).night.lowerBound - 45
            days[day - 1]?.nightWakings = max(1, (length - target + RhythmDay.nightWaking - 1) / RhythmDay.nightWaking)
        }
        return days
    }

    /// The named runs of `history120`, by date (days before today).
    enum History120 {
        static let days = 120
        /// Dates with no nap logged: not full.
        static let notFull: Set<Int> = [-100, -75, -52]
        /// Dates whose night starts at 00:20 the next date: the last time
        /// awake passes the limit, so the date is not full.
        static let afterMidnight: Set<Int> = [-90, -65, -48]
        /// Dates whose night (the one ending that morning) sleeps 45 min under
        /// the usual range for the date's age: an early wake and, where that
        /// alone would make the first window too long, short wakings. A run
        /// of three and a run of two, all full.
        static let shortNights: Set<Int> = [-60, -59, -58, -20, -19]
        /// Fifteen dates with no nap logged: the score's reference days (the
        /// full days of the last 14) drop to 0, 1 and 2 on the dates right
        /// after, whether a date counts itself or not; the dates before keep 3 or more.
        static let referenceGap: ClosedRange<Int> = -44 ... -30
        /// Minutes after midnight that the after-midnight nights start at.
        static let afterMidnightStart = 20
        static let seed: UInt64 = 0x0001_6000_0120
    }

    /// 120 dates around the table's plan for each date's age, every time
    /// jittered ±15 min by a fixed-seed generator: the same days for the same
    /// `-BBNow` on every run.
    private static func history120(_ base: RhythmBase) -> [Int: RhythmDay] {
        var generator = SplitMix64(seed: History120.seed)
        func jitter() -> Int { Int(generator.next() % 31) - 15 }
        let first = -History120.days
        var days: [Int: RhythmDay] = [:]
        var wake = base.plan(first).wakeMinutes + jitter()
        for day in first - 1 ... -1 {
            let plan = base.plan(day)
            var naps: [(start: Int, end: Int)] = []
            var floor = wake + 15
            let skipsNaps = day < first || History120.notFull.contains(day) || History120.referenceGap.contains(day)
            if !skipsNaps {
                for slot in plan.naps {
                    let start = max(slot.start + jitter(), floor)
                    let end = max(slot.end + jitter(), start + 20)
                    naps.append((start, end))
                    floor = end + 15
                }
            }
            let start = History120.afterMidnight.contains(day)
                ? 1440 + History120.afterMidnightStart
                : max(plan.bedtimeMinutes + jitter(), floor)
            let next = base.plan(day + 1)
            var wakings = 0
            if History120.shortNights.contains(day + 1) {
                // Woken early, but never so early that the morning's first
                // window passes the limit and the date stops being full; the
                // wakings take the rest.
                let asleep = base.row(day + 1).night.lowerBound - 45
                let earliest = (next.naps.first?.start ?? next.wakeMinutes) - base.row(day + 1).windowCap - 60
                wake = max(start + asleep - 1440, earliest)
                let over = wake + 1440 - start - asleep
                wakings = max(0, (over + RhythmDay.nightWaking - 1) / RhythmDay.nightWaking)
            } else {
                wake = next.wakeMinutes + jitter()
            }
            days[day] = RhythmDay(naps: naps, night: (start, wake), nightWakings: wakings)
        }
        days[0] = RhythmDay(naps: base.table(0).naps, night: nil)
        return days
    }
}

/// A small fixed-seed generator (SplitMix64): the system generator cannot be
/// seeded, and a fixture must give the same days on every run.
struct SplitMix64: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// The seeds' own launch levers, read at seed time. A malformed value stops
/// the launch, as `-BBNow` does: a typo would seed another state and the
/// check would pass on it.
enum SeedLevers {
    /// `-BBShiftMinutes <n>`: the week's bedtime or wake shift.
    static func shiftMinutes(default fallback: Int, defaults: UserDefaults = .standard) -> Int {
        read("BBShiftMinutes", default: fallback, in: -120 ... 120, defaults: defaults)
    }

    /// `-BBAgeDays <n>`: the empty baby's age.
    static var ageDays: Int { read("BBAgeDays", default: 180, in: 0 ... 1500, defaults: .standard) }

    /// The value, the default when absent, nil when malformed or out of range.
    static func parse(_ raw: String?, default fallback: Int, in range: ClosedRange<Int>) -> Int? {
        guard let raw else { return fallback }
        guard let value = Int(raw), range.contains(value) else { return nil }
        return value
    }

    private static func read(_ key: String, default fallback: Int, in range: ClosedRange<Int>,
                             defaults: UserDefaults) -> Int {
        let raw = defaults.string(forKey: key)
        guard let value = parse(raw, default: fallback, in: range) else {
            fatalError("-\(key) \(raw ?? "") is not a whole number in \(range)")
        }
        return value
    }
}
#endif
