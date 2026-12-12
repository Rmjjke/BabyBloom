import Foundation

/// What the Home card says now: exactly one state, found by a fixed check
/// order (the first that holds wins), and the time line under it.
///
/// Pure: today's records as `SleepToday` reads them, the day's plan and the
/// schedule. The states that read the plan come last, so a running sleep, a
/// night still going or a record that cannot carry a plan never shows a
/// planned time.
struct SleepCard: Equatable, Sendable {
    /// In check order.
    enum State: String, CaseIterable, Sendable {
        /// A sleep runs that the night joined after a waking, begun at or after
        /// the night's morning edge: the night is being topped up.
        case toppingUp
        case sleepRunning
        /// Nothing is logged at all.
        case empty
        /// The night is not over: a waking before its morning edge.
        case nightWaking
        /// The night ended at or after the morning edge, before the schedule's wake.
        case earlyMorning
        /// No night on today and nothing logged since the morning edge.
        case nightNotLogged
        /// The night was logged as a nap and nothing has followed it.
        case dayNotStarted
        /// Past the table, or the parent chose no naps: only the night is planned.
        case nightOnly
        case seemsNotLogged
        /// The first logged day: the plan runs on the age's usual windows.
        case gettingAcquainted
        /// The next nap is overdue, or bedtime has passed.
        case timeToSleep
        case justWoke
        case soon
        case nextSleep
    }

    enum Line: Equatable, Sendable {
        /// "In ≈ N min", N on the 5-minute mark.
        case inMinutes(Int)
        /// Under 5 minutes left.
        case soon
        /// Past the plan by N minutes, from 5 on.
        case pastPlan(Int)
    }

    /// A sleep that ended less than this many minutes ago has just ended.
    static let justWokeMinutes = 4
    /// "Soon" starts at this share of the window before the next sleep, and
    /// never more than `soonMostMinutes` before it.
    static let soonShare = 0.2
    static let soonMostMinutes = 30

    let state: State
    let line: Line?
    /// The plan's next sleep; `nil` while a nap runs.
    let next: SleepDayPlan.NextSleep?
    /// The age's row is practice, not consensus: the screens use the softer texts.
    let weakEvidence: Bool

    /// "Put down now" is offered with the "past the plan" line of an overdue
    /// nap that still fits: sooner it would move the day by minutes, too late
    /// it would leave less than the shortest window before bedtime, and with
    /// only bedtime left there is nothing to re-plan. The softer texts do not
    /// show that line; the button does not depend on them.
    let offersPutDown: Bool

    /// - Parameter keptAsNap: the sleep past midnight the parent kept as a nap today.
    static func read(today: SleepToday, plan: SleepDayPlan, row: SleepUsualRow?, schedule: SleepSchedule,
                     keptAsNap: UUID? = nil) -> SleepCard {
        let now = today.nowMinutes
        func card(_ state: State, _ line: Line? = nil) -> SleepCard {
            var offersPutDown = false
            if state == .timeToSleep, case .nap(_, true)? = plan.nextSleep, case .pastPlan? = line {
                offersPutDown = plan.napStillFits
            }
            return SleepCard(state: state, line: line, next: plan.nextSleep,
                             weakEvidence: row?.weakEvidence ?? false, offersPutDown: offersPutDown)
        }
        if case .night(_, true)? = today.running { return card(.toppingUp) }
        if today.running != nil { return card(.sleepRunning) }
        if today.facts.history == .noRecord {
            // Only how late the plan is: the empty card names no amount, but
            // a planned time already passed is labelled as the plan's.
            let line = planState(plan: plan, now: now).1
            if case .pastPlan? = line { return card(.empty, line) }
            return card(.empty)
        }
        if today.isNightWaking { return card(.nightWaking) }
        if today.nightEndedLast, now >= today.edgeMinutes, now < schedule.wakeMinutes { return card(.earlyMorning) }
        if !today.hasNightToday {
            if !today.napCrossedIntoToday, !today.startedSinceEdge { return card(.nightNotLogged) }
            if today.nightLoggedAsNap, today.lastFinished?.id != keptAsNap { return card(.dayNotStarted) }
        }
        if row == nil || plan.base.isNightOnly { return card(.nightOnly) }
        if plan.seemsNotLogged { return card(.seemsNotLogged) }
        let (state, line) = planState(plan: plan, now: now)
        // The first day keeps the time line of the state it would be in.
        return card(today.facts.history == .firstDay ? .gettingAcquainted : state, line)
    }

    /// The states that read the plan's next sleep, with their line.
    static func planState(plan: SleepDayPlan, now: Int) -> (State, Line?) {
        let start: Int
        switch plan.nextSleep {
        case .nap(_, true)?:
            return (.timeToSleep, plan.overdueMinutes.flatMap(SleepPlanRounding.pastPlan).map(Line.pastPlan))
        case .nap(let at, false)?:
            start = at
        case .night(let bedtime)?:
            if now > bedtime { return (.timeToSleep, SleepPlanRounding.pastPlan(now - bedtime).map(Line.pastPlan)) }
            start = bedtime
        case nil:
            return (.nextSleep, nil)
        }
        let left = start - now
        let line: Line? = SleepPlanRounding.timeLeft(left).map {
            switch $0 {
            case .soon: return .soon
            case .minutes(let n): return .inMinutes(n)
            }
        }
        if (0..<justWokeMinutes).contains(now - plan.lastRealSleepEndMinutes) { return (.justWoke, line) }
        let window = windowMinutes(before: start, plan: plan)
        if left >= 0, Double(left) <= min(soonShare * Double(window), Double(soonMostMinutes)) {
            // "Soon" says no number under 5 minutes: the state itself says it.
            return (.soon, left >= SleepPlanRounding.stepMinutes ? line : nil)
        }
        return (.nextSleep, line)
    }

    /// The planned window before `start`; a start the plan does not reach by
    /// a window counts from the last sleep.
    static func windowMinutes(before start: Int, plan: SleepDayPlan) -> Int {
        plan.windows.last { $0.end == start }?.minutes ?? start - plan.lastRealSleepEndMinutes
    }
}
