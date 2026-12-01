import Foundation

/// The numbers of the day's re-plan that do not change with the age, each in
/// one place. Every age-dependent length (the short nap, the shortest window,
/// the cap, the longest nap) is read from the baby's `SleepUsualRow`.
enum SleepDayRules {
    /// A nap counts as done as planned at this share of its plan…
    static let fulfilledShare = 0.9
    /// …or when it falls short of its plan by this many minutes or fewer.
    static let fulfilledSlackMinutes = 10
    /// After a short nap the next window is this share of its plan, and never
    /// longer than the age's shortest window.
    static let shortNapWindowFactor = 0.7
    /// "A sleep seems not logged" comes after the longer of these two: a fixed
    /// minimum and a multiple of the age's window cap.
    static let notLoggedMinimumMinutes = 180
    static let notLoggedCapFactor = 2.5
    /// A bedtime the re-plan moves earlier stays within this many minutes of
    /// the schedule's bedtime, and never before `earliestBedtimeMinutes`.
    static let earlyBedtimeLimitMinutes = 60
    static let earliestBedtimeMinutes = 17 * 60
    /// A safety stop, not a sleep rule: the most bridge naps one re-plan adds.
    static let maximumAddedNaps = 4
}

/// What has happened today, in minutes from midnight: the morning's real wake
/// and the day's naps in order, the last one possibly still running.
struct SleepDayFacts: Equatable, Sendable {
    struct Nap: Equatable, Sendable {
        let start: Int
        /// `nil` while the nap is still going; only the last nap may run.
        let end: Int?

        init(start: Int, end: Int?) {
            self.start = start
            self.end = end
        }
    }

    /// The morning's real wake; `nil` reads the schedule's wake.
    var wakeMinutes: Int?
    var naps: [Nap]
    /// "Put down now": the parent is settling the baby for the next nap at
    /// this time; no sleep has started yet.
    var putDownMinutes: Int?

    init(wakeMinutes: Int? = nil, naps: [Nap] = [], putDownMinutes: Int? = nil) {
        self.wakeMinutes = wakeMinutes
        self.naps = naps
        self.putDownMinutes = putDownMinutes
    }
}

/// The plan of today as the day goes: the base plan from the real wake, then
/// each logged nap moves only what comes after it.
///
/// Pure: the clock is `now`, minutes from the same midnight as the facts. A
/// finished nap is shown as logged and never moves; the windows and naps
/// still to come are re-planned so that no window is above the age's cap and
/// bedtime is never later than the schedule's.
struct SleepDayPlan: Equatable, Sendable {
    /// How a finished nap went against its plan.
    enum Outcome: Equatable, Sendable {
        /// At least 90 % of the plan, or short of it by 10 minutes or fewer.
        case fulfilled
        /// Under the age's short-nap length.
        case short
        /// Longer than its plan.
        case long
        /// Neither done as planned nor short: the rest of the day takes the
        /// missing sleep without other change.
        case underPlan
        /// A nap the plan had no slot for.
        case unplanned
    }

    enum NapState: Equatable, Sendable {
        case done(Outcome)
        case running
        /// The planned start has passed with no nap begun.
        case overdue
        case planned
    }

    struct Nap: Equatable, Sendable {
        let start: Int
        /// For a running nap, its planned end or `now`, whichever is later.
        let end: Int
        /// The length the plan had for it; `nil` for an unplanned nap.
        let plannedMinutes: Int?
        let state: NapState

        var minutes: Int { end - start }
    }

    /// What today's facts changed against the morning's plan.
    enum Change: Hashable, Sendable {
        case shortNap, longNap, napRemoved, napAdded, bedtimeEarlier
    }

    let wakeMinutes: Int
    let bedtimeMinutes: Int
    let scheduleBedtimeMinutes: Int
    /// Every window of the day: the lived ones as they were, then the planned.
    let windows: [SleepBasePlan.Slot]
    let naps: [Nap]
    /// The morning's plan, from the real wake.
    let base: SleepBasePlan
    let daySleepTargetMinutes: Int
    /// The end of the last finished sleep, the night's when no nap is done.
    let lastRealSleepEndMinutes: Int
    /// How late the overdue nap is, when one is.
    let overdueMinutes: Int?
    /// How far the running nap is past its planned end, when it is.
    let overByMinutes: Int?
    let seemsNotLogged: Bool
    let changes: Set<Change>

    /// - Parameters:
    ///   - row: the age's row; `nil` past the table's range (a night-only day).
    ///   - now: minutes from the facts' midnight.
    static func make(row: SleepUsualRow?, schedule: SleepSchedule, facts: SleepDayFacts, now: Int) -> SleepDayPlan {
        let wake = facts.wakeMinutes ?? schedule.wakeMinutes
        let base = morningPlan(row: row, schedule: schedule, wakeMinutes: wake)
        return SleepDayPlan(wakeMinutes: wake, bedtimeMinutes: base.bedtimeMinutes,
                            scheduleBedtimeMinutes: schedule.bedtimeMinutes, windows: base.windows,
                            naps: base.naps.map { Nap(start: $0.start, end: $0.end, plannedMinutes: $0.minutes, state: .planned) },
                            base: base, daySleepTargetMinutes: base.daySleepMinutes, lastRealSleepEndMinutes: wake,
                            overdueMinutes: nil, overByMinutes: nil, seemsNotLogged: false, changes: [])
    }

    /// How a finished nap went against the length planned for it.
    static func outcome(actual: Int, planned: Int?, row: SleepUsualRow) -> Outcome {
        guard let planned else { return .unplanned }
        if actual > planned { return .long }
        if Double(actual) >= SleepDayRules.fulfilledShare * Double(planned)
            || planned - actual <= SleepDayRules.fulfilledSlackMinutes { return .fulfilled }
        return actual < row.shortNap ? .short : .underPlan
    }

    /// The base plan from the morning's real wake with the schedule's bedtime.
    /// A shorter day loses naps from the end while the count does not fit (the
    /// bridge goes first, so the last window keeps the shortest); a longer day
    /// gains one while it is too long for the count.
    static func morningPlan(row: SleepUsualRow?, schedule: SleepSchedule, wakeMinutes wake: Int) -> SleepBasePlan {
        let planned = SleepBasePlan.make(row: row, schedule: schedule)
        guard wake != schedule.wakeMinutes else { return planned }
        guard let row, !planned.isNightOnly else {
            return SleepBasePlan.make(row: row, wakeMinutes: wake, bedtimeMinutes: schedule.bedtimeMinutes,
                                      napCount: planned.isNightOnly ? 0 : schedule.napCount)
        }
        let day = schedule.bedtimeMinutes - wake
        var count = planned.napCount
        while count > 1, let range = row.dayRange(napCount: count), day < range.lowerBound { count -= 1 }
        while let range = row.dayRange(napCount: count), day > range.upperBound,
              count + 1 <= max(row.naps.upperBound, planned.napCount),
              row.dayRange(napCount: count + 1) != nil { count += 1 }
        return SleepBasePlan.make(row: row, wakeMinutes: wake, bedtimeMinutes: schedule.bedtimeMinutes, napCount: count)
    }
}
