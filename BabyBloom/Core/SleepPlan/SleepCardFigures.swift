import Foundation

/// The numbers the Home card draws beside its state: how far along the bar
/// is, and when the running sleep is planned to end. Pure, so the card only
/// shows them.
struct SleepCardFigures: Equatable, Sendable {
    enum Asleep: Equatable, Sendable {
        case plannedEnd(minutes: Int)
        /// Past the planned end, on the 5-minute mark.
        case longerBy(minutes: Int)
    }

    /// 0...1; `nil` where the card has no bar.
    let progress: Double?
    /// The running sleep against its plan; `nil` when the plan gives it no
    /// end, and while it is under 5 minutes past it.
    let asleep: Asleep?

    init(today: SleepToday, plan: SleepDayPlan, card: SleepCard) {
        let now = today.nowMinutes
        switch card.state {
        case .sleepRunning:
            // Only a nap in the plan has an end: a night has none, and neither
            // has a nap outside the plan. The reminder before the wake reads
            // the same two fields.
            guard let nap = plan.naps.first(where: { $0.state == .running }), let length = nap.plannedMinutes else {
                (progress, asleep) = (nil, nil)
                return
            }
            progress = Self.share(now - nap.start, of: length)
            if let overBy = plan.overByMinutes {
                asleep = SleepPlanRounding.pastPlan(overBy).map(Asleep.longerBy)
            } else {
                asleep = .plannedEnd(minutes: nap.start + length)
            }
        case .timeToSleep:
            (progress, asleep) = (1, nil)
        case .justWoke, .soon, .nextSleep:
            asleep = nil
            switch card.next {
            case .nap(let start, _)?, .night(let start)?:
                progress = Self.share(now - plan.lastRealSleepEndMinutes,
                                      of: SleepCard.windowMinutes(before: start, plan: plan))
            case nil:
                progress = nil
            }
        case .toppingUp, .empty, .nightWaking, .earlyMorning, .nightNotLogged, .dayNotStarted, .nightOnly,
             .seemsNotLogged, .gettingAcquainted:
            (progress, asleep) = (nil, nil)
        }
    }

    private static func share(_ minutes: Int, of length: Int) -> Double {
        guard length > 0 else { return 1 }
        return min(max(Double(minutes) / Double(length), 0), 1)
    }
}
