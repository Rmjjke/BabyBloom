import AppIntents
import Foundation

/// The widget's "Woke Up" button.
///
/// Unlike the Lock Screen's `StopTimerIntent`, this stop goes through the
/// record check, as the app's "Woke Up" does: the widget can show a sleep
/// a minute after it ended elsewhere, and a refusal has a line on the widget
/// to say so. Body compiled only into the app (`LIVE_ACTIVITY_APP`).
struct StopSleepIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Woke up"
    /// Takes a raw sleep id: only the widget that carries one can offer it.
    static let isDiscoverable = false

    @Parameter(title: "Sleep")
    var sleepID: String

    init() {}

    init(sleepID: UUID) {
        self.sleepID = sleepID.uuidString
    }

    func perform() async throws -> some IntentResult {
        #if LIVE_ACTIVITY_APP
        // An id that does not parse names no sleep the store has.
        let id = UUID(uuidString: sleepID) ?? UUID()
        let pass = await MainActor.run {
            WidgetSleepTap.perform(.wokeUp(id), now: AppClock.now, in: SharedStore.container.mainContext).pass
        }
        // Both must land before iOS suspends a background launch.
        await LiveActivitySync.shared.settle()
        await pass.value
        #endif
        return .result()
    }
}
