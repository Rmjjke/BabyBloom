import Foundation

/// The one line under the card, by a fixed order: the schedule's fit, the
/// "check your schedule" ask, a new age, the end of Premium, the record's
/// accuracy, then the hint. Only the hint obeys the hints switch.
enum SleepNotice: Equatable, Sendable {
    /// The schedule's day does not fit the age's nap counts; carries the direction and a fix.
    case scheduleMisfit(SleepScheduleMisfit)
    /// The caller's ask to look at the schedule, which a parent who updated
    /// never set.
    case checkSchedule
    case newAge(SleepNewAge)
    /// Premium ended and the plan went back to the age's table; shown once.
    case lapse
    /// The day's record has gaps: "Add the sleeps you missed".
    case addSleeps
    case hint(SleepHint)
}

/// Everything the card shows at one moment, read once so Home and the
/// widget cannot disagree: the plan, the state, the notice.
struct SleepNow: Equatable, Sendable {
    let today: SleepToday
    let plan: SleepDayPlan
    let card: SleepCard
    let notice: SleepNotice?
    /// To be stored for the day when it changed.
    let memory: SleepCardMemory
    /// The age's usual day sleep, from the table: what the day's balance is
    /// read against. nil past the table.
    var usualDaySleep: ClosedRange<Int>? = nil

    var figures: SleepCardFigures { SleepCardFigures(today: today, plan: plan, card: card) }

    /// The states where "Add the sleeps you missed" is not shown: three would
    /// repeat what the card says; in the others a sleep runs or the night is
    /// still going, so no day has been left unlogged (a running night timer
    /// is filed on tomorrow and a waking before the morning edge is no wake,
    /// which the plan alone cannot tell).
    static let addSleepsHiddenIn: Set<SleepCard.State> = [
        .seemsNotLogged, .empty, .nightNotLogged, .sleepRunning, .toppingUp, .nightWaking,
    ]

    /// - Parameters:
    ///   - fit: the reading's fit, so the card follows the plan in use.
    ///   - scheduleCheckDue: the caller's "check your schedule" ask is due.
    ///   - newAge: the step from the phone's new-age reference, if any.
    ///   - lapseDue: the end of Premium is still to be told.
    ///   - dismissed: the hint kinds dismissed for today or for good.
    ///   - memory: what the card kept today (`SleepCardMemory()` on a new day).
    ///   - week: what the week's hints read; nil in the table's mode.
    static func read(today: SleepToday, row: SleepUsualRow?, schedule: SleepSchedule, fit: SleepFit?,
                     scheduleCheckDue: Bool,
                     newAge: SleepNewAge?, lapseDue: Bool = false, dismissed: Set<SleepHint.Kind>,
                     memory: SleepCardMemory, week: SleepWeekInput? = nil) -> SleepNow {
        let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: fit, facts: today.facts, now: today.nowMinutes)
        let card = SleepCard.read(today: today, plan: plan, row: row, schedule: schedule, keptAsNap: memory.keptAsNap)
        var memory = memory
        // A sleep added since the accuracy notice became due closes it for the
        // day, seen or not: what it asks for has been done.
        if let countWhenDue = memory.accuracySleepCount, today.endedTodayCount > countWhenDue {
            memory.accuracyClosed = true
        }
        // Kept under a higher notice too.
        let addSleepsDue = plan.abandoned && !memory.accuracyClosed && !addSleepsHiddenIn.contains(card.state)
        if addSleepsDue { memory.accuracySleepCount = today.endedTodayCount }
        // Read every time, so the hints' sides follow the values under any notice.
        let hint = SleepHint.read(state: card.state, today: today, plan: plan, row: row, schedule: schedule,
                                  fit: fit, dismissed: dismissed, memory: &memory, week: week)

        var notice: SleepNotice?
        if let misfit = SleepScheduleFit.check(row: row, schedule: schedule) {
            notice = .scheduleMisfit(misfit)
        } else if scheduleCheckDue {
            notice = .checkSchedule
        } else if let newAge, newAge.changed || newAge.moveBedtimeTo != nil {
            notice = .newAge(newAge)
        } else if lapseDue {
            notice = .lapse
        } else if addSleepsDue {
            notice = .addSleeps
        } else {
            notice = hint.map(SleepNotice.hint)
        }
        return SleepNow(today: today, plan: plan, card: card, notice: notice, memory: memory,
                        usualDaySleep: row?.daySleep)
    }
}
