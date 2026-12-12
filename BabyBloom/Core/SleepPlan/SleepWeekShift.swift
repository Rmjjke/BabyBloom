import Foundation

/// The week's three readings, each an offer the parent may take with one tap:
/// the bedtime has drifted, the wakes have drifted or scattered, and a bedtime
/// that would give the age's night. Nothing here changes the schedule; every
/// time offered stays inside `SleepScheduleLimits`.
///
/// Pure: the week, the schedule and the phone's memory come in.
enum SleepWeekShift {
    static let minimumObservations = 3
    static let bedtimeGapMinutes = 20
    /// After a "no", the gap has to grow by this much more to come back.
    static let bedtimeReturnMinutes = 10
    static let wakeSpreadMinutes = 60
    static let wakeShiftMinutes = 45
    static let adviceOutsideMinutes = 20
    static let adviceFullDays = 3
    static let adviceBetterMinutes = 20
    static let adviceEveryDays = 7

    enum Direction: Equatable, Sendable {
        case later, earlier

        init(_ signed: Double) { self = signed > 0 ? .later : .earlier }
    }

    struct BedtimeShift: Equatable, Sendable {
        let direction: Direction
        /// The week's median bedtime less the schedule's, in minutes.
        let gapMinutes: Double
        let bedtimeMinutes: Int
        /// The schedule's bedtime the gap was read against.
        let scheduleBedtimeMinutes: Int
    }

    /// The parent's "no" to a bedtime shift: the schedule's bedtime it
    /// answered and the gap then. Another bedtime makes it void.
    struct BedtimeDecline: Codable, Equatable, Sendable {
        var scheduleBedtimeMinutes: Int
        var gapMinutes: Double
    }

    enum WakeReading: Equatable, Sendable {
        /// The latest wake less the earliest: a note, no action.
        case spread(minutes: Int)
        /// Wake and bedtime moved by the same minutes, the day's length kept.
        case shift(direction: Direction, wakeMinutes: Int, bedtimeMinutes: Int)
    }

    struct BedtimeAdvice: Equatable, Sendable {
        let direction: Direction
        let bedtimeMinutes: Int
        /// The day the advice was checked against.
        let trial: SleepBasePlan
    }

    // MARK: Bedtime

    static func bedtime(week: SleepWeek, row: SleepUsualRow?, schedule: SleepSchedule,
                        declined: BedtimeDecline?) -> BedtimeShift? {
        guard week.bedtimes.count >= minimumObservations, let median = median(week.bedtimes) else { return nil }
        let gap = median - Double(schedule.bedtimeMinutes)
        var needed = Double(bedtimeGapMinutes)
        if let declined, declined.scheduleBedtimeMinutes == schedule.bedtimeMinutes,
           (declined.gapMinutes > 0) == (gap > 0) {
            needed = max(needed, abs(declined.gapMinutes) + Double(bedtimeReturnMinutes))
        }
        guard abs(gap) >= needed else { return nil }
        let offered = SleepUsualTable.rounded(median, to: 5)
            .clamped(to: SleepScheduleLimits.bedtimes(wakeMinutes: schedule.wakeMinutes))
        let wakeAfter = wake(after: offered, row: row, schedule: schedule)
        guard SleepScheduleLimits.contains(wakeMinutes: wakeAfter, bedtimeMinutes: offered),
              Double(offered - schedule.bedtimeMinutes) * gap > 0,
              // A tap never brings the notice that the day does not fit.
              !fits(row: row, schedule: schedule, wake: schedule.wakeMinutes, bedtime: schedule.bedtimeMinutes)
                || fits(row: row, schedule: schedule, wake: wakeAfter, bedtime: offered) else { return nil }
        return BedtimeShift(direction: Direction(gap), gapMinutes: gap, bedtimeMinutes: offered,
                            scheduleBedtimeMinutes: schedule.bedtimeMinutes)
    }

    /// The wake the schedule reads once only its bedtime is written: a wake
    /// the parent set stays; a default one goes back toward the age's, inside
    /// what the new bedtime allows, as `SleepSchedule.resolve` reads it.
    static func wake(after bedtime: Int, row: SleepUsualRow?, schedule: SleepSchedule) -> Int {
        guard !schedule.wakeIsSet, let row else { return schedule.wakeMinutes }
        return SleepScheduleDefaultsSource.current.schedule(correctedAgeMonths: row.month).wakeMinutes
            .clamped(to: SleepScheduleLimits.wakes(bedtimeMinutes: bedtime))
    }

    /// Whether the day fits a nap count of the age, and the parent's count
    /// when one is set: what keeps both of the plan's misfit notices away.
    private static func fits(row: SleepUsualRow?, schedule: SleepSchedule, wake: Int, bedtime: Int) -> Bool {
        guard schedule.napCount != 0 else { return true }
        if SleepScheduleFit.check(row: row, wakeMinutes: wake, bedtimeMinutes: bedtime) != nil { return false }
        guard schedule.napCount != nil else { return true }
        return SleepBasePlan.make(row: row, wakeMinutes: wake, bedtimeMinutes: bedtime,
                                  napCount: schedule.napCount).napCountFits
    }

