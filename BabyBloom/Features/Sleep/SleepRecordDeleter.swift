import SwiftData
import SwiftUI

/// Deleting one sleep record: the question first where there is one, the
/// Undo line after, and Undo itself. The Sleep screen (and Home's sheet around
/// it) and Recent activity delete from their lists with it, and the logging
/// block cancels the running sleep with it on Home and on the Sleep screen.
/// With the day plan off a delete is 1.4.0's: at once, with nothing after it.
@MainActor
@Observable
final class SleepRecordDeleter {
    enum Question: Equatable {
        case delete(SleepPiece)
        case cancelTimer(SleepPiece)
        case undoRefused(SleepPiece)
    }

    /// Kept after its alert has gone, so the title does not blank during the
    /// dismiss animation. `isAsking` alone says whether it is up.
    private(set) var question: Question?
    var isAsking = false
    /// The last deleted record, while its line is on screen.
    private(set) var deleted: SleepRecordSnapshot?
    /// The record Undo has just brought back, for VoiceOver's focus.
    private(set) var restoredID: UUID?

    private let dayPlanOn: Bool

    init(dayPlanOn: Bool = DayPlanFlag.isOn) {
        self.dayPlanOn = dayPlanOn
    }

    func request(_ entry: SleepEntry, now: Date = AppClock.now, in context: ModelContext) {
        guard dayPlanOn else {
            TimerActions.delete(sleeps: [entry], in: context)
            return
        }
        let piece = SleepPiece(entry)
        switch SleepRecordDeletion.step(end: entry.endTime, now: now) {
        case .cancelsTimer: ask(.cancelTimer(piece))
        case .asks: ask(.delete(piece))
        case .immediate: delete(piece.id, in: context)
        }
    }

    /// The block's "Cancel Sleep". Its menu can stay open while the sleep is
    /// stopped elsewhere, and a finished record is not deleted from there.
    func requestCancel(_ id: UUID, in context: ModelContext) {
        guard let entry = TimerActions.sleep(id: id, in: context), entry.isActive else { return }
        ask(.cancelTimer(SleepPiece(entry)))
    }

    /// The answer to the question on screen. By id: the record can have been
    /// stopped or deleted elsewhere while the alert was up.
    func confirm(_ question: Question, in context: ModelContext) {
        switch question {
        case .delete(let piece):
            delete(piece.id, in: context)
        case .cancelTimer(let piece):
            // Stopped from the Lock Screen meanwhile, it is a finished record,
            // and the alert spoke of a timer: it stays.
            guard let entry = TimerActions.sleep(id: piece.id, in: context), entry.isActive else { return }
            TimerActions.delete(sleeps: [entry], in: context)
            dropLine()
        case .undoRefused:
            break
        }
    }

    func undo(in context: ModelContext) {
        guard let deleted else { return }
        if let other = TimerActions.restore(deleted, in: context) {
            ask(.undoRefused(other))
        } else {
            restoredID = deleted.id
            self.deleted = nil
        }
    }

    /// The restored row has had its time to take the focus. Kept, its id would
    /// move the focus there again each time the row comes back on screen.
    func forgetRestoredRow() {
        restoredID = nil
    }

    /// The parent left the screen, cancelled the timer or deleted the whole
    /// list: an older record's Undo would seem to bring those back.
    func dropLine() {
        deleted = nil
        restoredID = nil
    }

    /// The line for the list, in the deleted record's place.
    func undoSlot(in context: ModelContext) -> BBHistoryUndo? {
        deleted.map { record in
            BBHistoryUndo(id: record.id, date: record.start,
                          line: BBUndoLine(text: "sleeprecord.deleted".l, undoTitle: "sleeprecord.undo".l,
                                           undoIdentifier: "sleep.undo") { self.undo(in: context) })
        }
    }

    private func ask(_ question: Question) {
        self.question = question
        isAsking = true
    }

    private func delete(_ id: UUID, in context: ModelContext) {
        guard let entry = TimerActions.sleep(id: id, in: context) else { return }
        let snapshot = SleepRecordSnapshot(entry, among: TimerActions.sleepPieces(in: context))
        TimerActions.delete(sleeps: [entry], in: context)
        restoredID = nil
        deleted = snapshot
    }
}

extension View {
    /// The questions and the refused Undo of `deleter`, for the screen's root.
    func sleepDeletionAlerts(_ deleter: SleepRecordDeleter, in context: ModelContext) -> some View {
        modifier(SleepDeletionAlerts(deleter: deleter, context: context))
    }
}

private struct SleepDeletionAlerts: ViewModifier {
    @Bindable var deleter: SleepRecordDeleter
    let context: ModelContext

    func body(content: Content) -> some View {
        content
            .alert(title, isPresented: $deleter.isAsking, presenting: deleter.question) { question in
                switch question {
                case .delete:
                    Button("button.delete".l, role: .destructive) { deleter.confirm(question, in: context) }
                    Button("button.cancel".l, role: .cancel) {}
                case .cancelTimer:
                    Button("sleeplog.cancel".l, role: .destructive) { deleter.confirm(question, in: context) }
                    // Not `button.cancel`: beside that button it would say the opposite.
                    Button("sleeplog.cancel_keep".l, role: .cancel) {}
                case .undoRefused:
                    Button("button.close".l, role: .cancel) {}
                }
            } message: { question in
                switch question {
                case .delete(let piece): Text(SleepRecordMessage(deleting: piece).body)
                case .cancelTimer: Text("sleeplog.cancel_body".l)
                case .undoRefused(let other): Text(SleepRecordMessage(undoRefusedBy: other, now: AppClock.now).body)
                }
            }
            // Here, not in the row: the list's range can leave the row out.
            .task(id: deleter.restoredID) {
                guard deleter.restoredID != nil else { return }
                try? await Task.sleep(for: .seconds(2 * SavedRowCueModel.focusDelay))
                guard !Task.isCancelled else { return }
                deleter.forgetRestoredRow()
            }
    }

    private var title: String {
        switch deleter.question {
        case .delete(let piece): SleepRecordMessage(deleting: piece).title
        case .cancelTimer: "sleeplog.cancel_title".l
        case .undoRefused(let other): SleepRecordMessage(undoRefusedBy: other, now: AppClock.now).title
        case nil: ""
        }
    }
}
