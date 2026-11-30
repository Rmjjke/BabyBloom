import Foundation

/// The families a pending request belongs to, read from its identifier. The
/// pending log counts them, so a check of the 64-request ceiling iOS keeps
/// reads one line instead of adding up a list.
enum PendingNotificationKind: String, CaseIterable, Sendable {
    case sleep, medication, other

    /// Every sleep request's identifier starts with this, the plan's
    /// reminders included: the fire lever and the count find them by it.
    static let sleepPrefix = "bb.sleep."

    static func of(_ identifier: String) -> PendingNotificationKind {
        if identifier.hasPrefix(sleepPrefix) { return .sleep }
        if identifier.hasPrefix(MedicationReminderPlan.identifierPrefix) { return .medication }
        return .other
    }

    /// "total 14 (sleep 3, medication 9, other 2)".
    static func summary(of identifiers: [String]) -> String {
        let kinds = identifiers.map(of)
        let parts = allCases.map { kind in "\(kind.rawValue) \(kinds.filter { $0 == kind }.count)" }
        return "total \(identifiers.count) (\(parts.joined(separator: ", ")))"
    }
}

/// `-BBSleepReminderFireIn 10` (simulator only) moves the next sleep reminder
/// to ten seconds from the real clock, keeping the words of its planned time.
/// Local notifications fire on the real clock while a plan built under a
/// pinned `-BBNow` puts its times hours away, so without it no delivery could
/// be looked at.
enum SleepReminderFireLever {
    /// The delay a request gets: the lever's for a sleep request, the
    /// requested one otherwise or with the lever unset.
    static func delay(for identifier: String, requested: TimeInterval, lever: Int) -> TimeInterval {
        guard lever > 0, PendingNotificationKind.of(identifier) == .sleep else { return requested }
        return TimeInterval(lever)
    }

    static var lever: Int {
        #if targetEnvironment(simulator)
        return UserDefaults.standard.integer(forKey: "BBSleepReminderFireIn")
        #else
        return 0
        #endif
    }
}
