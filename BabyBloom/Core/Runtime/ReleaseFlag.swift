import Foundation

/// One switch over every visible change of a release, so the release's
/// screens can sit on main, off, until their checks pass. Off, the app
/// behaves as the release before. The engine modules carry no flag: only the
/// screens, the widget and the services that show or schedule something ask.
///
/// Each release has its own launch argument and App Group key. On the
/// simulator `-<argument> on|off` overrides the compiled default for one
/// launch, so a check can still see the release before. The app copies every
/// flag's effective value into the App Group at launch (`mirrorAll`), and the
/// widget reads that copy, since an extension gets no launch arguments.
struct ReleaseFlag: Sendable {
    /// The launch argument's name, without its dash.
    let argument: String
    let mirrorKey: String
    let compiledDefault: Bool
    /// Read once: a lever is a launch argument, it does not change mid-run.
    private let launchValue: Bool

    init(argument: String, mirrorKey: String, compiledDefault: Bool,
         launchArguments: UserDefaults = .standard) {
        self.argument = argument
        self.mirrorKey = mirrorKey
        self.compiledDefault = compiledDefault
        #if targetEnvironment(simulator)
        let raw = launchArguments.string(forKey: argument)
        guard let value = Self.resolve(argument: raw, default: compiledDefault) else {
            // A typo would run the wrong app and the check would pass on it.
            fatalError("-\(argument) \(raw ?? "") is not on or off")
        }
        launchValue = value
        #else
        launchValue = compiledDefault
        #endif
    }

    /// 1.6 "Rhythm": compiled off until its checks pass; off, the app is 1.5.0.
    static let rhythm = ReleaseFlag(argument: "BBRhythm", mirrorKey: "bb.rhythm.enabled",
                                    compiledDefault: false)

    /// Every flag in force, mirrored at each launch.
    static let all: [ReleaseFlag] = [rhythm]

    /// The App Group keys of retired flags, removed at launch so a stale
    /// copy can never be read back by a later flag of the same name.
    static let retiredMirrorKeys = ["bb.dayPlan.enabled"]

    var isOn: Bool {
        #if DEBUG
        if let forced = Self.forced[argument] { return forced }
        #endif
        return RuntimeTarget.isExtension ? read(from: AppGroupDefaults.shared) : launchValue
    }

    #if DEBUG
    /// Unit tests get no launch argument, so every flag stands at its
    /// compiled default there. A test of a gate's other side forces the flag
    /// by its argument and clears it in its teardown.
    nonisolated(unsafe) static var forced: [String: Bool] = [:]
    #endif

    /// The effective value for a launch argument (the default when absent).
    /// Accepts on/off, true/false, yes/no, 1/0 in any case; anything else is
    /// nil, which the caller treats as a typo.
    static func resolve(argument: String?, default fallback: Bool) -> Bool? {
        guard let argument else { return fallback }
        switch argument.lowercased() {
        case "on", "true", "yes", "1": return true
        case "off", "false", "no", "0": return false
        default: return nil
        }
    }

    func mirror(into defaults: UserDefaults = AppGroupDefaults.shared) {
        defaults.set(launchValue, forKey: mirrorKey)
    }

    /// The mirrored value; the compiled default before the app's first launch.
    func read(from defaults: UserDefaults) -> Bool {
        defaults.object(forKey: mirrorKey) as? Bool ?? compiledDefault
    }

    /// Before any timeline reload this launch can trigger.
    static func mirrorAll(into defaults: UserDefaults = AppGroupDefaults.shared, flags: [ReleaseFlag] = all) {
        retiredMirrorKeys.forEach { defaults.removeObject(forKey: $0) }
        flags.forEach { $0.mirror(into: defaults) }
    }
}
