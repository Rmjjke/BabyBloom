import Foundation
import SwiftData

/// Writes the baby's sleep schedule for every screen that changes it. The
/// reminders follow the save by themselves.
@MainActor
enum SleepScheduleStore {
    /// Only the fields that differ are written, so a time the parent did not
    /// choose can still move with the age.
    /// - Parameter source: where the parent changed it, for the analytics
    ///   report; never the times.
    static func save(_ saved: SleepScheduleEdit.Saved, to baby: Baby, from source: AnalyticsEvent.ScheduleSource,
                     in context: ModelContext) {
        let stored = SleepScheduleEdit.Saved(baby)
        guard saved != stored else { return }
        for field in changedFields(saved, from: stored) {
            DayPlanUsage.record(.scheduleChanged(field, source))
        }
        if saved.wakeMinutes != stored.wakeMinutes { baby.sleepWakeMinutes = saved.wakeMinutes }
        if saved.bedtimeMinutes != stored.bedtimeMinutes { baby.sleepBedtimeMinutes = saved.bedtimeMinutes }
        if saved.napCount != stored.napCount { baby.sleepNapCountManual = saved.napCount }
        if saved.fixedNapTimes != stored.fixedNapTimes { baby.sleepFixedNapTimes = saved.fixedNapTimes }
        try? context.save()
        WidgetRefresh.profileChanged()
    }

    static func changedFields(_ saved: SleepScheduleEdit.Saved,
                              from stored: SleepScheduleEdit.Saved) -> [AnalyticsEvent.ScheduleField] {
        var fields: [AnalyticsEvent.ScheduleField] = []
        if saved.wakeMinutes != stored.wakeMinutes { fields.append(.wake) }
        if saved.bedtimeMinutes != stored.bedtimeMinutes { fields.append(.bedtime) }
        if saved.napCount != stored.napCount { fields.append(.naps) }
        return fields
    }
}
