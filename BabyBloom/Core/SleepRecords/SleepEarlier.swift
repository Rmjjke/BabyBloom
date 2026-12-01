import Foundation

/// The "N min ago" rows of the "Earlier…" sheets.
enum SleepEarlier {
    /// Shortest first. A wake leaves out the times at or before its sleep's
    /// start, by whole minutes: the rows show none of the timer's seconds.
    /// - Parameter start: the running sleep's; nil when falling asleep.
    static func rows(_ minutes: [Int], after start: Date?, now: Date) -> [Int] {
        minutes.sorted().filter { ago in
            guard let start else { return true }
            return SleepRecordCheck.minute(time(ago, before: now)) > SleepRecordCheck.minute(start)
        }
    }

    static func time(_ minutes: Int, before now: Date) -> Date {
        now.addingTimeInterval(-Double(minutes) * 60)
    }
}
