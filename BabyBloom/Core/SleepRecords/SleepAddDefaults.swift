import Foundation

/// The times the Add Sleep sheet opens with when no caller handed one in.
///
/// Both times at now asked for two changes on every sleep logged after it
/// ended, so Woke up is now and Fell asleep is the age's usual nap before it.
enum SleepAddDefaults {
    static let step = 5

    /// The usual nap of an age's table row, rounded down to `step` minutes: the
    /// usual day sleep shared by the usual nap count. The oldest rows that
    /// have no nap, and the ages past the table, take the nap of the oldest
    /// row that has one. Read from the age's row, never from the parent's
    /// schedule, so "No naps" there does not change it.
    static func napMinutes(month: Int) -> Int {
        let source: SleepUsualRow?
        if let row = SleepUsualTable.row(month: month), row.usualNaps > 0 {
            source = row
        } else {
            source = SleepUsualTable.rows.last { $0.usualNaps > 0 }
        }
        guard let source else { return 0 }
        return source.usualDay / source.usualNaps / step * step
    }

    /// - Parameters:
    ///   - handedStart: a time handed in by a card or a notice; it stands.
    ///   - handedEnd: likewise.
    ///   - lastSleepEnd: the end of the last logged sleep; Fell asleep is never
    ///     before it, or the new sleep would overlap the old one.
    static func times(now: Date, month: Int, lastSleepEnd: Date?, stillAsleep: Bool,
                      handedStart: Date? = nil, handedEnd: Date? = nil) -> (start: Date, end: Date) {
        let end = handedEnd ?? now
        if let handedStart { return (handedStart, end) }
        guard !stillAsleep else { return (now, end) }
        var start = now.addingTimeInterval(-TimeInterval(napMinutes(month: month) * 60))
        // A sleep that ended after that moment leaves less room: start where
        // it ended, never after now.
        if let lastSleepEnd, lastSleepEnd > start { start = min(lastSleepEnd, now) }
        return (start, end)
    }
}
