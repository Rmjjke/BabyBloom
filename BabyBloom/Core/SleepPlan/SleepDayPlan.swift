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

    /// Yesterday's missing day sleep moves today's bedtime earlier by this
    /// share of it, at most `carryOverMaximumMinutes`, when it was more than
    /// `carryOverDeficitMinutes` under the low end of the age's range, from
    /// `carryOverFromMonth`.
    static let carryOverFromMonth = 4
    static let carryOverDeficitMinutes = 60
    static let carryOverShare = 0.25
    static let carryOverMaximumMinutes = 30

    /// A night more than `shortNightDeficitMinutes` under the low end of the
    /// age's range adds this share of what is missing to the day's sleep, at
    /// most `shortNightMaximumMinutes`.
    static let shortNightDeficitMinutes = 30
    static let shortNightShare = 0.4
    static let shortNightMaximumMinutes = 20

    /// The four early-bedtime rules, each against the window from the last
    /// real sleep to the day's latest bedtime: the day's sleep is done (within
    /// `daySleepDoneSlackMinutes` of the range's top), too many short naps,
    /// too little day sleep, or simply a long window (from `longWindowFromMonth`).
    static let daySleepDoneSlackMinutes = 5
    static let daySleepDoneOverCapMinutes = 15
    static let shortNapsCount = 3
    static let shortNapsUnderMinutes = 30
    static let littleDaySleepShare = 0.9
    static let littleDaySleepOverCapMinutes = 20
    static let longWindowOverCapMinutes = 60
    static let longWindowFromMonth = 4

    /// A day reads as abandoned after this long past the cap with no sleep logged.
    static let abandonedOverCapMinutes = 60
}

/// What has happened today, in minutes from midnight: the morning's real wake
/// and the day's naps in order, the last one possibly still running.
struct SleepDayFacts: Equatable, Sendable {
    /// Yesterday as the record has it: its day sleep and whether it counts
    /// as a full day (a morning wake, a night start, half the naps logged).
    struct PreviousDay: Equatable, Sendable {
        let daySleepMinutes: Int
        let isFull: Bool

        init(daySleepMinutes: Int, isFull: Bool) {
            self.daySleepMinutes = daySleepMinutes
            self.isFull = isFull
        }
    }

    /// How much record the baby has; the caller knows, the facts cannot tell.
    enum History: Equatable, Sendable {
        /// Earlier days are in the record.
        case days
        /// Today is the first day logged: the windows are the age's usual one.
        case firstDay
        /// Nothing is logged at all: the plain plan from the schedule.
        case noRecord
    }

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
    /// this time; no sleep has started yet. The caller leaves out a tap made
    /// for another nap: the minutes alone cannot tell.
    var putDownMinutes: Int?
    var yesterday: PreviousDay?
    /// Last night's sleep.
    var nightMinutes: Int?
    var history: History

    init(wakeMinutes: Int? = nil, naps: [Nap] = [], putDownMinutes: Int? = nil,
         yesterday: PreviousDay? = nil, nightMinutes: Int? = nil, history: History = .days) {
        self.wakeMinutes = wakeMinutes
        self.naps = naps
        self.putDownMinutes = putDownMinutes
        self.yesterday = yesterday
        self.nightMinutes = nightMinutes
        self.history = history
    }
}

