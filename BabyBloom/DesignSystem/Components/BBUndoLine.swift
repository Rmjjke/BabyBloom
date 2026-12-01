import SwiftUI

/// What a deleted row leaves in its place: what happened, and an undo. It has
/// no time limit; the screen that shows it takes it away. The geometry is the
/// weekly card's hidden line, which keeps its own words and behaviour.
struct BBUndoLine: View {
    let text: String
    let undoTitle: String
    let undoIdentifier: String
    let onUndo: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @AccessibilityFocusState private var textFocused: Bool

    var body: some View {
        Group {
            if typeSize >= .accessibility1 {
                stacked
            } else {
                // One line while both fit whole, else the button under the text.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        sentence.fixedSize()
                        Spacer(minLength: BBTheme.Spacing.md)
                        undo.fixedSize()
                    }
                    stacked
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .bbCard()
        .accessibilityElement(children: .contain)
        // The row VoiceOver was on is gone. Late enough for VoiceOver's own
        // move, which would override this one, after a closing alert too.
        .task {
            try? await Task.sleep(for: .seconds(SavedRowCueModel.focusDelay))
            guard !Task.isCancelled else { return }
            textFocused = true
        }
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: 2) {
            sentence.fixedSize(horizontal: false, vertical: true)
            undo
        }
    }

    private var sentence: some View {
        BBTheme.Typography.callout(text)
            .foregroundStyle(BBTheme.Colors.textSecondary)
            .accessibilityFocused($textFocused)
    }

    private var undo: some View {
        Button(action: onUndo) {
            Text(undoTitle)
                .font(BBTheme.Typography.scaled(16, relativeTo: .callout, weight: .semibold))
                .foregroundStyle(BBTheme.Colors.primary)
                // The whole 44-pt frame is the target, VoiceOver's too.
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(undoIdentifier)
    }
}

/// The line a deleted row left in a history list, and where it stands.
struct BBHistoryUndo {
    let id: UUID
    /// The deleted row's date in the list's order.
    let date: Date
    let line: BBUndoLine
}

/// One slot of a history list: a row, or the line a deleted row left.
enum BBHistorySlot<Row: Identifiable>: Identifiable {
    case row(Row)
    case undo(BBHistoryUndo)

    /// Two cases, not one id: the line carries its record's id, and for a
    /// moment after a delete or an undo the list can still hold that row.
    enum ID: Hashable {
        case row(Row.ID)
        case undo(UUID)
    }

    var id: ID {
        switch self {
        case .row(let row): .row(row.id)
        case .undo(let undo): .undo(undo.id)
        }
    }

    /// `rows`, newest first, with the line where the deleted row stood. One
    /// list rather than two around the line: a row that changed lists would
    /// lose its swipe. The line comes on top of `rows`, so no limit counts it.
    static func slots(_ rows: [Row], date: (Row) -> Date, undo: BBHistoryUndo?) -> [BBHistorySlot] {
        var slots = rows.map(BBHistorySlot.row)
        if let undo {
            let index = rows.firstIndex { date($0) < undo.date } ?? rows.count
            slots.insert(.undo(undo), at: index)
        }
        return slots
    }
}
