import AppIntents
import Foundation

/// The Stop button on the Lock Screen and in the Dynamic Island.
///
/// A `LiveActivityIntent` runs in the APP's process (launched in the background
/// if needed), never in the widget extension, so the stop goes through the
/// same `TimerActions` path as the in-app button, store, reminders and all.
/// The type is compiled into both targets because the extension's
/// `Button(intent:)` needs it. Its body is compiled only into the app
/// (`LIVE_ACTIVITY_APP`, project.yml), where TimerActions exists.
struct StopTimerIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop timer"
    /// Not a Shortcuts/Spotlight action: it takes a raw entry id and only makes
    /// sense from the activity that carries one.
    static let isDiscoverable = false

    @Parameter(title: "Entry")
    var entryID: String

    @Parameter(title: "Kind")
    var kind: String

    init() {}

    init(entryID: UUID, kind: TimerKind) {
        self.entryID = entryID.uuidString
        self.kind = kind.rawValue
    }

    func perform() async throws -> some IntentResult {
        #if LIVE_ACTIVITY_APP
        guard let id = UUID(uuidString: entryID), let timerKind = TimerKind(rawValue: kind) else {
            return .result()
        }
        let pass = await MainActor.run {
            let context = SharedStore.container.mainContext
            let stopped = TimerActions.stop(entryID: id, kind: timerKind, in: context)
            if stopped {
                let settings = SleepPlanDeviceSettings()
                // Counted like any finished entry, but no review prompt:
                // the app is in the background and the parent is at the Lock
                // Screen. A continued sleep was counted at its first stop.
                if timerKind == .feeding || settings.countsStop(of: id) {
                    Analytics.shared.noteEntrySaved(timerKind == .feeding ? .feeding : .sleep)
                }
                if timerKind == .sleep, DayPlanFlag.isOn {
                    // Asked about when the app is next opened.
                    let saved = TimerActions.sleep(id: id, in: context).map { SleepPiece($0) }
                    settings.setStopToCheck(saved.flatMap(SleepStopToCheck.init))
                }
                _ = Analytics.shared.track(.liveActivityStoppedFromLockScreen)
                // A Lock-Screen-only week plans its Monday notification here.
                NotificationManager.shared.rescheduleWeeklySummary()
            } else {
                // Already stopped or deleted (a second tap, or the app won the
                // race): nothing to write, but the activity must still go.
                TimerActions.afterChange()
            }
            // A background launch has no scene, so the sync may not observe
            // the save: the sleep reminders are rebuilt here.
            return SleepReminderSync.shared.rebuild()
        }
        // The end must reach the Lock Screen before iOS suspends a background launch.
        await LiveActivitySync.shared.settle()
        await pass.value
        #endif
        return .result()
    }
}