/// The plan of today as the day goes: the base plan from the real wake, then
/// each logged nap moves only what comes after it.
///
/// Pure: the clock is `now`, minutes from the same midnight as the facts. A
/// finished nap is shown as logged and never moves; the windows and naps
/// still to come are re-planned so that no window is above the age's cap
/// (unless bedtime is already at its earliest and no bridge nap fits) and
/// bedtime is never later than the schedule's, unless a nap ends after it.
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
        /// The planned start has passed with no nap begun, or "Put down now"
        /// has just made this minute its start.
        case overdue
        case planned
    }

    struct Nap: Equatable, Sendable {
        let start: Int
        /// For a running nap, its planned end or `now`, whichever is later.
        let end: Int
        /// The length the plan had for it, cut to the time left when it
        /// began late; `nil` for an unplanned nap.
        let plannedMinutes: Int?
        let state: NapState

        var minutes: Int { end - start }
    }

    /// What today's facts changed against the morning's plan.
    enum Change: Hashable, Sendable {
        case shortNap, longNap, napRemoved, napAdded, bedtimeEarlier
    }

    /// The evening's early bedtime and the rule that asked for it.
    struct EarlyBedtime: Equatable, Sendable {
        enum Reason: Equatable, Sendable {
            case daySleepDone, shortNaps, littleDaySleep, longWindow
        }

        let reason: Reason
        let bedtimeMinutes: Int
        /// `false` while the overdue last nap still fits: the plan keeps it
        /// and this bedtime is the other way.
        let applied: Bool
    }

    enum NextSleep: Equatable, Sendable {
        case nap(startMinutes: Int, overdue: Bool)
        case night(bedtimeMinutes: Int)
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
    /// How late the overdue nap is, when one is: 0 in the minute of "Put down now".
    let overdueMinutes: Int?
    /// How far the running nap is past its planned end, when it is.
    let overByMinutes: Int?
    let seemsNotLogged: Bool
    /// Whether a nap begun now still leaves the shortest window before the
    /// day's latest bedtime. Past that "Put down now" would cut the last
    /// window under it, and later still move bedtime itself.
    let napStillFits: Bool
    let changes: Set<Change>
    /// How much earlier the day's latest bedtime is for yesterday's missing sleep.
    let carryOverMinutes: Int
    /// What a short night added to the day's sleep target.
    let addedDaySleepMinutes: Int
    let earlyBedtime: EarlyBedtime?
    /// Too little is logged to follow the day: the plain morning plan is shown.
    let abandoned: Bool
    /// `nil` while a nap runs.
    let nextSleep: NextSleep?

    /// - Parameters:
    ///   - row: the age's row; `nil` past the table's range (a night-only day).
    ///   - now: minutes from the facts' midnight.
    static func make(row: SleepUsualRow?, schedule: SleepSchedule, facts: SleepDayFacts, now: Int) -> SleepDayPlan {
        let scheduleBedtime = schedule.bedtimeMinutes
        // With nothing logged at all the facts say nothing: the schedule's plan.
        if facts.history == .noRecord {
            return plain(base: SleepBasePlan.make(row: row, schedule: schedule), wakeMinutes: schedule.wakeMinutes,
                         lastRealSleepEnd: schedule.wakeMinutes, scheduleBedtime: scheduleBedtime, now: now,
                         abandoned: false, seemsNotLogged: false)
        }
        let wake = facts.wakeMinutes ?? schedule.wakeMinutes
        let base = morningPlan(row: row, schedule: schedule, wakeMinutes: wake)
        let naps = facts.naps.sorted { $0.start < $1.start }
        let isRunning = naps.contains { $0.end == nil }

        guard let row, !base.isNightOnly else {
            let done = naps.compactMap { nap in
                nap.end.map { Nap(start: nap.start, end: $0, plannedMinutes: nil, state: .done(.unplanned)) }
            }
            return SleepDayPlan(wakeMinutes: wake, bedtimeMinutes: scheduleBedtime,
                                scheduleBedtimeMinutes: scheduleBedtime, windows: [], naps: done, base: base,
                                daySleepTargetMinutes: 0, lastRealSleepEndMinutes: done.last?.end ?? wake,
                                overdueMinutes: nil, overByMinutes: nil, seemsNotLogged: false, napStillFits: false,
                                changes: [],
                                carryOverMinutes: 0, addedDaySleepMinutes: 0, earlyBedtime: nil, abandoned: false,
                                nextSleep: isRunning ? nil : .night(bedtimeMinutes: scheduleBedtime))
        }

        let notLoggedAfter = max(SleepDayRules.notLoggedMinimumMinutes,
                                 Int((SleepDayRules.notLoggedCapFactor * Double(row.windowCap)).rounded()))
        let finished = naps.filter { $0.end != nil }
        let lastFinished = finished.compactMap(\.end).max() ?? wake

        // Yesterday's missing sleep ends today earlier, within the same limit
        // as every early bedtime.
        let carry = carryOverMinutes(row: row, yesterday: facts.yesterday)
        let latest = min(scheduleBedtime, max(scheduleBedtime - carry, SleepDayRules.earliestBedtimeMinutes))
        let napFits = { (start: Int) in start + row.shortNap + row.shortestWindow <= latest }
        let untapped = { () -> SleepDayPlan in
            var without = facts
            without.putDownMinutes = nil
            return make(row: row, schedule: schedule, facts: without, now: now)
        }
        // A tap counts for nothing once a sleep has ended after it, and while
        // its nap does not fit: it did at the tap, but the schedule or the
        // records can change later.
        if let tap = facts.putDownMinutes, tap < lastFinished || !napFits(tap) { return untapped() }

        // A morning wake, then silence past the cap with under half the naps
        // logged: the record cannot carry a live plan, so the plain one shows.
        if facts.history == .days, facts.wakeMinutes != nil, facts.putDownMinutes == nil, !isRunning,
           finished.count * 2 < base.napCount,
           now - lastFinished > row.windowCap + SleepDayRules.abandonedOverCapMinutes {
            // Yesterday's carry-over holds here too: the plain day ends at the
            // day's latest bedtime, so a sleep logged later does not pull
            // bedtime earlier than the one shown.
            let layout = latest < scheduleBedtime
                ? SleepBasePlan.make(row: row, wakeMinutes: wake, bedtimeMinutes: latest, napCount: base.napCount)
                : base
            return plain(base: base, layout: layout, wakeMinutes: wake, lastRealSleepEnd: lastFinished,
                         scheduleBedtime: scheduleBedtime, now: now, abandoned: true,
                         seemsNotLogged: now - lastFinished >= notLoggedAfter)
        }

        let floor = min(scheduleBedtime, max(scheduleBedtime - SleepDayRules.earlyBedtimeLimitMinutes,
                                             SleepDayRules.earliestBedtimeMinutes))
        let napStillFits = napFits(now)
        // A short night raises the day's sleep inside the range of the count.
        let upper = row.daySleepRange(napCount: base.napCount)?.upperBound ?? base.daySleepMinutes
        let target = max(base.daySleepMinutes,
                         min(base.daySleepMinutes + addedDaySleep(row: row, nightMinutes: facts.nightMinutes), upper))

        var day = Replan(row: row, anchor: wake, windows: base.windows.map(\.minutes),
                         naps: base.naps.map(\.minutes), bedtime: scheduleBedtime,
                         latestBedtime: latest, floorBedtime: floor)
        // A wake far from the schedule's can leave the morning's layout over
        // the cap or under the shortest; the same limits hold before any nap.
        // A short night or yesterday's carry-over re-plans the morning too, so
        // the windows give way, not the added sleep. The schedule's own
        // morning stays as the parent set it.
        if wake != schedule.wakeMinutes || target != base.daySleepMinutes || latest != scheduleBedtime {
            day.replan(sleepLeft: target)
        }
        var slept = 0
        var lived: [Nap] = []
        var livedWindows: [SleepBasePlan.Slot] = []
        var changes = Set<Change>()
        var lastEnd = wake
        var running: Nap?
        var overBy: Int?

        for fact in naps {
            // Begun late, a nap is planned to leave the shortest window before
            // the day's latest bedtime. The short nap (or its own plan, when
            // shorter) comes before that window, so it may still end too late.
            let planned = day.naps.first.map { length in
                min(length, max(min(row.shortNap, length), latest - row.shortestWindow - fact.start))
            }
            livedWindows.append(SleepBasePlan.Slot(start: day.anchor, end: max(day.anchor, fact.start)))
            guard let end = fact.end else {
                // A running nap holds its planned length until it passes it;
                // the rest of the day is laid out from its expected end, as
                // it will be if the nap ends then.
                let length = planned ?? row.shortNap
                let expected = max(fact.start + length, now)
                if let planned, now > fact.start + planned { overBy = now - fact.start - planned }
                running = Nap(start: fact.start, end: expected, plannedMinutes: planned, state: .running)
                slept += expected - fact.start
                let asPlanned = planned != nil && expected == fact.start + length
                if !day.consumeNext(endingAt: expected, asPlanned: asPlanned) {
                    day.replan(sleepLeft: target - slept)
                }
                break
            }
            let actual = end - fact.start
            let outcome = outcome(actual: actual, planned: planned, row: row)
            lived.append(Nap(start: fact.start, end: end, plannedMinutes: planned, state: .done(outcome)))
            // A nap done as planned keeps the rest of the day as it was.
            slept += outcome == .fulfilled ? planned ?? actual : actual
            lastEnd = end
            if day.consumeNext(endingAt: end, asPlanned: outcome == .fulfilled) { continue }
            switch outcome {
            case .short:
                changes.insert(.shortNap)
                if let planned { day.afterShortNap(missingMinutes: planned - actual) }
            case .long:
                changes.insert(.longNap)
            default:
                break
            }
            day.replan(sleepLeft: target - slept)
        }

        let putDown = running == nil ? facts.putDownMinutes : nil
        if putDown != nil, day.naps.isEmpty { return untapped() }
        // The first day has no rhythm of its own yet: the next sleep comes
        // after the age's usual window. Also from a running nap's expected
        // end, so the next nap stays where it is when that nap ends then.
        if facts.history == .firstDay, putDown == nil, !day.naps.isEmpty {
            day.fixedFirst = row.usualWindow
            day.replan(sleepLeft: target - slept)
        }

        var overdue: Int?
        if let at = putDown {
            day.putDown(at: at)
            day.replan(sleepLeft: target - slept)
            // No sleep came in the time that nap was to take, and it is too
            // late for another: the day is read as if there had been no tap.
            if !napStillFits, now - at >= day.naps[0] { return untapped() }
            // The tap starts no sleep: until one is logged the nap is late
            // again, now from the tap.
            if at <= now { overdue = now - at }
        } else if running == nil, !day.naps.isEmpty, day.anchor + day.windows[0] < now {
            overdue = now - day.anchor - day.windows[0]
        }

        // The four early-bedtime rules read the evening only: no real nap
        // left to plan, or the last one overdue.
        var earlyBedtime: EarlyBedtime?
        let reason = running == nil && putDown == nil
            ? earlyBedtimeReason(row: row, logged: lived.map(\.minutes), windowMinutes: latest - lastEnd) : nil
        let lastShort = (lived.last?.minutes ?? row.shortNap) < row.shortNap
        let early = min(latest, max(floor, lastEnd + (lastShort ? row.shortestWindow : row.windowCap)))
        if let reason {
            // Only bridges left (an overdue one included): the day is re-planned
            // to end at E whatever the time, so the plan does not flip back once
            // the earlier plan's bridge passes its start.
            if day.naps.count == day.bridges, early < day.end {
                // The window a rule fixed before a bridge (after a short nap)
                // holds for the bridge the earlier day may add again.
                var ended = day
                let beforeBridge = ended.fixedFirst ?? ended.shortBeforeBridge
                ended.endDay(at: early)
                ended.shortBeforeBridge = beforeBridge
                ended.replan(sleepLeft: 0)
                // An evening past the cap with no bridge fitting is worse than
                // the day as planned: that day stands and E is only offered.
                let overCap = { (plan: Replan) in plan.windows.contains { $0 > row.windowCap } }
                if ended.end < day.end, !overCap(ended) || overCap(day) {
                    day = ended
                    earlyBedtime = EarlyBedtime(reason: reason, bedtimeMinutes: day.end, applied: true)
                    overdue = !day.naps.isEmpty && day.anchor + day.windows[0] < now
                        ? now - day.anchor - day.windows[0] : nil
                } else if ended.end < day.end {
                    earlyBedtime = EarlyBedtime(reason: reason, bedtimeMinutes: ended.end, applied: false)
                }
            }
            if overdue != nil, napStillFits, day.naps.count == 1 || day.naps.count == day.bridges, early < day.end {
                earlyBedtime = EarlyBedtime(reason: reason, bedtimeMinutes: early, applied: false)
            }
        }
        // The overdue last nap (or bridge) stays while a short nap and the
        // shortest window still fit before the day's latest bedtime (not E:
        // a bridge that still fits is not dropped for it). Past that it can
        // no longer come, at every age, with or without a rule: the day
        // ends, at E when a rule asks for it and else at the planned
        // bedtime. A day with more naps missed is the abandoned day's to
        // read. A tap's nap keeps its time to start: past it the day reads
        // as untapped.
        if overdue != nil, putDown == nil, !napStillFits, day.naps.count == 1 || day.naps.count == day.bridges {
            // No re-plan after it: a bridge now would start in the past.
            let at = reason == nil ? day.end : min(early, day.end)
            day.endDay(at: at)
            overdue = nil
            if let reason { earlyBedtime = EarlyBedtime(reason: reason, bedtimeMinutes: at, applied: true) }
        }

        // Lay out what is still to come from the anchor.
        var windows = livedWindows
        var planned: [Nap] = []
        var clock = day.anchor
        for i in day.windows.indices {
            windows.append(SleepBasePlan.Slot(start: clock, end: clock + day.windows[i]))
            clock += day.windows[i]
            if i < day.naps.count {
                let state: NapState = (i == 0 && overdue != nil) ? .overdue : .planned
                planned.append(Nap(start: clock, end: clock + day.naps[i], plannedMinutes: day.naps[i], state: state))
                clock += day.naps[i]
            }
        }
        let allNaps = lived + (running.map { [$0] } ?? []) + planned
        let bedtime = clock
        if bedtime < scheduleBedtime { changes.insert(.bedtimeEarlier) }
        if allNaps.count > base.napCount { changes.insert(.napAdded) }
        if allNaps.count < base.napCount { changes.insert(.napRemoved) }

        let next: NextSleep? = running != nil ? nil
            : planned.first.map { .nap(startMinutes: $0.start, overdue: $0.state == .overdue) }
                ?? .night(bedtimeMinutes: bedtime)
        return SleepDayPlan(wakeMinutes: wake, bedtimeMinutes: bedtime, scheduleBedtimeMinutes: scheduleBedtime,
                            windows: windows, naps: allNaps, base: base, daySleepTargetMinutes: target,
                            lastRealSleepEndMinutes: lastEnd, overdueMinutes: overdue, overByMinutes: overBy,
                            seemsNotLogged: running == nil && now - lastEnd >= notLoggedAfter,
                            napStillFits: napStillFits, changes: changes,
                            carryOverMinutes: scheduleBedtime - latest, addedDaySleepMinutes: target - base.daySleepMinutes,
                            earlyBedtime: earlyBedtime, abandoned: false, nextSleep: next)
    }

    /// The base plan as it stands, every slot planned and nothing changed:
    /// the next sleep is the first slot still ahead of `now`. The last real
    /// sleep stays the logged one, so "awake for" reads the record.
    /// - Parameter layout: the slots shown; `base` unless yesterday's
    ///   carry-over ends the day earlier.
    private static func plain(base: SleepBasePlan, layout: SleepBasePlan? = nil, wakeMinutes: Int,
                              lastRealSleepEnd: Int, scheduleBedtime: Int,
                              now: Int, abandoned: Bool, seemsNotLogged: Bool) -> SleepDayPlan {
        let layout = layout ?? base
        let naps = layout.naps.map { Nap(start: $0.start, end: $0.end, plannedMinutes: $0.minutes, state: .planned) }
        let next: NextSleep = naps.first { $0.start >= now }.map { .nap(startMinutes: $0.start, overdue: false) }
            ?? .night(bedtimeMinutes: layout.bedtimeMinutes)
        return SleepDayPlan(wakeMinutes: wakeMinutes, bedtimeMinutes: layout.bedtimeMinutes,
                            scheduleBedtimeMinutes: scheduleBedtime, windows: layout.windows, naps: naps, base: base,
                            daySleepTargetMinutes: layout.daySleepMinutes, lastRealSleepEndMinutes: lastRealSleepEnd,
                            overdueMinutes: nil, overByMinutes: nil, seemsNotLogged: seemsNotLogged,
                            napStillFits: false, changes: layout.bedtimeMinutes < scheduleBedtime ? [.bedtimeEarlier] : [],
                            carryOverMinutes: scheduleBedtime - layout.bedtimeMinutes, addedDaySleepMinutes: 0,
                            earlyBedtime: nil, abandoned: abandoned, nextSleep: next)
    }

    /// Yesterday's missing day sleep as minutes off today's bedtime: only
    /// after a full day, from the age the rule starts at.
    static func carryOverMinutes(row: SleepUsualRow, yesterday: SleepDayFacts.PreviousDay?) -> Int {
        guard let yesterday, yesterday.isFull, row.month >= SleepDayRules.carryOverFromMonth else { return 0 }
        let deficit = row.daySleep.lowerBound - yesterday.daySleepMinutes
        guard deficit > SleepDayRules.carryOverDeficitMinutes else { return 0 }
        return min(SleepDayRules.carryOverMaximumMinutes, Int((SleepDayRules.carryOverShare * Double(deficit)).rounded()))
    }

    /// The day sleep a short night adds, before the range's top caps it.
    static func addedDaySleep(row: SleepUsualRow, nightMinutes: Int?) -> Int {
        guard let night = nightMinutes else { return 0 }
        let deficit = row.night.lowerBound - night
        guard deficit > SleepDayRules.shortNightDeficitMinutes else { return 0 }
        return min(SleepDayRules.shortNightMaximumMinutes, Int((SleepDayRules.shortNightShare * Double(deficit)).rounded()))
    }

    /// The first of the four rules that holds, the window measured from the
    /// last real sleep to the day's latest bedtime.
    static func earlyBedtimeReason(row: SleepUsualRow, logged: [Int], windowMinutes window: Int) -> EarlyBedtime.Reason? {
        let slept = logged.reduce(0, +)
        let cap = row.windowCap
        if slept >= row.daySleep.upperBound - SleepDayRules.daySleepDoneSlackMinutes,
           window > cap + SleepDayRules.daySleepDoneOverCapMinutes { return .daySleepDone }
        if logged.filter({ $0 < SleepDayRules.shortNapsUnderMinutes }).count >= SleepDayRules.shortNapsCount,
           window > cap { return .shortNaps }
        if Double(slept) < SleepDayRules.littleDaySleepShare * Double(row.daySleep.lowerBound),
           window > cap + SleepDayRules.littleDaySleepOverCapMinutes { return .littleDaySleep }
        if row.month >= SleepDayRules.longWindowFromMonth,
           window > cap + SleepDayRules.longWindowOverCapMinutes { return .longWindow }
        return nil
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

/// The rest of a day being re-planned: from `anchor`, window 0, nap 0, …, the
/// last window to bedtime.
private struct Replan {
    let row: SleepUsualRow
    var anchor: Int
    var windows: [Int]
    var naps: [Int]
    var bedtime: Int
    /// The day ends no later than this: the schedule's bedtime, or earlier
    /// for yesterday's carry-over or an evening's early bedtime.
    var latestBedtime: Int
    /// A bedtime the re-plan moves earlier stays at or after this.
    let floorBedtime: Int
    /// The next window's length when a rule fixed it (after a short nap, or
    /// "Put down now").
    var fixedFirst: Int?
    /// "Put down now" keeps the next nap: a short day drops later ones first.
    var keepFirst = false
    /// How many of the last naps are added bridge naps, each the short-nap
    /// length and outside the day's sleep target.
    var bridges = 0
    /// After a short last nap: the window before a bridge nap, if one is added.
    var shortBeforeBridge: Int?

    /// Where the day as planned now ends.
    var end: Int { anchor + windows.reduce(0, +) + naps.reduce(0, +) }

    /// The day ends at `bedtime` with no nap left: one window from the anchor.
    mutating func endDay(at bedtime: Int) {
        naps = []
        windows = [bedtime - anchor]
        bridges = 0
        fixedFirst = nil
        keepFirst = false
        latestBedtime = bedtime
        self.bedtime = bedtime
    }

    /// The next nap is over (or is expected to end) at `end`. As planned: the
    /// next window takes the few minutes so every later nap and bedtime keep
    /// their times, while the window fits. `false` when the rest of the day
    /// is still to be re-planned.
    mutating func consumeNext(endingAt end: Int, asPlanned: Bool) -> Bool {
        let keepingTimes = bedtime - end - naps.dropFirst().reduce(0, +) - windows.dropFirst(2).reduce(0, +)
        if !naps.isEmpty {
            naps.removeFirst()
            windows.removeFirst()
        }
        bridges = min(bridges, naps.count)
        anchor = end
        fixedFirst = nil
        keepFirst = false
        shortBeforeBridge = nil
        guard asPlanned, !windows.isEmpty,
              (row.shortestWindow...row.windowCap).contains(keepingTimes) else { return false }
        windows[0] = keepingTimes
        return true
    }

    /// After a short nap the next window shrinks and the next nap takes the
    /// missed sleep, up to the age's longest nap or its own plan if longer.
    mutating func afterShortNap(missingMinutes: Int) {
        let shrunk = Int((SleepDayRules.shortNapWindowFactor * Double(windows[0])).rounded())
        // A short last nap leaves the last window to the cap; the short window
        // applies only if the re-plan adds a nap after it.
        guard !naps.isEmpty else { shortBeforeBridge = min(row.shortestWindow, shrunk); return }
        fixedFirst = min(row.shortestWindow, shrunk)
        naps[0] = min(max(row.longestNap, naps[0]), naps[0] + missingMinutes)
    }

    mutating func putDown(at minutes: Int) {
        fixedFirst = minutes - anchor
        keepFirst = true
    }

    /// Fits the naps and windows still to come between the anchor and the
    /// day's latest bedtime, the naps aiming at the sleep left. When the time
    /// is short the naps shrink toward the short nap, then the last nap that
    /// may go is dropped. When a window would pass the cap, bedtime moves
    /// earlier within its limits, then a bridge nap is added if the day has
    /// room for it. Bedtime is never later than the day's latest.
    mutating func replan(sleepLeft: Int) {
        let sleep = sleepLeft
        var keep = 0
        var beforeBridge: (naps: [Int], windows: [Int], bridges: Int)?
        var bridgeFits = true
        while true {
            if naps.isEmpty { fixedFirst = nil }
            let fixed = fixedFirst ?? 0
            let free = windows.count - (fixedFirst == nil ? 0 : 1)
            let least = fixed + free * row.shortestWindow
            let most = fixed + free * row.windowCap
            let room = latestBedtime - anchor
            // Bridge naps keep the short-nap length; the others share the sleep.
            let added = Array(repeating: row.shortNap, count: bridges)
            func shared(_ total: Int) -> [Int] {
                Self.fill(Array(naps.dropLast(bridges)), total: total, low: row.shortNap, high: row.longestNap) + added
            }
            var lengths = shared(sleep)
            var end = latestBedtime

            if room - lengths.reduce(0, +) < least {
                let shortest = naps.reduce(0) { $0 + min(row.shortNap, $1) }
                if room - shortest >= least {
                    lengths = shared(room - least - bridges * row.shortNap)
                } else if let saved = beforeBridge {
                    // The bridge does not fit either: back to the day without it.
                    (naps, windows, bridges) = saved
                    beforeBridge = nil
                    bridgeFits = false
                    keep = 0
                    continue
                } else if let last = naps.indices.last, last >= keep, !(keepFirst && last == 0) {
                    if last >= naps.count - bridges { bridges -= 1 }
                    naps.remove(at: last)
                    windows.remove(at: last + 1)
                    continue
                } else {
                    lengths = shared(shortest - bridges * row.shortNap)
                }
            } else if room - lengths.reduce(0, +) > most {
                end = max(min(floorBedtime, latestBedtime), anchor + lengths.reduce(0, +) + most)
                if end - anchor - lengths.reduce(0, +) > most, bridgeFits,
                   naps.count - (beforeBridge?.naps.count ?? naps.count) < SleepDayRules.maximumAddedNaps {
                    if beforeBridge == nil { beforeBridge = (naps, windows, bridges) }
                    if naps.isEmpty, let short = shortBeforeBridge { fixedFirst = short }
                    naps.append(row.shortNap)
                    windows.append(windows[windows.count - 1])
                    bridges += 1
                    keep = naps.count
                    continue
                }
            }
            naps = lengths
            let napSum = lengths.reduce(0, +)
            let rest = Array(windows.dropFirst(fixedFirst == nil ? 0 : 1))
            let restLengths = Self.shift(rest, total: max(0, end - anchor - napSum - fixed),
                                         low: row.shortestWindow, high: row.windowCap)
            windows = (fixedFirst.map { [$0] } ?? []) + restLengths
            bedtime = anchor + windows.reduce(0, +) + napSum
            return
        }
    }

    /// The naps scaled by one factor to `total`, each kept inside
    /// [low, high] (or its own length when that is outside); unchanged when
    /// they already sum to it.
    static func fill(_ lengths: [Int], total: Int, low: Int, high: Int) -> [Int] {
        guard !lengths.isEmpty, lengths.reduce(0, +) != total else { return lengths }
        let low = Double(min(low, lengths.min()!)), high = Double(max(high, lengths.max()!))
        func scaled(_ factor: Double) -> [Double] { lengths.map { min(max(Double($0) * factor, low), high) } }
        var lower = 0.0, upper = high / Double(max(1, lengths.min()!)) + 1
        for _ in 0..<100 {
            let mid = (lower + upper) / 2
            if scaled(mid).reduce(0, +) < Double(total) { lower = mid } else { upper = mid }
        }
        let values = scaled(upper)
        return SleepBasePlan.apportion(values, total: Int(values.reduce(0, +).rounded()))
    }

    /// The windows moved by one even shift to `total`, each kept inside
    /// [low, high] while the total allows; unchanged when they already sum to it.
    static func shift(_ lengths: [Int], total: Int, low: Int, high: Int) -> [Int] {
        guard !lengths.isEmpty, lengths.reduce(0, +) != total else { return lengths }
        let n = lengths.count
        let low = Double(total < n * low ? 0 : low)
        let high = total > n * high ? Double.greatestFiniteMagnitude : Double(high)
        func shifted(_ delta: Double) -> [Double] { lengths.map { min(max(Double($0) + delta, low), high) } }
        var lower = -Double(lengths.max()! + 1), upper = Double(total + 1)
        for _ in 0..<100 {
            let mid = (lower + upper) / 2
            if shifted(mid).reduce(0, +) < Double(total) { lower = mid } else { upper = mid }
        }
        return SleepBasePlan.apportion(shifted(upper), total: total)
    }
}
