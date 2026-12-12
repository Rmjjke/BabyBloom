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
    /// The nap times the parent fixed, two per nap of the parent's count
    /// (start, then end), nil where the plan fills the time; empty when none
    /// is fixed. Only beside a count the parent chose.
    var fixedNapTimes: [Int?] = []

    var hasFixedTimes: Bool { fixedNapTimes.contains { $0 != nil } }

    /// Fixed nap times are 1.6's. With its flag off they stay in the store
    /// but read as none, so no plan, reminder or widget time moves and the
    /// schedule screen has no Nap Times section.
    static var fixedTimesOffered: Bool { ReleaseFlag.rhythm.isOn }

    /// The stored fixed times as the plan may read them.
    static func fixedTimesInForce(_ stored: [Int]?) -> [Int]? { fixedTimesOffered ? stored : nil }

    /// The stored form: -1 for a time the plan fills, nil with none fixed.
    var storedFixedNapTimes: [Int]? { hasFixedTimes ? fixedNapTimes.map { $0 ?? -1 } : nil }

    /// The fixed times as stored, read beside a count: a value that is not
    /// a minute of the day is free, a missing one too, and the naps past
    /// the count are dropped.
    static func fixedTimes(stored: [Int]?, napCount: Int?) -> [Int?] {
        guard let stored, let count = napCount, count > 0 else { return [] }
        let points = (0..<2 * count).map { i -> Int? in
            i < stored.count && (0..<1440).contains(stored[i]) ? stored[i] : nil
        }
        return points.contains { $0 != nil } ? points : []
    }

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
                        fixedNapTimes: [Int]? = nil,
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
        let count = readsAsAuto ? nil : napCountManual
        return SleepSchedule(wakeMinutes: wake,
                             bedtimeMinutes: bedtime,
                             napCount: count,
                             hintsOn: hintsOn ?? true,
                             wakeIsSet: wakeMinutes != nil,
                             bedtimeIsSet: bedtimeMinutes != nil,
                             fixedNapTimes: fixedTimes(stored: fixedNapTimes, napCount: count))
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
                              fixedNapTimes: SleepSchedule.fixedTimesInForce(sleepFixedNapTimes),
                              correctedAgeMonths: correctedAgeMonths)
    }
}
