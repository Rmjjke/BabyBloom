import Foundation

/// "Fewer naps may suit": most of the last full days went with fewer naps
/// than the plan's count, or with a last nap too short to count. The hint
/// only offers the lower count; the count never moves by itself here.
enum SleepNapTransition {
    /// The days read: the latest full days of the week, at most this many.
    static let lastDays = 5
    static let minimumDays = 3
    /// The share of those days that has to show it, in percent.
    static let sharePercent = 60
    /// A last nap under this many minutes reads as a nap the day is losing.
    static let shortLastNapMinutes = 15

    struct Offer: Equatable, Sendable {
        /// The plan's count the days were read against.
        let from: Int
        let to: Int
    }

    /// - Parameters:
    ///   - shapes: the week's full days, oldest first.
    ///   - planNaps: the count of the plan in use, the parent's own when set.
    static func offer(shapes: [SleepDayShape], planNaps: Int, row: SleepUsualRow?,
                      schedule: SleepSchedule) -> Offer? {
        let days = shapes.suffix(lastDays)
        guard let row, days.count >= minimumDays else { return nil }
        let fewer = days.filter { $0.napCount < planNaps || ($0.naps.last ?? 0) < shortLastNapMinutes }.count
        let lower = planNaps - 1
        // In whole numbers, so 3 of 5 is exactly the share.
        guard fewer * 100 >= sharePercent * days.count,
              // The lower count has to be one the age's range holds and one
              // the schedule's day can carry: a tap never brings the misfit.
              row.naps.contains(lower),
              SleepBasePlan.make(row: row, wakeMinutes: schedule.wakeMinutes, bedtimeMinutes: schedule.bedtimeMinutes,
                                 napCount: lower).napCountFits else { return nil }
        return Offer(from: planNaps, to: lower)
    }
}

/// What the parent answered to the week's hints on this phone, per baby.
struct SleepWeekMemory: Equatable, Sendable {
    /// The "no" to a bedtime shift, still matching the schedule's bedtime.
    var bedtimeDecline: SleepWeekShift.BedtimeDecline?
    /// The date of the last "no" to the other hints with an offer.
    var declined: [SleepHint.Kind: Date] = [:]
    /// The date this phone first showed the bedtime advice.
    var adviceShown: Date?

    /// A "no" rests its hint through the 6 dates after it: counted in
    /// dates, so a time change in between moves nothing. A date ahead of
    /// today (the clock was set back) holds nothing.
    static let declineRestDays = 7

    func rests(_ kind: SleepHint.Kind, today: Date, calendar: Calendar) -> Bool {
        guard let date = declined[kind] else { return false }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date),
                                           to: calendar.startOfDay(for: today)).day ?? 0
        return days >= 0 && days < Self.declineRestDays
    }
}

/// The week's hints read beside the day's: given in the fitted mode only,
/// so the table's plan, free or switched off, shows none of them.
struct SleepWeekInput: Equatable, Sendable {
    var week: SleepWeek
    var memory = SleepWeekMemory()
    /// Today's date, for the rests and the advice's dates.
    var today: Date
    var calendar: Calendar = .current

    /// In the order they are offered; the first not dismissed or resting wins.
    func hints(plan: SleepDayPlan, row: SleepUsualRow, schedule: SleepSchedule,
               fit: SleepFit?) -> [() -> SleepHint?] {
        let rests = { (kind: SleepHint.Kind) in memory.rests(kind, today: today, calendar: calendar) }
        return [
            {
                guard !rests(.fewerNaps) else { return nil }
                return SleepNapTransition.offer(shapes: week.fullShapes, planNaps: plan.base.napCount, row: row,
                                                schedule: schedule).map(SleepHint.fewerNaps)
            },
            {
                SleepWeekShift.bedtime(week: week, row: row, schedule: schedule, declined: memory.bedtimeDecline)
                    .map(SleepHint.weekBedtime)
            },
            {
                // A "no" to the shift rests the kind: the spread is the same
                // mornings told without an action.
                guard !rests(.weekWake) else { return nil }
                return SleepWeekShift.wake(week: week, schedule: schedule).map(SleepHint.weekWake)
            },
            {
                guard !rests(.bedtimeAdvice) else { return nil }
                return SleepWeekShift.bedtimeAdvice(week: week, row: row, schedule: schedule, fit: fit,
                                                    lastShown: memory.adviceShown, today: today,
                                                    calendar: calendar).map(SleepHint.bedtimeAdvice)
            },
        ]
    }
}
