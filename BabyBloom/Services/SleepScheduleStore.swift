import Foundation
import SwiftData

/// Writes the baby's sleep schedule for every screen that changes it. The
/// reminders follow the save by themselves.
@MainActor
enum SleepScheduleStore {
    /// Only the fields that differ are written, so a time the parent did not
    /// choose can still move with the age.
    static func save(_ saved: SleepScheduleEdit.Saved, to baby: Baby, in context: ModelContext) {
        let stored = SleepScheduleEdit.Saved(baby)
        guard saved != stored else { return }
        if saved.wakeMinutes != stored.wakeMinutes { baby.sleepWakeMinutes = saved.wakeMinutes }
        if saved.bedtimeMinutes != stored.bedtimeMinutes { baby.sleepBedtimeMinutes = saved.bedtimeMinutes }
        if saved.napCount != stored.napCount { baby.sleepNapCountManual = saved.napCount }
        try? context.save()
        WidgetRefresh.profileChanged()
    }
}
