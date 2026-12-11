import Foundation

/// The one hint the card may carry: why the plan moved, or what to watch.
/// The first that holds wins; the parent can dismiss a kind for the day or
/// for good, and the schedule's switch turns them all off.
enum SleepHint: Equatable, Sendable {
    /// Bedtime earlier for today's day sleep (applied, or offered only).
    case earlyBedtime(SleepDayPlan.EarlyBedtime)
    /// Yesterday's missing day sleep moves bedtime earlier.
    case carryOver(minutes: Int, bedtimeMinutes: Int)
    /// Awake longer than the age's cap.
    case awakeLong(minutes: Int)
    /// The parent's nap count does not fit the schedule's day.
    case napCountMisfit
    /// A short night: the day plans more sleep.
    case shortNight(addedMinutes: Int)
    /// `nextEarlierAndLonger`: against the plan had the short nap gone as
    /// planned; `false` where only the rest of the day moved.
    case shortNap(nextEarlierAndLonger: Bool)
    case napAdded
    case napRemoved
    /// A nap past its plan; `napsLeft` false is the long sleep with no nap after it.
    case sleepingLonger(overByMinutes: Int, napsLeft: Bool)
    /// Today's bedtime well before the schedule's.
    case bedtimeMoved(bedtimeMinutes: Int)
    // The week's hints, read from the history: after the eight of the day.
    /// Most of the last full days had fewer naps than the plan.
    case fewerNaps(SleepNapTransition.Offer)
    /// The week's bedtimes stand away from the schedule's.
    case weekBedtime(SleepWeekShift.BedtimeShift)
    /// The week's wakes moved (with an offer) or scattered (a note only).
    case weekWake(SleepWeekShift.WakeReading)
    /// A bedtime that would give the age's night.
    case bedtimeAdvice(SleepWeekShift.BedtimeAdvice)

    /// What a dismissal names: one kind covers the texts of one hint.
    enum Kind: String, CaseIterable, Sendable {
        case earlyBedtime, awakeLong, napCountMisfit, shortNight, shortNap, napCountChanged, sleepingLonger,
             bedtimeMoved
        case fewerNaps, weekBedtime, weekWake, bedtimeAdvice

        /// The four read from the week's history.
        static let ofTheWeek: [Kind] = [.fewerNaps, .weekBedtime, .weekWake, .bedtimeAdvice]

        var isOfTheWeek: Bool { Self.ofTheWeek.contains(self) }
    }

    var kind: Kind {
        switch self {
        case .earlyBedtime, .carryOver: return .earlyBedtime
        case .awakeLong: return .awakeLong
        case .napCountMisfit: return .napCountMisfit
        case .shortNight: return .shortNight
        case .shortNap: return .shortNap
        case .napAdded, .napRemoved: return .napCountChanged
        case .sleepingLonger: return .sleepingLonger
        case .bedtimeMoved: return .bedtimeMoved
        case .fewerNaps: return .fewerNaps
        case .weekBedtime: return .weekBedtime
        case .weekWake: return .weekWake
        case .bedtimeAdvice: return .bedtimeAdvice
        }
    }

    /// A hint with a threshold shows past `show` and goes only at or under
    /// `clear`, so a value that wobbles around one line does not flicker.
    static let sleepingLongerShow = 60, sleepingLongerClear = 45
    static let bedtimeMovedShow = 30, bedtimeMovedClear = 20

    /// The card states a hint may sit under: a plan to read, or a nap running.
    static func allowed(in state: SleepCard.State, running: SleepToday.Running?) -> Bool {
        switch state {
        case .earlyMorning, .timeToSleep, .justWoke, .soon, .nextSleep, .gettingAcquainted: return true
        case .sleepRunning: if case .nap? = running { return true } else { return false }
        case .toppingUp, .empty, .nightWaking, .nightNotLogged, .dayNotStarted, .nightOnly, .seemsNotLogged:
            return false
        }
    }

    static func latched(_ value: Int?, show: Int, clear: Int, wasShown: Bool) -> Bool {
        guard let value else { return false }
        return value > (wasShown ? clear : show)
    }

