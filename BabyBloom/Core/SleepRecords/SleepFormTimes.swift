import Foundation

/// The start and the end in the sleep form, what its pickers allow, and the
/// dates it saves.
///
/// A picker clamps what it shows to its range and never its value, so every
/// range here holds the value it is for: the form shows what it would save.
struct SleepFormTimes: Equatable, Sendable {
    var start: SleepWallTime
    var end: SleepWallTime

    /// The zone the form opened in, kept until it saves. Read again after a
    /// change of zone, a touched time would move and an untouched one not.
    private let timeZone: TimeZone

    init(start: Date, end: Date, timeZone: TimeZone = .current) {
        self.start = SleepWallTime(start, timeZone: timeZone)
        self.end = SleepWallTime(end, timeZone: timeZone)
        self.timeZone = timeZone
    }

    /// Nothing later than now, unless the value already is: a record stored
    /// ahead of the clock.
    func startRange(now: Date) -> PartialRangeThrough<Date> {
        ...max(latestShown(upTo: now), start.shown)
    }

    /// From the start on, which can be an earlier wall time when the clocks
    /// went back during the sleep.
    func endRange(now: Date) -> ClosedRange<Date> {
        min(earliestEndShown(now: now), end.shown)...max(latestShown(upTo: now), end.shown)
    }

    /// Whether a wall time typed into one of the two is one the form's zone
    /// skips: the zone is the form's own, which the view does not hold.
    func isSkipped(_ field: SleepRecordField, shown: Date) -> Bool {
        var probe = field == .start ? start : end
        probe.shown = shown
        return probe.candidates(in: timeZone).isEmpty
    }

    /// Call when the start changes: an end left before it moves to it.
    mutating func keepEndAfterStart(now: Date) {
        let hasSkippedTime = start.candidates(in: timeZone).isEmpty || end.candidates(in: timeZone).isEmpty
        let inOrder = hasSkippedTime ? start.shown <= end.shown : datesInOrder(now: now) != nil
        if !inOrder { end.shown = start.shown }
    }

    /// What Save checks and stores; nil for a time the clocks skip. In a
    /// repeated hour it is the pass that puts the end after the start and
    /// neither after now, where there is one. Otherwise an end after now comes
    /// before one that precedes the start: the check refuses the first, and
    /// would store the second as no sleep at all.
    func resolved(isOpen: Bool, now: Date) -> (start: Date?, end: SleepRecordDraft.End) {
        let starts = dates(start, now: now)
        if isOpen { return (starts.first, .open) }
        if let pair = datesInOrder(now: now) ?? Self.inOrder(starts, end.candidates(in: timeZone)) {
            return (pair.start, .at(pair.end))
        }
        return (starts.first, .at(dates(end, now: now).first))
    }

    /// One of the two, for a sheet that changes it alone; nil for a time the
    /// clocks skip.
    func picked(_ field: SleepRecordField, now: Date) -> Date? {
        switch field {
        case .start:
            return resolved(isOpen: true, now: now).start
        case .end:
            guard case .at(let end) = resolved(isOpen: false, now: now).end else { return nil }
            return end
        }
    }

    private func datesInOrder(now: Date) -> (start: Date, end: Date)? {
        Self.inOrder(dates(start, now: now), dates(end, now: now))
    }

    /// By whole minutes: a stored start keeps seconds that a touched end in
    /// its minute does not have.
    private static func inOrder(_ starts: [Date], _ ends: [Date]) -> (start: Date, end: Date)? {
        for start in starts {
            if let end = ends.first(where: { SleepRecordCheck.minute(start) <= $0 }) { return (start, end) }
        }
        return nil
    }

    /// The candidates up to now, or all of them when every one is ahead.
    private func dates(_ time: SleepWallTime, now: Date) -> [Date] {
        let all = time.candidates(in: timeZone)
        let past = all.filter { $0 <= now }
        return past.isEmpty ? all : past
    }

    /// Now's wall time, or in the second pass of a repeated hour the last
    /// minute of the first, which reads later and has been.
    private func latestShown(upTo now: Date) -> Date {
        let shown = SleepWallTime.shown(now, timeZone: timeZone)
        guard let change = timeZone.nextDaylightSavingTimeTransition(after: now - 86_400),
              change <= now else { return shown }
        return max(shown, SleepWallTime.shown(change - 60, timeZone: timeZone))
    }

    /// The start's wall time, or where the clocks have gone back since, the
    /// one they went back to if it reads earlier.
    private func earliestEndShown(now: Date) -> Date {
        guard let from = start.candidates(in: timeZone).min(),
              let change = timeZone.nextDaylightSavingTimeTransition(after: from),
              change <= now else { return start.shown }
        return min(start.shown, SleepWallTime.shown(change, timeZone: timeZone))
    }
}
