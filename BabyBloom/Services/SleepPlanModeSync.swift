import Combine
import Foundation

/// Answers a move of the plan's mode, from the store or the fit switch: the
/// reminder chain is planned again in the new mode (a lapse returns it to the
/// table's), the widget reloads to read the new mirror, and the screens that
/// show the plan read it again.
@MainActor
enum SleepPlanModeSync {
    static let changed = Notification.Name("SleepPlanModeSync.changed")

    /// Each move of the mode, on the main queue. The store's first answer
    /// comes after Home's first reading, so without it a launch that gains or
    /// loses the fit would show the other mode's plan until the minute tick.
    static let publisher = NotificationCenter.default
        .publisher(for: changed)
        .map { _ in }

    /// The pass it starts; nil when the mode stayed.
    @discardableResult
    static func apply(_ change: SleepPlanMode.Change?, sync: SleepReminderSync = .shared,
                      now: Date? = nil) -> Task<Void, Never>? {
        guard change != nil else { return nil }
        WidgetRefresh.profileChanged()
        NotificationCenter.default.post(name: changed, object: nil)
        return sync.rebuild(now: now)
    }
}
