import Foundation

/// How an hour and minute are entered, a device setting: wheels, or typed on
/// the number pad. The one reader of its key. Nothing writes it yet, and no
/// field reads it, so it is `wheels` until the typed field exists.
enum TimeEntry: String, CaseIterable, Sendable {
    case wheels
    case keypad

    static let key = "timeEntry"

    static var current: TimeEntry {
        UserDefaults.standard.string(forKey: key).flatMap(TimeEntry.init(rawValue:)) ?? .wheels
    }
}
