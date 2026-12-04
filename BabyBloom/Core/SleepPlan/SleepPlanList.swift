import Foundation

/// What the day-plan screen lists at one moment: the card's state on top,
/// what is still planned, what is done, and the notes above them.
///
/// Pure, and read from the same `SleepNow` as the Home card, so the screen
/// and the card cannot disagree: the screen takes these values as they are.
/// Times are minutes from today's midnight, except the summary's own.
struct SleepPlanList: Equatable, Sendable {
    /// The section above Next.
    enum Top: Equatable, Sendable {
        /// States "sleep running" and "topping up": the sleep on the timer.
        case asleep(night: Bool, startMinutes: Int)
        /// Something to settle: the card's title, line and rows, no time.
        case settle
        /// The next sleep is due; `plannedMinutes` is a nap's planned length.
        case timeToSleep(SleepDayPlan.NextSleep, plannedMinutes: Int?)
        /// Awake with a plan: the stretch under way and its planned length.
        case awake(wokeUp: Date?, plannedAwakeMinutes: Int?)
        /// The first logged day.
        case firstDay(wokeUp: Date?)
    }

    enum Entry: Equatable, Sendable {
        /// A stretch awake; `planned` is the plan's, else lived.
        case awake(minutes: Int, planned: Bool)
        /// `end` nil: a start the state forecasts alone.
        case nap(start: Int, end: Int?, planned: Bool)
        /// The plan's bedtime; `inSchedule` is the schedule's, shown under it
        /// when an applied early bedtime moved it.
        case night(bedtime: Int, inSchedule: Int?)

        var isPlanned: Bool {
            switch self {
            case .awake(_, let planned), .nap(_, _, let planned): return planned
            case .night: return true
            }
        }
    }

    enum Note: Equatable, Sendable {
        /// Nothing is logged: the card's line, with its action.
        case logWake
        /// Only the night is planned: the card's line.
        case nightOnly
        /// The plain plan stands because sleeps seem missing.
        case missing
        /// The age's row is weak evidence and a planned time is shown.
        case soft
    }

    /// The day's sleep against the age's usual range, for the rows the
    /// parent can turn on. The plan decides the result; the screen compares
    /// nothing.
    struct Balance: Equatable, Sendable {
        enum Result: Equatable, Sendable { case above, below, within }

        /// The logged day sleep so far; the ended day's once its night has begun.
        let daySleepMinutes: Int
        let usual: ClosedRange<Int>
        /// nil until the night sleep has begun: before it the total still
        /// grows, and "below" would hold every morning.
        let result: Result?
        /// The age's row is weak evidence: one softer sentence in place of the result.
        let soft: Bool
    }

    let state: SleepCard.State
    let top: Top?
    let next: [Entry]
    let done: [Entry]
    let notes: [Note]
    let summary: SleepDaySummary?
    /// nil where the total is incomplete or there is nothing to read it against.
    let balance: Balance?

    /// The states whose top section is the card's own words and no time.
    static let settleStates: Set<SleepCard.State> = [
        .nightWaking, .earlyMorning, .seemsNotLogged, .dayNotStarted, .nightNotLogged,
    ]

