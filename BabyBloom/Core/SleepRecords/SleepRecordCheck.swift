import Foundation

/// A sleep about to be saved, from whichever screen.
struct SleepRecordDraft: Equatable, Sendable {
    enum End: Equatable, Sendable {
        /// nil: a time the clocks skip.
        case at(Date?)
        /// The baby is still asleep: saved without an end.
        case open
    }

    /// The record being edited, which never overlaps itself; nil for a new one.
    var id: UUID?
    /// nil: a time the clocks skip.
    var start: Date?
    var end: End
    var type: SleepEntry.SleepType
}

enum SleepRecordField: Equatable, Sendable { case start, end }

/// Why a sleep is not saved as it stands. `length` alone can be confirmed.
enum SleepRecordProblem: Equatable, Sendable {
    case skippedTime(SleepRecordField)
    case futureTime(SleepRecordField)
    case overlap(SleepPiece, SleepRecordField)
    case length(minutes: Int, SleepRecordField)
    /// A finished sleep that ends in the minute it began: a form opens with
    /// both times at now, so one tap on Save would store "0 min".
    case noLength

    /// The time to go back to.
    var field: SleepRecordField {
        switch self {
        case .skippedTime(let field), .futureTime(let field),
             .overlap(_, let field), .length(_, let field): field
        case .noLength: .end
        }
    }
}

/// The one check over every sleep a parent saves. Pure: every entry passes
/// its draft and the records, and shows the problem that comes back.
enum SleepRecordCheck {
    /// The first problem, in the order: skipped time, future time, overlap,
    /// no length, length. nil when the draft can be saved as it is.
    /// - Parameters:
    ///   - saneMinutes: the longest length saved without asking; nil when the
    ///     age is unknown, and then no length is asked about.
    ///   - refusesNoLength: a form's save; a timer stopped in its first
    ///     minute is still a sleep that happened.
    static func problem(with draft: SleepRecordDraft, among records: [SleepPiece],
                        saneMinutes: Int?, refusesNoLength: Bool = true, now: Date) -> SleepRecordProblem? {
        guard let start = draft.start else { return .skippedTime(.start) }
        var end: Date?
        if case .at(let time) = draft.end {
            guard let time else { return .skippedTime(.end) }
            // The End picker shows no time before Start, and neither is one saved.
            end = max(start, time)
        }
        if start > now { return .futureTime(.start) }
        if let end, end > now { return .futureTime(.end) }

        if let other = overlapped(start: start, end: end, ignoring: draft.id.map { [$0] } ?? [],
                                  among: records) {
            // Back to the time that is inside the other sleep, or, where the
            // draft covers it whole, to the end that ran over it.
            let startIsInside = minute(start) >= minute(other.start)
            return .overlap(other, end == nil || startIsInside ? .start : .end)
        }

        if refusesNoLength, let end, minute(end) <= minute(start) { return .noLength }

        let length = Int((end ?? now).timeIntervalSince(start)) / 60
        if let saneMinutes, length > saneMinutes {
            return .length(minutes: length, end == nil ? .start : .end)
        }
        return nil
    }

    /// The sleep to name among those that share time with `start..<end` (nil:
    /// still running): the running one, otherwise the earliest.
    ///
    /// Whole minutes are compared: a timer stores its seconds and a form shows
    /// none, so a sleep begun in the minute another ended in must not read as
    /// an overlap nobody can see. A stored record of no length (a double tap)
    /// blocks nothing; a draft of none inside another sleep is still refused.
    static func overlapped(start: Date, end: Date?, ignoring ids: Set<UUID>,
                           among records: [SleepPiece]) -> SleepPiece? {
        let from = minute(start)
        let to = end.map { minute(max(start, $0)) } ?? .distantFuture
        let hits = records.filter { record in
            guard !ids.contains(record.id) else { return false }
            let otherFrom = minute(record.start)
            let otherTo = record.end.map { minute(max(record.start, $0)) } ?? .distantFuture
            return otherFrom < otherTo && from < otherTo && otherFrom < to
        }
        return hits.first(where: \.isRunning) ?? hits.min { $0.start < $1.start }
    }