    /// - Parameters:
    ///   - dismissed: the kinds the parent dismissed for today or for good.
    ///   - memory: the threshold hints' sides, kept for the day; updated
    ///     whether or not a hint shows, so the side follows the value even
    ///     while another notice is on screen.
    ///   - week: what the week's hints read; nil in the table's mode.
    static func read(state: SleepCard.State, today: SleepToday, plan: SleepDayPlan, row: SleepUsualRow?,
                     schedule: SleepSchedule, fit: SleepFit?, dismissed: Set<Kind>,
                     memory: inout SleepCardMemory, week: SleepWeekInput? = nil) -> SleepHint? {
        let overBy = plan.overByMinutes
        memory.sleepingLonger = latched(overBy, show: sleepingLongerShow, clear: sleepingLongerClear,
                                        wasShown: memory.sleepingLonger)
        let movedBy = plan.scheduleBedtimeMinutes - plan.bedtimeMinutes
        memory.bedtimeMoved = latched(movedBy, show: bedtimeMovedShow, clear: bedtimeMovedClear,
                                      wasShown: memory.bedtimeMoved)

        // A day the plan cannot read (no row, an abandoned record, no naps)
        // has no reason to give.
        guard let row, schedule.hintsOn, !plan.abandoned, !plan.base.isNightOnly,
              allowed(in: state, running: today.running) else { return nil }
        let now = today.nowMinutes
        let napsLeft = plan.naps.contains { $0.state == .planned || $0.state == .overdue }
        let (longer, moved) = (memory.sleepingLonger, memory.bedtimeMoved)

        let candidates: [() -> SleepHint?] = [
            {
                if let early = plan.earlyBedtime { return .earlyBedtime(early) }
                return plan.carryOverMinutes > 0
                    ? .carryOver(minutes: plan.carryOverMinutes, bedtimeMinutes: plan.bedtimeMinutes) : nil
            },
            {
                let awake = now - plan.lastRealSleepEndMinutes
                return today.running == nil && awake > row.windowCap ? .awakeLong(minutes: awake) : nil
            },
            {
                schedule.napCount != nil && !SleepBasePlan.make(row: row, schedule: schedule).napCountFits
                    ? .napCountMisfit : nil
            },
            {
                // The hint names the rounded number: 1 or 2 minutes would read "0".
                SleepPlanRounding.rounded(plan.addedDaySleepMinutes) > 0
                    ? .shortNight(addedMinutes: plan.addedDaySleepMinutes) : nil
            },
            {
                plan.changes.contains(.shortNap)
                    ? .shortNap(nextEarlierAndLonger: nextIsEarlierAndLonger(today: today, plan: plan, row: row,
                                                                             schedule: schedule, fit: fit)) : nil
            },
            {
                if plan.changes.contains(.napAdded) { return .napAdded }
                return plan.changes.contains(.napRemoved) ? .napRemoved : nil
            },
            {
                guard longer, let overBy else { return nil }
                return .sleepingLonger(overByMinutes: overBy, napsLeft: napsLeft)
            },
            { moved ? .bedtimeMoved(bedtimeMinutes: plan.bedtimeMinutes) : nil },
        ]
        var dayIsCalm = true
        for candidate in candidates {
            guard let hint = candidate() else { continue }
            if !dismissed.contains(hint.kind) { return hint }
            dayIsCalm = false
        }
        // The week's hints wait for a calm moment: one of the eight that
        // holds keeps them away even when the parent dismissed it, so a day
        // that moved is never answered with advice about the week.
        guard dayIsCalm, let week else { return nil }
        for candidate in week.hints(plan: plan, row: row, schedule: schedule, fit: fit) {
            if let hint = candidate(), !dismissed.contains(hint.kind) { return hint }
        }
        return nil
    }

    /// Whether the short nap just logged made the next one both earlier and
    /// longer, as the plan shows them. Read against the same day with that nap
    /// as long as planned: the morning's plan may have moved before it.
    private static func nextIsEarlierAndLonger(today: SleepToday, plan: SleepDayPlan, row: SleepUsualRow,
                                               schedule: SleepSchedule, fit: SleepFit?) -> Bool {
        var facts = today.facts
        facts.naps.sort { $0.start < $1.start }
        guard let last = facts.naps.last, last.end != nil,
              let logged = plan.naps.last(where: { $0.start == last.start }),
              logged.state == .done(.short), let planned = logged.plannedMinutes,
              let next = plan.naps.first(where: { $0.state == .planned || $0.state == .overdue }) else { return false }
        let end = last.start + planned
        facts.naps[facts.naps.count - 1] = .init(start: last.start, end: end)
        facts.putDownMinutes = nil
        // At that nap's end, so nothing is overdue yet.
        let asPlanned = SleepDayPlan.make(row: row, schedule: schedule, fit: fit, facts: facts, now: end)
        guard let usual = asPlanned.naps.first(where: { $0.state == .planned }) else { return false }
        return SleepPlanRounding.rounded(next.start) < SleepPlanRounding.rounded(usual.start)
            && SleepPlanRounding.rounded(next.minutes) > SleepPlanRounding.rounded(usual.minutes)
    }
}

/// What the card remembers through the day: the sides of the threshold
/// hints and the accuracy notice's close. Kept on the phone per day, so Home
/// and the widget read the same side, and a new day starts clean.
struct SleepCardMemory: Codable, Equatable, Sendable {
    var sleepingLonger = false
    var bedtimeMoved = false
    /// The parent closed "Add the sleeps you missed", or a sleep was added
    /// after it became due.
    var accuracyClosed = false
    /// How many sleeps had ended that day when that notice was last due.
    var accuracySleepCount: Int?
    /// The sleep past midnight the parent kept as a nap: the card no longer
    /// reads it as a night logged as a nap.
    var keptAsNap: UUID?
}
