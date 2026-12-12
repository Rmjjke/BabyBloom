import Foundation

/// How an hour and minute are entered, a device setting of Settings ›
/// Appearance: wheels, or typed on the number pad. The one reader of its key:
/// a view observes `key` through `TimeEntryChoice`, anything else reads
/// `current`.
enum TimeEntry: String, CaseIterable, Identifiable, Sendable {
    case wheels
    case keypad

    static let key = "timeEntry"

    static var current: TimeEntry {
        (UserDefaults.standard.string(forKey: key).flatMap(TimeEntry.init(rawValue:)) ?? .wheels).inForce
    }

    /// The setting is 1.6's: with its flag off Settings has no row for it.
    static var isOffered: Bool { ReleaseFlag.rhythm.isOn }

    /// The entry in use: with the 1.6 flag off the app is 1.5.0's, so a stored
    /// choice reads as `wheels` and stays stored.
    var inForce: TimeEntry { Self.isOffered ? self : .wheels }

    var id: String { rawValue }

    var titleKey: String {
        switch self {
        case .wheels: "settings.time_entry.wheels"
        case .keypad: "settings.time_entry.keypad"
        }
    }

    /// The choice's second line: what it does.
    var lineKey: String { titleKey + "_line" }
}
