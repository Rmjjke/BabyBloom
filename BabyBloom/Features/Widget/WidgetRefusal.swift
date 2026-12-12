import Foundation

/// Why the widget's last sleep tap saved nothing. The tap runs in the app's
/// process and the widget draws in its own, so the reason crosses through
/// the App Group: the app writes it, the widget's timeline reads it.
struct WidgetRefusal: Codable, Equatable, Sendable {
    enum Reason: String, Codable, Sendable {
        /// "Fell Asleep" while a sleep already runs.
        case running
        /// "Woke Up" would end the sleep over another record.
        case overlap
        /// "Woke Up" for a sleep stopped or deleted elsewhere.
        case ended
    }

    let reason: Reason
    let at: Date

    /// Long enough to be read after the tap, short enough not to outlive it.
    static let shownFor: TimeInterval = 120

    var until: Date { at.addingTimeInterval(Self.shownFor) }

    func isShown(now: Date) -> Bool { now < until }

    // MARK: The store

    /// One key: only the last refusal matters.
    static let key = "bb.widget.sleepRefusal"

    static func store(_ refusal: WidgetRefusal, in defaults: UserDefaults = AppGroupDefaults.shared) {
        defaults.set(try? JSONEncoder().encode(refusal), forKey: key)
    }

    static func clear(in defaults: UserDefaults = AppGroupDefaults.shared) {
        defaults.removeObject(forKey: key)
    }

    /// The refusal still shown at `now`. One past its time stays stored and
    /// reads as nothing: the widget, which reads, never removes, so it
    /// cannot delete a newer refusal the app wrote between its read and
    /// its remove.
    static func read(now: Date, from defaults: UserDefaults = AppGroupDefaults.shared) -> WidgetRefusal? {
        guard let data = defaults.data(forKey: key),
              let refusal = try? JSONDecoder().decode(WidgetRefusal.self, from: data),
              refusal.isShown(now: now) else { return nil }
        return refusal
    }
}
