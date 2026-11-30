import Foundation

/// The App Group's defaults, shared by the app and the widget: the mirrors the
/// widget reads (the day-plan switch, the pinned clock) and the device-local
/// sleep plan settings.
enum AppGroupDefaults {
    static let suiteName = "group.com.nenita.app"

    /// Falls back to the standard defaults when the group is unavailable (a
    /// test host without the entitlement), so a reader never crashes on it.
    static var shared: UserDefaults {
        UserDefaults(suiteName: suiteName) ?? .standard
    }
}

/// Which process the shared code runs in.
enum RuntimeTarget {
    /// The widget extension: it has no launch arguments and reads the App
    /// Group mirrors instead.
    static let isExtension = Bundle.main.bundlePath.hasSuffix(".appex")
}