    // MARK: Wake

    /// The shift wins over the spread: it carries an action, and its median
    /// already sets one odd morning aside.
    static func wake(week: SleepWeek, schedule: SleepSchedule) -> WakeReading? {
        guard week.wakes.count >= minimumObservations, let median = median(week.wakes),
              let earliest = week.wakes.min(), let latest = week.wakes.max() else { return nil }
        let shift = median - Double(schedule.wakeMinutes)
        if abs(shift) >= Double(wakeShiftMinutes) {
            let limits = SleepScheduleLimits.self
            let wake = schedule.wakeMinutes, bedtime = schedule.bedtimeMinutes
            // The same minutes for both, so the day, and with it the night, is kept.
            let low = max(limits.wake.lowerBound - wake, limits.earliestBedtime - bedtime)
            let high = min(limits.wake.upperBound - wake, limits.latestBedtime - bedtime)
            if low <= high {
                let delta = SleepUsualTable.rounded(shift, to: 5).clamped(to: low...high)
                if Double(delta) * shift > 0,
                   limits.contains(wakeMinutes: wake + delta, bedtimeMinutes: bedtime + delta) {
                    return .shift(direction: Direction(shift), wakeMinutes: wake + delta,
                                  bedtimeMinutes: bedtime + delta)
                }
            }
        }
        let spread = latest - earliest
        return spread > wakeSpreadMinutes ? .spread(minutes: spread) : nil
    }

    // MARK: Bedtime advice

    /// - Parameters:
    ///   - fit: the plan's fit in the mode in use, `nil` in the table's.
    ///   - lastShown: the date this phone first showed the advice for the baby.
    static func bedtimeAdvice(week: SleepWeek, row: SleepUsualRow?, schedule: SleepSchedule, fit: SleepFit?,
                              lastShown: Date?, today: Date, calendar: Calendar) -> BedtimeAdvice? {
        guard let row, mayShowAdvice(lastShown: lastShown, today: today, calendar: calendar) else { return nil }
        let wake = schedule.wakeMinutes
        let night = 1440 - (schedule.bedtimeMinutes - wake)
        let outside = distance(night, from: row.night)
        guard outside > adviceOutsideMinutes, week.fullDays >= adviceFullDays,
              let logged = median(week.fullNights) else { return nil }
        let tooLong = night > row.night.upperBound
        // The records say the same: the nights the baby slept lie past the same edge.
        guard tooLong ? logged > Double(row.night.upperBound) : logged < Double(row.night.lowerBound) else { return nil }

        // The night on the range's nearest edge, rounded to 5 minutes toward the inside.
        func target(_ wake: Int) -> Int? {
            let exact = wake + 1440 - (tooLong ? row.night.upperBound : row.night.lowerBound)
            let rounded = tooLong ? (exact + 4) / 5 * 5 : exact / 5 * 5
            return SleepScheduleLimits.bedtimes(wakeMinutes: wake).map { rounded.clamped(to: $0) }
        }
        // A default wake moves with the bedtime written: aim from the wake the
        // day will have, then check the day it gives.
        guard var bedtime = target(wake) else { return nil }
        let settled = self.wake(after: bedtime, row: row, schedule: schedule)
        if settled != wake, let again = target(settled) { bedtime = again }
        let trialWake = self.wake(after: bedtime, row: row, schedule: schedule)
        guard SleepScheduleLimits.contains(wakeMinutes: trialWake, bedtimeMinutes: bedtime),
              outside - distance(1440 - (bedtime - trialWake), from: row.night) >= adviceBetterMinutes
        else { return nil }

        let trial = SleepBasePlan.make(row: row, wakeMinutes: trialWake, bedtimeMinutes: bedtime,
                                       napCount: schedule.napCount, fit: fit)
        // The count's fit holds the table's windows inside these limits, and the
        // fit clamps its own; the windows are checked as the rule states them.
        let windows = row.shortestWindow...row.windowCap
        guard trial.napCountFits, trial.windows.allSatisfy({ windows.contains($0.minutes) }) else { return nil }
        return BedtimeAdvice(direction: tooLong ? .later : .earlier, bedtimeMinutes: bedtime, trial: trial)
    }

    /// Once shown, the advice may stay through that date, then rests until
    /// the 7th calendar date after it: counted in dates, so a time change
    /// in between moves nothing. A date ahead of today (the clock was set
    /// back) holds nothing.
    static func mayShowAdvice(lastShown: Date?, today: Date, calendar: Calendar) -> Bool {
        guard let lastShown else { return true }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: lastShown),
                                           to: calendar.startOfDay(for: today)).day ?? 0
        return days <= 0 || days >= adviceEveryDays
    }

    // MARK: Figures

    /// The middle value; with an even count, the mean of the two middle ones.
    static func median(_ values: [Int]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted(), middle = sorted.count / 2
        return sorted.count % 2 == 1 ? Double(sorted[middle]) : Double(sorted[middle - 1] + sorted[middle]) / 2
    }

    private static func distance(_ value: Int, from range: ClosedRange<Int>) -> Int {
        value < range.lowerBound ? range.lowerBound - value : max(0, value - range.upperBound)
    }
}
