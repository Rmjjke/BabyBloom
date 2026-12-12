import Foundation

/// The sleep plan's settings that belong to this phone, not to the baby's
/// record: the reminders' switches and lead times, the parent's own
/// reminders, the "Earlier…" times, the day balance switch and the hints they
/// dismissed. Kept in the App Group defaults, out of the store, so a second
/// parent's phone keeps its own once the store is shared.
struct SleepPlanDeviceSettings {
    /// The parent's own reminders stop at five: they share the 64 pending
    /// notifications iOS allows with the plan's and the medication reminders.
    static let ownReminderLimit = 5

    struct Reminder: Equatable, Sendable {
        var isOn: Bool
        var leadMinutes: Int
    }

    struct OwnReminder: Codable, Equatable, Sendable, Identifiable {
        var id: UUID = UUID()
        var text: String
        /// Minutes from local midnight.
        var minutes: Int
        var isOn: Bool = true
    }

    enum ReminderKind: String, CaseIterable, Sendable {
        case beforeNap, beforeBedtime, beforeWake

        /// Before a nap and before bedtime: on, 20 minutes; before a planned
        /// wake from a day sleep: off, 5 minutes.
        var defaultValue: Reminder {
            switch self {
            case .beforeNap, .beforeBedtime: return Reminder(isOn: true, leadMinutes: 20)
            case .beforeWake: return Reminder(isOn: false, leadMinutes: 5)
            }
        }
    }

    let defaults: UserDefaults

    init(defaults: UserDefaults = AppGroupDefaults.shared) {
        self.defaults = defaults
    }

    // MARK: Plan reminders

    func reminder(_ kind: ReminderKind) -> Reminder {
        let fallback = kind.defaultValue
        return Reminder(isOn: defaults.object(forKey: Self.key(kind, "on")) as? Bool ?? fallback.isOn,
                        leadMinutes: defaults.object(forKey: Self.key(kind, "lead")) as? Int ?? fallback.leadMinutes)
    }

    func setReminder(_ kind: ReminderKind, _ value: Reminder) {
        defaults.set(value.isOn, forKey: Self.key(kind, "on"))
        defaults.set(value.leadMinutes, forKey: Self.key(kind, "lead"))
    }

    // MARK: Own reminders

    var ownReminders: [OwnReminder] {
        guard let data = defaults.data(forKey: Self.ownRemindersKey),
              let list = try? JSONDecoder().decode([OwnReminder].self, from: data) else { return [] }
        return Array(list.prefix(Self.ownReminderLimit))
    }

    /// Saves the list; returns `false` and keeps the old one when it is over
    /// the limit.
    @discardableResult
    func setOwnReminders(_ list: [OwnReminder]) -> Bool {
        guard list.count <= Self.ownReminderLimit,
              let data = try? JSONEncoder().encode(list) else { return false }
        defaults.set(data, forKey: Self.ownRemindersKey)
        return true
    }

    // MARK: "Earlier…" times

    /// What the "N min ago" rows can offer.
    static let earlierChoices = [5, 10, 15, 20, 30, 45, 60, 90]
    static let defaultEarlierMinutes = [5, 10]

    /// Shortest first. Empty is a choice too: "Exact Time" alone.
    var earlierMinutes: [Int] {
        guard let stored = defaults.array(forKey: Self.earlierKey) as? [Int] else {
            return Self.defaultEarlierMinutes
        }
        return Self.earlierChoices.filter(stored.contains)
    }

    func setEarlierMinutes(_ minutes: [Int]) {
        defaults.set(Self.earlierChoices.filter(minutes.contains), forKey: Self.earlierKey)
    }

    // MARK: Day balance

    /// The balance rows on the plan screen: off until the parent wants them.
    var balanceOn: Bool { defaults.bool(forKey: Self.balanceKey) }

    func setBalanceOn(_ isOn: Bool) {
        defaults.set(isOn, forKey: Self.balanceKey)
    }

    // MARK: The fitted plan

    /// The "fit" switch: a Premium parent's plan is fitted to the baby while
    /// it is on, the table's while off. On until the parent turns it off; a
    /// free parent never sees it, and the mode reads it only when entitled.
    ///
    /// On the simulator `-BBFitPlan on|off` stands in for the stored value
    /// for one launch and never writes the switch; a tap on the switch is
    /// stored but changes no mode while the lever holds. The mode the lever
    /// gives is mirrored like any other, so a later launch without it starts
    /// from that mode until the store answers. The widget never reads the
    /// switch: it reads the plan's mode the app mirrors.
    var fitsPlan: Bool {
        let stored = defaults.object(forKey: Self.fitsPlanKey) as? Bool
        #if targetEnvironment(simulator)
        return Self.fitsPlan(stored: stored, launch: RuntimeTarget.isExtension ? nil : Self.fitPlanLever)
        #else
        return Self.fitsPlan(stored: stored, launch: nil)
        #endif
    }

