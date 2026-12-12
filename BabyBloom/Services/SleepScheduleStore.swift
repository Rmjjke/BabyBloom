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
        if source == .schedule, let change = napTimesChange(saved, from: stored) {
            DayPlanUsage.record(.napTimesSaved(change))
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

    /// My schedule's nap times, by the fixed values alone: a nap count edit
    /// reshapes the stored array (a slot per time, -1 for one the plan fills)
    /// without fixing anything. A value not there before is a fix (a time set
    /// or moved); only fewer of the same values is a clear.
    static func napTimesChange(_ saved: SleepScheduleEdit.Saved,
                               from stored: SleepScheduleEdit.Saved) -> AnalyticsEvent.NapTimesChange? {
        func fixed(_ times: [Int]?) -> [Int] { (times ?? []).filter { $0 >= 0 } }
        var before = fixed(stored.fixedNapTimes)
        var added = false
        for value in fixed(saved.fixedNapTimes) {
            if let index = before.firstIndex(of: value) { before.remove(at: index) } else { added = true }
        }
        if added { return .fixed }
        return before.isEmpty ? nil : .cleared
    }
}
