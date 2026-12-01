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
    static func resolve(wakeMinutes: Int?,
                        bedtimeMinutes: Int?,
                        napCountManual: Int?,
                        hintsOn: Bool?,
                        correctedAgeMonths: Int,
                        defaults: any SleepScheduleDefaults = SleepScheduleDefaultsSource.current) -> SleepSchedule {
        let byAge = defaults.schedule(correctedAgeMonths: correctedAgeMonths)
        return SleepSchedule(wakeMinutes: wakeMinutes ?? byAge.wakeMinutes,
                             bedtimeMinutes: bedtimeMinutes ?? byAge.bedtimeMinutes,
                             napCount: napCountManual,
                             hintsOn: hintsOn ?? true,
                             wakeIsSet: wakeMinutes != nil,
                             bedtimeIsSet: bedtimeMinutes != nil)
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
    var sleepSchedule: SleepSchedule {
        SleepSchedule.resolve(wakeMinutes: sleepWakeMinutes,
                              bedtimeMinutes: sleepBedtimeMinutes,
                              napCountManual: sleepNapCountManual,
                              hintsOn: sleepHintsOn,
                              correctedAgeMonths: correctedAgeMonths)
    }
}
