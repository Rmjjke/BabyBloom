import SwiftUI

/// The words of every alert about a sleep record. One writer, so the same
/// problem reads the same from every screen.
struct SleepRecordMessage: Equatable {
    let title: String
    let body: String

    init(_ problem: SleepRecordProblem, now: Date) {
        switch problem {
        case .skippedTime:
            title = "sleeprecord.clock_title".l
            body = "sleeprecord.clock_body".l
        case .futureTime:
            title = "sleeprecord.future_title".l
            body = "sleeprecord.future_body".l
        case .overlap(let other, _):
            title = "sleeprecord.overlap_title".l
            body = Self.naming(other, record: "sleeprecord.overlap_body_fmt",
                               timer: "sleeprecord.overlap_timer_body_fmt", now: now)
        case .length(let minutes, _):
            title = "sleeprecord.length_title".l
            body = ReportFormat.sentence("sleeprecord.length_body_fmt".l, value: DurationText.minutes(minutes))
        case .noLength:
            // The length question's words; only "Change the Time" answers it.
            title = "sleeprecord.length_title".l
            body = ReportFormat.sentence("sleeprecord.length_body_fmt".l, value: DurationText.minutes(0))
        }
    }

    /// Undo, when `other` has taken the record's time.
    init(undoRefusedBy other: SleepPiece, now: Date) {
        title = "sleeprecord.undo_title".l
        body = Self.naming(other, record: "sleeprecord.undo_body_fmt",
                           timer: "sleeprecord.undo_timer_body_fmt", now: now)
    }

    /// A delete hours later can hit another day's row: always with its date.
    init(deleting record: SleepPiece) {
        title = "sleeprecord.delete_title".l
        body = Self.name(record, dated: true).shown
    }

    private static func naming(_ other: SleepPiece, record: String, timer: String, now: Date) -> String {
        other.isRunning
            ? ReportFormat.sentence(timer.l, value: SleepPlanText.clock(other.start))
            : ReportFormat.sentence(record.l, value: name(other, now: now).shown)
    }

    /// With the day it began unless that is today.
    static func name(_ record: SleepPiece, now: Date) -> SpokenText {
        name(record, dated: !Calendar.current.isDate(record.start, inSameDayAs: now))
    }

    /// «Nap, 1:20 PM – 2:40 PM», with the day it began where asked. The type
    /// is the one stored, whatever the plan counts the sleep as.
    static func name(_ record: SleepPiece, dated: Bool) -> SpokenText {
        let range = SleepPlanText.clockRange(from: record.start, to: max(record.start, record.end ?? record.start))
        let type = record.type.displayName.l
        func named(_ range: String) -> String {
            dated
                ? String(format: "sleeprecord.record_dated_fmt".l, type, ReportFormat.dayMonth(record.start), range)
                : String(format: "sleeprecord.record_fmt".l, type, range)
        }
        return SpokenText(named(range.shown), spoken: named(range.spoken))
    }
}

extension View {
    /// The alert for a sleep that is not saved as it stands. No button has
    /// the cancel role: going back to the time already saves nothing.
    /// - Parameter problem: left in place after the alert has gone, so the
    ///   title does not blank during the dismiss animation.
    func sleepProblemAlert(_ problem: SleepRecordProblem?, isPresented: Binding<Bool>,
                           onSave: @escaping () -> Void,
                           onChangeTime: @escaping (SleepRecordField) -> Void) -> some View {
        let message = problem.map { SleepRecordMessage($0, now: AppClock.now) }
        return alert(message?.title ?? "", isPresented: isPresented, presenting: problem) { shown in
            if case .length = shown {
                Button("button.save".l) { onSave() }
            }
            Button("sleeprecord.change_time".l) { onChangeTime(shown.field) }
        } message: { shown in
            Text(SleepRecordMessage(shown, now: AppClock.now).body)
        }
    }
}