    init(_ now: SleepNow, summary: SleepDaySummary?) {
        let (today, plan, card) = (now.today, now.plan, now.card)
        state = card.state
        self.summary = summary
        let timeline = Self.timeline(plan)
        let nightOnly = plan.base.isNightOnly
        let night = Entry.night(bedtime: plan.bedtimeMinutes, inSchedule: Self.inSchedule(plan))
        let nextIndex = card.next.flatMap { Self.index(of: $0, in: timeline) }

        switch card.state {
        case .sleepRunning, .toppingUp:
            let start = today.running?.startMinutes ?? today.nowMinutes
            if case .night? = today.running {
                top = .asleep(night: true, startMinutes: start)
                next = []
            } else {
                top = .asleep(night: false, startMinutes: start)
                // What comes after the running nap, from the stretch after it.
                let running = timeline.firstIndex { if case .nap(_, _, .running) = $0 { return true }; return false }
                next = nightOnly ? [night] : running.map { Self.entries(timeline[($0 + 1)...], night) } ?? [night]
            }
        case .nightWaking, .earlyMorning, .seemsNotLogged, .dayNotStarted, .nightNotLogged:
            top = .settle
            next = []
        case .timeToSleep:
            top = card.next.map { .timeToSleep($0, plannedMinutes: nextIndex.flatMap { Self.napLength(timeline, $0) }) }
            // The sleeps after the one due; none after the night.
            if case .nap? = card.next, let index = nextIndex {
                next = Self.entries(timeline[(index + 1)...], night)
            } else {
                next = []
            }
        case .justWoke, .soon, .nextSleep:
            let window = card.next.map { next -> Int in
                switch next {
                case .nap(let start, _), .night(let start): return SleepCard.windowMinutes(before: start, plan: plan)
                }
            }
            // An abandoned day keeps the plain plan, whose window starts at a
            // planned sleep, not at the logged wake shown above it.
            top = .awake(wokeUp: today.lastFinished?.end, plannedAwakeMinutes: plan.abandoned ? nil : window)
            next = nextIndex.map { Self.entries(timeline[$0...], night) } ?? [night]
        case .gettingAcquainted:
            top = .firstDay(wokeUp: today.lastFinished?.end)
            switch card.next {
            case .nap(let start, _)?: next = [.nap(start: start, end: nil, planned: true)]
            case .night?: next = [night]
            case nil: next = []
            }
        case .empty:
            top = nil
            // Only what is still ahead: a stretch already begun has no wake to count from.
            let ahead = timeline.firstIndex { $0.start >= today.nowMinutes }
            next = ahead.map { Self.entries(timeline[$0...], night) } ?? [night]
        case .nightOnly:
            top = nil
            next = [night]
        }

        // A summary means the night has begun: the day it lists is the one that ended.
        if let summary {
            done = Self.done(wake: summary.wakeMinutes, naps: summary.naps, nightStart: summary.nightStartMinutes,
                             stretches: !nightOnly && !summary.abandoned)
        } else {
            done = Self.done(wake: today.facts.wakeMinutes, naps: today.facts.naps, nightStart: nil,
                             stretches: !nightOnly && !plan.abandoned)
        }

        var notes: [Note] = []
        switch card.state {
        case .empty: notes.append(.logWake)
        case .nightOnly: notes.append(.nightOnly)
        default:
            // Kept after Home's notice is closed, until a sleep is added since
            // it came, the night begins or the day ends.
            let added = now.memory.accuracySleepCount.map { today.endedTodayCount > $0 } ?? false
            if plan.abandoned, summary == nil, !added, !Self.missingHiddenIn.contains(card.state) {
                notes.append(.missing)
            }
        }
        let topIsPlanned: Bool
        switch top {
        case .timeToSleep?, .awake(_, _?)?: topIsPlanned = true
        case .asleep?: topIsPlanned = now.figures.asleep != nil
        default: topIsPlanned = false
        }
        if card.weakEvidence, topIsPlanned || next.contains(where: \.isPlanned) { notes.append(.soft) }
        self.notes = notes
        balance = Self.balance(now, summary: summary)
    }

    /// The states without a balance: a sleep may be missing, the record is
    /// too short to read, or no naps are planned.
    static let balanceHiddenIn: Set<SleepCard.State> = [
        .seemsNotLogged, .gettingAcquainted, .empty, .dayNotStarted, .nightNotLogged, .nightOnly,
    ]

    /// Once the night has begun, the ended day as the summary counts it, so
    /// the two rows of "Day sleep" on the screen agree; before that, today's
    /// naps so far, a running one to now. An abandoned day has gaps that may
    /// hold a sleep nobody logged.
    private static func balance(_ now: SleepNow, summary: SleepDaySummary?) -> Balance? {
        guard let usual = now.usualDaySleep, !balanceHiddenIn.contains(now.card.state) else { return nil }
        let soft = now.card.weakEvidence
        // The card's state alone misses a running sleep: on the first day or
        // a day with no naps it reads "asleep", yet the total means nothing.
        if let summary {
            guard !summary.abandoned, !summary.firstDay, !summary.nightOnly else { return nil }
            let slept = summary.daySleepMinutes
            let result: Balance.Result = slept > usual.upperBound ? .above
                : slept < usual.lowerBound ? .below : .within
            return Balance(daySleepMinutes: slept, usual: usual, result: result, soft: soft)
        }
        let today = now.today
        guard !now.plan.abandoned, !now.plan.base.isNightOnly, today.facts.history != .firstDay else { return nil }
        let slept = today.facts.naps.reduce(0) { $0 + max(0, ($1.end ?? today.nowMinutes) - $1.start) }
        return Balance(daySleepMinutes: slept, usual: usual, result: nil, soft: soft)
    }

