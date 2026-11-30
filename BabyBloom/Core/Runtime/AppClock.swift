import Foundation

/// "Now" for every reader that a test run must be able to move: the weekly
/// summary, the sleep path (timers, the Sleep tab, the sleep notification),
/// the elapsed timer, the widget's snapshot and the seeds that set them up.
///
/// `-BBNow 2026-10-26T00:00:00` (ISO 8601, local time when no offset is given)
/// pins the clock on the simulator, so a test run can stand on a Monday, a Sunday
/// 23:59 or a newborn week without changing the Mac's date. Simulator-gated
/// like the other levers (DECISIONS 2026-08-26): a device binary does not
/// contain the key. A pinned clock stands still: a screenshot of a seed shows
/// the same minutes on every run.
///
/// The widget runs in its own process and gets no launch arguments, so the
/// app copies the raw value into the App Group at launch (`mirrorPin`) and
/// the extension reads that copy on every call.
enum AppClock {
    static var now: Date {
        #if targetEnvironment(simulator)
        if let pinned = pinned { return pinned }
        #endif
        return Date()
    }

    /// True while `-BBNow` holds the clock (simulator only).
    static var isPinned: Bool {
        #if targetEnvironment(simulator)
        return pinned != nil
        #else
        return false
        #endif
    }

    /// The moment a `TimelineView` tick stands for. On a pinned clock every
    /// tick is the pinned moment; otherwise the tick's own date, so a running
    /// timer still moves once a second.
    static func ticking(_ tick: Date) -> Date {
        #if targetEnvironment(simulator)
        if let pinned = pinned { return pinned }
        #endif
        return tick
    }

    /// The key of the App Group copy the widget reads.
    static let mirrorKey = "bb.clock.pinned"

    /// Copies this launch's `-BBNow` into the App Group, or removes a copy a
    /// previous launch left, so the widget never stands on a stale pin.
    static func mirrorPin(into defaults: UserDefaults = AppGroupDefaults.shared) {
        #if targetEnvironment(simulator)
        if pinned != nil, let raw = UserDefaults.standard.string(forKey: launchKey) {
            defaults.set(raw, forKey: mirrorKey)
            return
        }
        #endif
        defaults.removeObject(forKey: mirrorKey)
    }

    /// Parses a `-BBNow` value: ISO 8601 with an offset, or local time without one.
    static func parse(_ raw: String, timeZone: TimeZone = .current) -> Date? {
        let withOffset = ISO8601DateFormatter()
        if let date = withOffset.date(from: raw) { return date }
        let local = ISO8601DateFormatter()
        local.formatOptions = [.withFullDate, .withTime, .withColonSeparatorInTime, .withDashSeparatorInDate]
        local.timeZone = timeZone
        return local.date(from: raw)
    }

    #if targetEnvironment(simulator)
    private static let launchKey = "BBNow"

    private static var pinned: Date? {
        RuntimeTarget.isExtension ? mirrored : launchPin
    }

    /// Read once in the app: a lever is a launch argument, it does not change mid-run.
    private static let launchPin: Date? = {
        guard let raw = UserDefaults.standard.string(forKey: launchKey) else { return nil }
        guard let date = parse(raw) else {
            // A typo would silently run on the real clock and the screenshot
            // would show the wrong week; say so loudly instead.
            fatalError("-BBNow \(raw) is not ISO 8601 (e.g. 2026-10-26T09:00:00)")
        }
        return date
    }()

    /// Read on every call in the widget: the app may have relaunched with
    /// another pin since the extension process started. The app only writes a
    /// value it parsed, so an unreadable one means the real clock.
    private static var mirrored: Date? {
        AppGroupDefaults.shared.string(forKey: mirrorKey).flatMap { parse($0) }
    }
    #endif
}
