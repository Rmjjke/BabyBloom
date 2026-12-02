import Foundation

/// The limits a parent's schedule stays inside: the schedule screen holds
/// them, and the fix the plan offers never leaves them.
enum SleepScheduleLimits {
    static let wake = (5 * 60)...(9 * 60 + 30)
    static let latestBedtime = 23 * 60 + 30
    static let night = (7 * 60)...(14 * 60)
    /// The night's limits read from the other side: wake to bedtime.
    static let day = (1440 - night.upperBound)...(1440 - night.lowerBound)
    /// The earliest wake and the shortest day.
    static let earliestBedtime = wake.lowerBound + day.lowerBound

    /// The bedtimes that go with a wake time; `nil` when none does.
    static func bedtimes(wakeMinutes: Int) -> ClosedRange<Int>? {
        range(from: max(earliestBedtime, wakeMinutes + day.lowerBound),
              to: min(latestBedtime, wakeMinutes + day.upperBound))
    }

    /// The wake times that go with a bedtime; `nil` when none does.
    static func wakes(bedtimeMinutes: Int) -> ClosedRange<Int>? {
        range(from: max(wake.lowerBound, bedtimeMinutes - day.upperBound),
              to: min(wake.upperBound, bedtimeMinutes - day.lowerBound))
    }

    private static func range(from low: Int, to high: Int) -> ClosedRange<Int>? {
        low <= high ? low...high : nil
    }

    static func contains(wakeMinutes: Int, bedtimeMinutes: Int) -> Bool {
        wake.contains(wakeMinutes) && bedtimeMinutes <= latestBedtime
            && night.contains(1440 - (bedtimeMinutes - wakeMinutes))
    }
}

/// A schedule whose day no nap count of the age can fill within the limits
/// of a wake window: what the plan needs, what the schedule has, and the
/// bedtime that would fit.
struct SleepScheduleMisfit: Equatable, Sendable {
    enum Direction: Equatable, Sendable {
        /// The day is shorter than the plan needs: a later bedtime fixes it.
        case dayTooShort
        /// The day is longer than the plan can fill: an earlier bedtime fixes it.
        case dayTooLong
    }

    /// The nearest day length, wake to bedtime, that fits.
    let neededDayMinutes: Int
    let scheduledDayMinutes: Int
    let direction: Direction
    /// The nearest bedtime on a 5-minute mark that fits, or `nil` when that
    /// bedtime is past the latest one or leaves a night outside the limits.
    let fixBedtimeMinutes: Int?

    var differenceMinutes: Int { abs(neededDayMinutes - scheduledDayMinutes) }
}

enum SleepScheduleFit {
    /// The check for a schedule as the parent set it. "No naps" leaves no day
    /// to fit: only the schedule's limits hold then, so there is no check.
    ///
    /// A default wake that moved out of the way of an early bedtime goes back
    /// once the bedtime is later, so the fix counts from the age's default:
    /// from the moved wake, the day would still not fit after the tap.
    static func check(row: SleepUsualRow?, schedule: SleepSchedule) -> SleepScheduleMisfit? {
        guard let row, schedule.napCount != 0 else { return nil }
        return check(row: row, wakeMinutes: schedule.wakeMinutes, bedtimeMinutes: schedule.bedtimeMinutes,
                     wakeAfterFix: schedule.wakeIsSet ? schedule.wakeMinutes
                         : SleepScheduleDefaultsSource.current.schedule(correctedAgeMonths: row.month).wakeMinutes)
    }

    /// `nil` when the schedule fits some nap count of the age's band, or when
    /// the baby is past the table (a night-only plan has no day to fit).
    static func check(row: SleepUsualRow?, wakeMinutes: Int, bedtimeMinutes: Int) -> SleepScheduleMisfit? {
        guard let row else { return nil }
        return check(row: row, wakeMinutes: wakeMinutes, bedtimeMinutes: bedtimeMinutes, wakeAfterFix: wakeMinutes)
    }

    private static func check(row: SleepUsualRow, wakeMinutes: Int, bedtimeMinutes: Int,
                              wakeAfterFix: Int) -> SleepScheduleMisfit? {
        let day = bedtimeMinutes - wakeMinutes
        let ranges = row.naps.compactMap { row.dayRange(napCount: $0) }
        guard !ranges.isEmpty, !ranges.contains(where: { $0.contains(day) }) else { return nil }

        let longer = ranges.map(\.lowerBound).filter { $0 > day }
        let shorter = ranges.map(\.upperBound).filter { $0 < day }
        let needed = (longer + shorter).min { abs($0 - day) < abs($1 - day) }!
        let direction: SleepScheduleMisfit.Direction = needed > day ? .dayTooShort : .dayTooLong

        // Rounded toward fitting, so the fix lands inside the range.
        let exact = wakeAfterFix + needed
        let fix = direction == .dayTooShort ? (exact + 4) / 5 * 5 : exact / 5 * 5
        // The fix moves bedtime only, so only the bedtime and the night are
        // checked; a wake the parent set stays theirs.
        let valid = fix > wakeAfterFix && fix <= SleepScheduleLimits.latestBedtime
            && SleepScheduleLimits.night.contains(1440 - (fix - wakeAfterFix))
        return SleepScheduleMisfit(neededDayMinutes: needed, scheduledDayMinutes: day,
                                   direction: direction, fixBedtimeMinutes: valid ? fix : nil)
    }
}
