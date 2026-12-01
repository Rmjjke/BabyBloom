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
/// still to come are re-planned so that no window is above the age's cap
/// (unless bedtime is already at its earliest and no bridge nap fits) and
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
        let scheduleBedtime = schedule.bedtimeMinutes
        let base = morningPlan(row: row, schedule: schedule, wakeMinutes: wake)
        let naps = facts.naps.sorted { $0.start < $1.start }

        guard let row, !base.isNightOnly else {
            let done = naps.compactMap { nap in
                nap.end.map { Nap(start: nap.start, end: $0, plannedMinutes: nil, state: .done(.unplanned)) }
            }
            return SleepDayPlan(wakeMinutes: wake, bedtimeMinutes: scheduleBedtime,
                                scheduleBedtimeMinutes: scheduleBedtime, windows: [], naps: done, base: base,
                                daySleepTargetMinutes: 0, lastRealSleepEndMinutes: done.last?.end ?? wake,
                                overdueMinutes: nil, overByMinutes: nil, seemsNotLogged: false, changes: [])
        }

        var day = Replan(row: row, anchor: wake, windows: base.windows.map(\.minutes),
                         naps: base.naps.map(\.minutes), bedtime: scheduleBedtime, scheduleBedtime: scheduleBedtime)
        let target = base.daySleepMinutes
        // A wake far from the schedule's can leave the morning's layout over
        // the cap or under the shortest; the same limits hold before any nap.
        // The schedule's own morning stays as the parent set it.
        if wake != schedule.wakeMinutes { day.replan(sleepLeft: target) }
        var slept = 0
        var lived: [Nap] = []
        var livedWindows: [SleepBasePlan.Slot] = []
        var changes = Set<Change>()
        var lastEnd = wake
        var running: Nap?
        var overBy: Int?

        for fact in naps {
            let planned = day.naps.first
            livedWindows.append(SleepBasePlan.Slot(start: day.anchor, end: max(day.anchor, fact.start)))
            guard let end = fact.end else {
                // A running nap holds its planned length until it passes it;
                // the rest of the day is laid out from its expected end.
                let length = planned ?? row.shortNap
                let expected = max(fact.start + length, now)
                if let planned, now > fact.start + planned { overBy = now - fact.start - planned }
                running = Nap(start: fact.start, end: expected, plannedMinutes: planned, state: .running)
                slept += expected - fact.start
                day.consumeNext(endingAt: expected)
                day.replan(sleepLeft: target - slept)
                break
            }
            let actual = end - fact.start
            let outcome = outcome(actual: actual, planned: planned, row: row)
            lived.append(Nap(start: fact.start, end: end, plannedMinutes: planned, state: .done(outcome)))
            // A nap done as planned keeps the rest of the day as it was.
            slept += outcome == .fulfilled ? planned ?? actual : actual
            lastEnd = end
            let laterTimes = day.bedtime - end - day.naps.dropFirst().reduce(0, +) - day.windows.dropFirst(2).reduce(0, +)
            day.consumeNext(endingAt: end)
            // Done as planned: the next window takes the few minutes so every
            // later nap and bedtime keep their times, while the window fits.
            if outcome == .fulfilled, !day.windows.isEmpty,
               (row.shortestWindow...row.windowCap).contains(laterTimes) {
                day.windows[0] = laterTimes
                continue
            }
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

        var overdue: Int?
        if running == nil, !day.naps.isEmpty {
            if let putDown = facts.putDownMinutes, putDown >= day.anchor {
                day.putDown(at: putDown)
                day.replan(sleepLeft: target - slept)
            } else if day.anchor + day.windows[0] < now {
                overdue = now - day.anchor - day.windows[0]
            }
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

        let notLoggedAfter = max(SleepDayRules.notLoggedMinimumMinutes,
                                 Int((SleepDayRules.notLoggedCapFactor * Double(row.windowCap)).rounded()))
        return SleepDayPlan(wakeMinutes: wake, bedtimeMinutes: bedtime, scheduleBedtimeMinutes: scheduleBedtime,
                            windows: windows, naps: allNaps, base: base, daySleepTargetMinutes: target,
                            lastRealSleepEndMinutes: lastEnd, overdueMinutes: overdue, overByMinutes: overBy,
                            seemsNotLogged: running == nil && now - lastEnd >= notLoggedAfter, changes: changes)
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
    let scheduleBedtime: Int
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

    /// The next nap is over (or is expected to end) at `end`.
    mutating func consumeNext(endingAt end: Int) {
        if !naps.isEmpty {
            naps.removeFirst()
            windows.removeFirst()
        }
        bridges = min(bridges, naps.count)
        anchor = end
        fixedFirst = nil
        keepFirst = false
        shortBeforeBridge = nil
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
    /// schedule's bedtime, the naps aiming at the sleep left. When the time
    /// is short the naps shrink toward the short nap, then the last nap that
    /// may go is dropped. When a window would pass the cap, bedtime moves
    /// earlier within its limits, then a bridge nap is added if the day has
    /// room for it. Bedtime is never later than the schedule's.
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
            let room = scheduleBedtime - anchor
            // Bridge naps keep the short-nap length; the others share the sleep.
            let added = Array(repeating: row.shortNap, count: bridges)
            func shared(_ total: Int) -> [Int] {
                Self.fill(Array(naps.dropLast(bridges)), total: total, low: row.shortNap, high: row.longestNap) + added
            }
            var lengths = shared(sleep)
            var end = scheduleBedtime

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
                let floor = min(scheduleBedtime, max(scheduleBedtime - SleepDayRules.earlyBedtimeLimitMinutes,
                                                     SleepDayRules.earliestBedtimeMinutes))
                end = max(floor, anchor + lengths.reduce(0, +) + most)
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