    /// The launch lever wins, then the stored switch; on by default.
    static func fitsPlan(stored: Bool?, launch: Bool?) -> Bool {
        launch ?? stored ?? true
    }

    #if targetEnvironment(simulator)
    /// Read once: a lever is a launch argument, it does not change mid-run.
    private static let fitPlanLever: Bool? = {
        guard let raw = UserDefaults.standard.string(forKey: "BBFitPlan") else { return nil }
        guard let value = ReleaseFlag.resolve(argument: raw, default: true) else {
            fatalError("-BBFitPlan \(raw) is not on or off")
        }
        return value
    }()
    #endif

    func setFitsPlan(_ isOn: Bool) {
        defaults.set(isOn, forKey: Self.fitsPlanKey)
    }

    /// A lapse moved the plan back to the table's and Home has not shown its
    /// one notice yet. Stored, because the lapse itself is seen once, by the
    /// answer that reports it, and the notice can come after a process end.
    var isLapseNoticeDue: Bool { defaults.bool(forKey: Self.lapseNoticeKey) }

    func setLapseNoticeDue(_ due: Bool) {
        if due {
            defaults.set(true, forKey: Self.lapseNoticeKey)
        } else {
            defaults.removeObject(forKey: Self.lapseNoticeKey)
        }
    }

    // MARK: Hint dismissals

    /// "Until tomorrow": the hint stays away for the rest of `day` (the sleep
    /// day it was dismissed on, as the plan names it).
    func dismissUntilTomorrow(_ hint: String, day: Date, calendar: Calendar = .current) {
        var map = dismissedUntil
        map[hint] = calendar.startOfDay(for: day).timeIntervalSince1970
        defaults.set(map, forKey: Self.dismissedUntilKey)
    }

    /// "Don't show such": hidden until the parent brings it back from the
    /// schedule screen's hidden hints.
    func hide(_ hint: String) {
        defaults.set(Array(hiddenHints.union([hint])).sorted(), forKey: Self.hiddenKey)
    }

    func unhide(_ hint: String) {
        defaults.set(Array(hiddenHints.subtracting([hint])).sorted(), forKey: Self.hiddenKey)
    }

    /// Back as if never dismissed: neither for the day nor for good.
    func clearDismissal(_ hint: String) {
        unhide(hint)
        var map = dismissedUntil
        map[hint] = nil
        defaults.set(map, forKey: Self.dismissedUntilKey)
    }

    var hiddenHints: Set<String> {
        Set(defaults.stringArray(forKey: Self.hiddenKey) ?? [])
    }

    func isDismissed(_ hint: String, on day: Date, calendar: Calendar = .current) -> Bool {
        if hiddenHints.contains(hint) { return true }
        guard let stamp = dismissedUntil[hint] else { return false }
        return calendar.isDate(Date(timeIntervalSince1970: stamp), inSameDayAs: day)
    }

    private var dismissedUntil: [String: Double] {
        defaults.dictionary(forKey: Self.dismissedUntilKey) as? [String: Double] ?? [:]
    }

    // MARK: New age

    /// The corrected age, in months, of the last new-age message this phone
    /// showed for the baby (or of the first plan it showed).
    func newAgeReference(babyID: UUID) -> Int? {
        defaults.object(forKey: Self.newAgeKey(babyID)) as? Int
    }

    /// The first plan sets the reference; later calls leave it alone.
    func startNewAgeReference(babyID: UUID, month: Int) {
        guard newAgeReference(babyID: babyID) == nil else { return }
        defaults.set(month, forKey: Self.newAgeKey(babyID))
    }

    /// Called only once the message was on screen: a message never seen is
    /// shown again.
    func markNewAgeShown(babyID: UUID, month: Int) {
        defaults.set(month, forKey: Self.newAgeKey(babyID))
    }

    // MARK: Keys

    /// Every key below starts with it, so a reset can find them all.
    static let keyPrefix = "bb.sleepPlan."

    private static func key(_ kind: ReminderKind, _ field: String) -> String {
        keyPrefix + "reminder.\(kind.rawValue).\(field)"
    }

    private static let ownRemindersKey = keyPrefix + "ownReminders"
    private static let earlierKey = keyPrefix + "earlier.minutes"
    private static let balanceKey = keyPrefix + "balance.on"
    private static let fitsPlanKey = keyPrefix + "fitsPlan"
    private static let lapseNoticeKey = keyPrefix + "lapseNoticeDue"
    private static let dismissedUntilKey = keyPrefix + "hints.dismissedUntil"
    private static let hiddenKey = keyPrefix + "hints.hidden"

    private static func newAgeKey(_ babyID: UUID) -> String {
        keyPrefix + "newAge.reference." + babyID.uuidString
    }
}
