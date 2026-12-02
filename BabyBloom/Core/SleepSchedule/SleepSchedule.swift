import Foundation

/// The baby's day as the plan reads it: the parent's wake time, bedtime, nap
/// count and hints switch where they set one, the age's default where they
/// did not. Times are minutes from local midnight, so a schedule means the
/// same clock times after a time-zone change.
struct SleepSchedule: Equatable, Sendable {
    var wakeMinutes: Int
    var bedtimeMinutes: Int
    /// `nil` is "Auto": the plan picks the count inside the age's band.
    var napCount: Int?
    var hintsOn: Bool

    /// Which of the times the parent set; a default may move with the age, a
    /// set time never does.
    var wakeIsSet: Bool
    var bedtimeIsSet: Bool

    /// The schedule for a baby's stored fields, `nil` fields read from
    /// `defaults` at the corrected age in months.
    ///
    /// Beside a time the parent set, the other time's default moves by the
    /// least that keeps the pair inside `SleepScheduleLimits`: a newborn's
    /// 22:30 after a set 5:00 would leave a night of 6 h 30 min. It is still a
    /// default. A set time never moves. A stored 0 ("No naps") at an age
    /// without that choice, as after a corrected birth date, reads as Auto.
    static func resolve(wakeMinutes: Int?,
                        bedtimeMinutes: Int?,
                        napCountManual: Int?,
                        hintsOn: Bool?,
                        correctedAgeMonths: Int,
                        defaults: any SleepScheduleDefaults = SleepScheduleDefaultsSource.current) -> SleepSchedule {
        let byAge = defaults.schedule(correctedAgeMonths: correctedAgeMonths)
        var wake = wakeMinutes ?? byAge.wakeMinutes
        var bedtime = bedtimeMinutes ?? byAge.bedtimeMinutes
        if wakeMinutes != nil, bedtimeMinutes == nil {
            bedtime = bedtime.clamped(to: SleepScheduleLimits.bedtimes(wakeMinutes: wake))
        } else if wakeMinutes == nil, bedtimeMinutes != nil {
            wake = wake.clamped(to: SleepScheduleLimits.wakes(bedtimeMinutes: bedtime))
        }
        let readsAsAuto = napCountManual == 0 && correctedAgeMonths < SleepUsualRow.firstMonthWithNoNaps
        return SleepSchedule(wakeMinutes: wake,
                             bedtimeMinutes: bedtime,
                             napCount: readsAsAuto ? nil : napCountManual,
                             hintsOn: hintsOn ?? true,
                             wakeIsSet: wakeMinutes != nil,
                             bedtimeIsSet: bedtimeMinutes != nil)
    }
}

extension Int {
    /// The nearest value in the range; unchanged when there is no range.
    func clamped(to range: ClosedRange<Int>?) -> Int {
        guard let range else { return self }
        return Swift.min(Swift.max(self, range.lowerBound), range.upperBound)
    }
}

/// The wake time and bedtime a baby of an age gets until the parent sets
/// their own.
struct SleepScheduleDefault: Equatable, Sendable {
    var wakeMinutes: Int
    var bedtimeMinutes: Int
}

/// Where the age defaults come from. One source, so the schedule screen, the
/// plan and the widget cannot read two different defaults.
protocol SleepScheduleDefaults: Sendable {
    func schedule(correctedAgeMonths: Int) -> SleepScheduleDefault
}

enum SleepScheduleDefaultsSource {
    static let current: any SleepScheduleDefaults = TableSleepScheduleDefaults()
}

/// The usual-sleep table's default wake and bedtime for the month; past the
/// table the last row holds. Inside the schedule's limits at every age.
struct TableSleepScheduleDefaults: SleepScheduleDefaults {
    func schedule(correctedAgeMonths: Int) -> SleepScheduleDefault {
        let row = SleepUsualTable.row(month: min(correctedAgeMonths, SleepUsualTable.lastMonth))!
        return SleepScheduleDefault(wakeMinutes: row.defaultWake, bedtimeMinutes: row.defaultBedtime)
    }
}

extension Baby {
    /// This baby's schedule, defaults filled in for its corrected age today.
    var sleepSchedule: SleepSchedule { sleepSchedule(correctedAgeMonths: correctedAgeMonths) }

    /// The same at another age: a plan read at a past moment takes that
    /// moment's defaults.
    func sleepSchedule(correctedAgeMonths: Int) -> SleepSchedule {
        SleepSchedule.resolve(wakeMinutes: sleepWakeMinutes,
                              bedtimeMinutes: sleepBedtimeMinutes,
                              napCountManual: sleepNapCountManual,
                              hintsOn: sleepHintsOn,
                              correctedAgeMonths: correctedAgeMonths)
    }
}
