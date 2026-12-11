import Foundation

/// What the sleep reminders screen offers and what its changes save: the lead
/// times each plan reminder can take and the parent's own reminders, at most
/// five, in the order of the day.
enum SleepRemindersEdit {
    typealias Kind = SleepPlanDeviceSettings.ReminderKind
    typealias Own = SleepPlanDeviceSettings.OwnReminder

    /// Before a planned wake the lead stops at 15 minutes: a longer one could
    /// come before a short nap has even begun.
    static func choices(_ kind: Kind) -> [Int] {
        kind == .beforeWake ? [5, 10, 15] : [5, 10, 15, 20, 30, 45, 60]
    }

    /// A saved lead outside the list (an older build's, or one set before the
    /// list changed) is offered as it is, so the picker never shows a value
    /// it cannot select.
    static func choices(_ kind: Kind, saved: Int) -> [Int] {
        let list = choices(kind)
        return list.contains(saved) ? list : (list + [saved]).sorted()
    }

    /// The plan in use has naps today: with none (no naps in the schedule, a
    /// fit with none, or an age past the table), only the bedtime reminder
    /// can come.
    static func hasNaps(row: SleepUsualRow?, schedule: SleepSchedule, fit: SleepFit?) -> Bool {
        row != nil && SleepBasePlan.make(row: row, schedule: schedule, fit: fit).napCount > 0
    }

    // MARK: Permission

    enum Notice: Equatable { case none, notAsked, refused }

    /// Until iOS's answer has been read there is no notice: "not asked yet"
    /// would show for a moment before a known answer replaced it.
    static func notice(state: NotificationPermission.State, isRead: Bool) -> Notice {
        guard isRead else { return .none }
        switch state {
        case .notAsked: return .notAsked
        case .denied: return .refused
        case .allowed: return .none
        }
    }

    // MARK: Own reminders

    static func canAdd(_ list: [Own]) -> Bool {
        list.count < SleepPlanDeviceSettings.ownReminderLimit
    }

    /// By time of day; the same time keeps the order they were added in.
    static func sorted(_ list: [Own]) -> [Own] {
        list.enumerated().sorted { ($0.element.minutes, $0.offset) < ($1.element.minutes, $1.offset) }.map(\.element)
    }

    /// The saved reminder replaced in place or a new one added; nil when a
    /// new one would be the sixth.
    static func saving(_ reminder: Own, in list: [Own]) -> [Own]? {
        var list = list
        if let index = list.firstIndex(where: { $0.id == reminder.id }) {
            list[index] = reminder
        } else {
            guard canAdd(list) else { return nil }
            list.append(reminder)
        }
        return sorted(list)
    }

    static func deleting(_ id: UUID, from list: [Own]) -> [Own] {
        list.filter { $0.id != id }
    }

    /// A text of spaces alone would come as an empty notification.
    static func canSave(text: String) -> Bool {
        !trimmed(text).isEmpty
    }

    static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// A new reminder starts at the next full hour.
    static func newMinutes(now: Date, calendar: Calendar) -> Int {
        (calendar.component(.hour, from: now) + 1) % 24 * 60
    }
}
