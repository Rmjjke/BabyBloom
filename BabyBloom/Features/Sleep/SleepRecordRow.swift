import SwiftUI

/// A finished sleep as the form opens it. Values, not the entry: the record
/// can be deleted elsewhere while the form is up.
struct SleepRecordEdit: Identifiable, Equatable {
    let id: UUID
    let start: Date
    let end: Date
    let type: SleepEntry.SleepType
    /// nil for a sleep the timer logged: it has no place until one is chosen.
    let location: SleepEntry.SleepLocation?

    /// nil for a running sleep: its start and type are on its own card.
    init?(_ entry: SleepEntry) {
        guard let end = entry.endTime else { return nil }
        id = entry.id
        start = entry.startTime
        self.end = max(entry.startTime, end)
        type = entry.type
        location = entry.location
    }
}

extension View {
    /// A sleep's row in a list, with the day plan on: one VoiceOver element
    /// that opens a finished record for an edit, and takes the focus when
    /// Undo has just brought it back.
    func sleepRecordRow(_ entry: SleepEntry, deleter: SleepRecordDeleter,
                        onEdit: @escaping (SleepRecordEdit) -> Void) -> some View {
        modifier(SleepRecordRow(id: entry.id, record: SleepRecordEdit(entry),
                                deleter: deleter, onEdit: onEdit))
    }
}

private struct SleepRecordRow: ViewModifier {
    let id: UUID
    let record: SleepRecordEdit?
    let deleter: SleepRecordDeleter
    let onEdit: (SleepRecordEdit) -> Void

    @AccessibilityFocusState private var focused: Bool

    func body(content: Content) -> some View {
        Group {
            if let record {
                // A tap gesture, not a Button: a Button still fires on release
                // after a drag, so the row's swipe never won.
                content
                    .onTapGesture { onEdit(record) }
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { onEdit(record) }
                    .accessibilityHint(Text("sleeprecord.a11y_edit_hint".l))
            } else {
                content.accessibilityElement(children: .combine)
            }
        }
        .accessibilityIdentifier("sleep.record")
        .accessibilityFocused($focused)
        .task(id: deleter.restoredID) {
            guard deleter.restoredID == id else { return }
            // After VoiceOver's own move off the line that has gone.
            try? await Task.sleep(for: .seconds(SavedRowCueModel.focusDelay))
            guard !Task.isCancelled else { return }
            focused = true
        }
    }
}
