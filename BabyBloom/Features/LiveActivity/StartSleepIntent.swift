import AppIntents
import Foundation

/// The widget's "Fell Asleep" button.
///
/// A `LiveActivityIntent`, like `StartFeedingIntent`: it runs in the APP's
/// process, where the store is writable and the Live Activity may start
/// while the app is in the background. Its body is compiled only into the app
/// (`LIVE_ACTIVITY_APP`); the extension needs the type for `Button(intent:)`.
struct StartSleepIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Fell asleep"
    /// The widget's button only: Shortcuts has the app itself for this.
    static let isDiscoverable = false

    init() {}

    func perform() async throws -> some IntentResult {
        #if LIVE_ACTIVITY_APP
        let pass = await MainActor.run {
            WidgetSleepTap.perform(.fellAsleep, now: AppClock.now, in: SharedStore.container.mainContext).pass
        }
        // Both must land before iOS suspends a background launch.
        await LiveActivitySync.shared.settle()
        await pass.value
        #endif
        return .result()
    }
}
