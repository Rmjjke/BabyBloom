import Foundation

/// Which plan the day follows: the usual table's, or the one fitted to the
/// baby's own days (Premium).
enum SleepPlanMode: String, Sendable, CaseIterable {
    case table
    case fitted

    /// What moved the mode, for the one place that answers it.
    enum Change: Equatable, Sendable {
        /// Fitted → table on an entitlement answer: the subscription ended.
        case lapsed
        /// Table → fitted on an entitlement answer.
        case gained
        /// The fit switch moved the mode.
        case switched
    }

    /// The one rule. Fitted only with the release on, the switch on and an
    /// entitlement: the store's answer when it has given one, else the mode
    /// last resolved from an answer. A first launch has neither: the table.
    /// - Parameter entitled: the store's answer in this process; nil before it.
    static func resolve(releaseOn: Bool, entitled: Bool?, fitSwitch: Bool,
                        lastResolved: SleepPlanMode?) -> SleepPlanMode {
        guard releaseOn, fitSwitch else { return .table }
        if let entitled { return entitled ? .fitted : .table }
        return lastResolved ?? .table
    }
}

/// The plan's mode in this process. The app gives it the store's answers and
/// writes each resolved mode to the App Group; the widget, which never asks
/// the store, reads that mirror through the same rule. A launch in the
/// background (a reminder's action, a Live Activity button) reads the mirror
/// too until the store answers, so its chain is the one the app last planned.
final class SleepPlanModeSource: @unchecked Sendable {
    static let shared = SleepPlanModeSource()

    static let mirrorKey = "bb.sleepPlan.mode"

    private let defaults: UserDefaults
    private let releaseOn: @Sendable () -> Bool
    private let lock = NSLock()
    /// The store's answer in this process; guarded by `lock`.
    private var entitled: Bool?

    init(defaults: UserDefaults = AppGroupDefaults.shared,
         releaseOn: @escaping @Sendable () -> Bool = { ReleaseFlag.rhythm.isOn }) {
        self.defaults = defaults
        self.releaseOn = releaseOn
    }

    var mode: SleepPlanMode {
        lock.withLock { resolved(entitled: entitled) }
    }

    /// The mode last resolved from an answer, as mirrored.
    var lastResolved: SleepPlanMode? {
        defaults.string(forKey: Self.mirrorKey).flatMap(SleepPlanMode.init(rawValue:))
    }

    /// Takes the store's answer and mirrors the mode it resolves, on every
    /// answer. A lapse while the app was closed shows here, at the first
    /// answer after the launch: the mirror still says fitted.
    @discardableResult
    func noteEntitlement(_ isEntitled: Bool) -> SleepPlanMode.Change? {
        lock.withLock { () -> SleepPlanMode.Change? in
            let before = resolved(entitled: entitled)
            entitled = isEntitled
            let after = resolved(entitled: isEntitled)
            defaults.set(after.rawValue, forKey: Self.mirrorKey)
            guard before != after else { return nil }
            let change: SleepPlanMode.Change = after == .fitted ? .gained : .lapsed
            // Kept for Home's one notice; a gain before it was seen takes it back.
            SleepPlanDeviceSettings(defaults: defaults).setLapseNoticeDue(change == .lapsed)
            return change
        }
    }

    /// Moves the fit switch; nil when the mode stays.
    @discardableResult
    func setFitSwitch(_ isOn: Bool) -> SleepPlanMode.Change? {
        lock.withLock {
            let before = resolved(entitled: entitled)
            SleepPlanDeviceSettings(defaults: defaults).setFitsPlan(isOn)
            let after = resolved(entitled: entitled)
            // Before the store's first answer the mirror keeps the last
            // answer's mode: the switch alone does not make one.
            if entitled != nil { defaults.set(after.rawValue, forKey: Self.mirrorKey) }
            return before == after ? nil : .switched
        }
    }

    private func resolved(entitled: Bool?) -> SleepPlanMode {
        SleepPlanMode.resolve(releaseOn: releaseOn(), entitled: entitled,
                              fitSwitch: SleepPlanDeviceSettings(defaults: defaults).fitsPlan,
                              lastResolved: lastResolved)
    }
}