    /// The times to store for a draft that passed: where it meets another
    /// sleep inside one minute, it takes that sleep's exact second, so the two
    /// touch and do not overlap by seconds no form shows. An end in the
    /// start's own minute is not joined; it moves only when the start passes it.
    static func aligned(start: Date, end: Date?, ignoring id: UUID?,
                        among records: [SleepPiece]) -> (start: Date, end: Date?) {
        let others = records.filter { $0.id != id && $0.start < ($0.end ?? .distantFuture) }
        let before = others.compactMap(\.end).filter { $0 > start && minute($0) == minute(start) }.max()
        let alignedStart = before ?? start
        guard let end else { return (alignedStart, nil) }
        let after = others.map(\.start)
            .filter { $0 < end && $0 >= alignedStart && minute($0) == minute(end) && minute($0) > minute(start) }
            .min()
        return (alignedStart, max(alignedStart, after ?? end))
    }

    /// The table's sane length for the age at the sleep's start; its last row
    /// past the table's range, as Home's sleep target reads it.
    static func saneMinutes(type: SleepEntry.SleepType, birthDate: Date, gestationalWeeks: Int?,
                            start: Date) -> Int {
        let month = SleepUsualTable.correctedAgeMonths(birthDate: birthDate, gestationalWeeks: gestationalWeeks,
                                                       now: start)
        let row = SleepUsualTable.rows[min(month, SleepUsualTable.lastMonth)]
        switch type {
        case .nap: return row.saneNap
        case .night: return row.saneNight
        }
    }

    /// `date` without its seconds.
    static func minute(_ date: Date) -> Date {
        Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 60).rounded(.down) * 60)
    }
}

/// What a delete of a sleep record does first.
enum SleepRecordDeletion: Equatable, Sendable {
    /// Running: cancelling the timer, which nothing brings back.
    case cancelsTimer
    /// Ended long ago: asks, then deletes with Undo.
    case asks
    /// Deleted at once, with Undo.
    case immediate

    static let asksAfter: TimeInterval = 5 * 3600

    static func step(end: Date?, now: Date) -> SleepRecordDeletion {
        guard let end else { return .cancelsTimer }
        return now.timeIntervalSince(end) > asksAfter ? .asks : .immediate
    }
}

/// A deleted sleep record with every field, for Undo. The delete itself is
/// real and immediate: an app closed with the line on screen has deleted it.
struct SleepRecordSnapshot: Equatable, Sendable {
    let id: UUID
    let start: Date
    let end: Date?
    let type: SleepEntry.SleepType
    let location: SleepEntry.SleepLocation?
    let notes: String?
    let createdAt: Date
    /// Records that already shared its time when it was deleted (1.4.0 could
    /// store such a pair), as they were then. They do not keep it from coming
    /// back unless an edit has since made them take more.
    let alreadyOverlapped: [SleepPiece]

    init(_ entry: SleepEntry, among records: [SleepPiece]) {
        id = entry.id
        start = entry.startTime
        end = entry.endTime
        type = entry.type
        location = entry.location
        notes = entry.notes
        createdAt = entry.createdAt
        alreadyOverlapped = records.filter {
            SleepRecordCheck.overlapped(start: entry.startTime, end: entry.endTime,
                                        ignoring: [entry.id], among: [$0]) != nil
        }
    }

    /// The sleep that has taken its time since the delete, if any.
    func timeTaken(among records: [SleepPiece]) -> SleepPiece? {
        // Inside its old times, not equal to them: a running one can have stopped.
        let unchanged = records.filter { record in
            alreadyOverlapped.contains { old in
                old.id == record.id && old.start <= record.start
                    && (record.end ?? .distantFuture) <= (old.end ?? .distantFuture)
            }
        }
        return SleepRecordCheck.overlapped(start: start, end: end,
                                           ignoring: Set(unchanged.map(\.id)).union([id]), among: records)
    }

    func makeEntry() -> SleepEntry {
        let entry = SleepEntry(startTime: start, type: type, location: location)
        entry.id = id
        entry.endTime = end
        entry.notes = notes
        entry.createdAt = createdAt
        return entry
    }
}