    /// The states where the note about missing sleeps is not shown: their own
    /// line already asks for the sleep.
    static let missingHiddenIn: Set<SleepCard.State> = [.seemsNotLogged, .empty, .nightNotLogged]

    // MARK: The plan's timeline

    private enum Slot {
        case awake(SleepBasePlan.Slot, planned: Bool)
        case nap(start: Int, end: Int, SleepDayPlan.NapState)

        var start: Int {
            switch self {
            case .awake(let slot, _): return slot.start
            case .nap(let start, _, _): return start
            }
        }
    }

    /// The plan's day before its night, in order: each window, then the nap
    /// it leads to. The windows before every logged or running nap are lived.
    private static func timeline(_ plan: SleepDayPlan) -> [Slot] {
        let lived = plan.abandoned ? 0 : plan.naps.filter {
            if case .planned = $0.state { return false }
            if case .overdue = $0.state { return false }
            return true
        }.count
        var slots: [Slot] = []
        for (i, window) in plan.windows.enumerated() {
            slots.append(.awake(window, planned: i >= lived))
            if plan.naps.indices.contains(i) {
                let nap = plan.naps[i]
                slots.append(.nap(start: nap.start, end: nap.end, nap.state))
            }
        }
        return slots
    }

    /// Where the card's next sleep is: a nap the plan has not begun, or the
    /// night after the last slot.
    private static func index(of next: SleepDayPlan.NextSleep, in timeline: [Slot]) -> Int? {
        switch next {
        case .nap(let start, _):
            return timeline.firstIndex {
                if case .nap(start, _, let state) = $0, state == .planned || state == .overdue { return true }
                return false
            }
        case .night:
            return timeline.count
        }
    }

    private static func napLength(_ timeline: [Slot], _ index: Int) -> Int? {
        guard timeline.indices.contains(index), case .nap(let start, let end, _) = timeline[index] else { return nil }
        return end - start
    }

    /// The planned slots in `slots`, then the night.
    private static func entries(_ slots: ArraySlice<Slot>, _ night: Entry) -> [Entry] {
        slots.compactMap { slot -> Entry? in
            switch slot {
            case .awake(let window, true): return .awake(minutes: window.minutes, planned: true)
            case .nap(let start, let end, .planned), .nap(let start, let end, .overdue):
                return .nap(start: start, end: end, planned: true)
            case .awake, .nap: return nil
            }
        } + [night]
    }

    /// The schedule's bedtime under the plan's, when an applied early bedtime
    /// has moved it by more than rounding hides.
    private static func inSchedule(_ plan: SleepDayPlan) -> Int? {
        guard plan.earlyBedtime?.applied == true,
              SleepPlanRounding.rounded(plan.bedtimeMinutes) != plan.scheduleBedtimeMinutes else { return nil }
        return plan.scheduleBedtimeMinutes
    }

    // MARK: Done

    /// The logged day: before each nap the stretch that led to it, from the
    /// logged wake on; a running nap's stretch last, and the stretch before
    /// the night once it has begun. Without `stretches` the sleeps alone: a
    /// gap may hold a sleep nobody logged, or the day has no naps to space.
    private static func done(wake: Int?, naps: [SleepDayFacts.Nap], nightStart: Int?, stretches: Bool) -> [Entry] {
        var entries: [Entry] = []
        var awakeSince = wake
        for nap in naps.sorted(by: { $0.start < $1.start }) {
            if stretches, let since = awakeSince { entries.append(.awake(minutes: nap.start - since, planned: false)) }
            guard let end = nap.end else { return entries }
            entries.append(.nap(start: nap.start, end: end, planned: false))
            awakeSince = end
        }
        if stretches, let nightStart, let since = awakeSince {
            entries.append(.awake(minutes: max(0, nightStart - since), planned: false))
        }
        return entries
    }
}
