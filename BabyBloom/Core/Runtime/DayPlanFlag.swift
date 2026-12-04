import Foundation

/// The one switch over every visible change of the day plan (the next-sleep
/// card, the plan, the sleep reminders, the counts by the sleep day). Off, the
/// app behaves as 1.4.0. The engine modules carry no flag: only the screens,
/// the widget and the services that show or schedule something ask it.
///
/// Compiled default on. On the simulator `-BBDayPlan on|off` overrides the
/// default for one launch, so a check can still see 1.4.0. The app copies
/// the effective value into the App Group at launch (`mirror`), and the
/// widget reads that copy, since an extension gets no launch arguments.
enum DayPlanFlag {
    static let compiledDefault = true

    static let mirrorKey = "bb.dayPlan.enabled"

    static var isOn: Bool {
        RuntimeTarget.isExtension ? read(from: AppGroupDefaults.shared) : launchValue
    }

    /// The effective value for a launch argument (nil when absent).
    /// Accepts on/off, true/false, yes/no, 1/0 in any case; anything else is
    /// nil, which the caller treats as a typo.
    static func resolve(argument: String?, default fallback: Bool = compiledDefault) -> Bool? {
        guard let argument else { return fallback }
        switch argument.lowercased() {
        case "on", "true", "yes", "1": return true
        case "off", "false", "no", "0": return false
        default: return nil
        }
    }

    static func mirror(into defaults: UserDefaults = AppGroupDefaults.shared) {
        defaults.set(launchValue, forKey: mirrorKey)
    }

    /// The mirrored value; the compiled default before the app's first launch.
    static func read(from defaults: UserDefaults) -> Bool {
        defaults.object(forKey: mirrorKey) as? Bool ?? compiledDefault
    }

    /// Read once: a lever is a launch argument, it does not change mid-run.
    private static let launchValue: Bool = {
        #if targetEnvironment(simulator)
        let raw = UserDefaults.standard.string(forKey: "BBDayPlan")
        guard let value = resolve(argument: raw) else {
            // A typo would run the wrong app and the check would pass on it.
            fatalError("-BBDayPlan \(raw ?? "") is not on or off")
        }
        return value
        #else
        return compiledDefault
        #endif
    }()
}
