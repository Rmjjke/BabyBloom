import Foundation

/// Answers a move of the plan's mode, from the store or the fit switch: the
/// reminder chain is planned again in the new mode (a lapse returns it to the
/// table's), and the widget reloads to read the new mirror.
@MainActor
enum SleepPlanModeSync {
    /// The pass it starts; nil when the mode stayed.
    @discardableResult
    static func apply(_ change: SleepPlanMode.Change?, sync: SleepReminderSync = .shared,
                      now: Date? = nil) -> Task<Void, Never>? {
        guard change != nil else { return nil }
        WidgetRefresh.profileChanged()
        return sync.rebuild(now: now)
    }
}
