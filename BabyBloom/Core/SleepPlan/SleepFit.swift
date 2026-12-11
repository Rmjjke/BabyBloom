import Foundation

/// The baby's own figures, read from the full days of the history
/// window: the recent nap counts, the medians at each position of the days
/// with one count, and the median day sleep. Pure. It reads only days
/// before today, so it is one value for a day; it is never stored.
///
/// What the plan takes from it is `SleepFittedRow`'s business.
struct SleepFit: Equatable, Sendable {
    /// The medians at each position of the full days with one nap count, in
    /// minutes: n + 1 windows and n naps.
    struct Positions: Equatable, Sendable {
        let windows: [Int]
        let naps: [Int]
        /// The full days with this count: the positions weigh by `weight(fullDays:)` for them.
        let days: Int
    }

    let fullDays: Int
    /// The nap counts of the last `countDays` full days at most, oldest first.
    let recentCounts: [Int]
    let positions: [Int: Positions]
    /// The median day sleep, once there are `daySleepNeeds` full days.
    let daySleepMedian: Int?

    /// The count is the median of this many recent full days at most,
    /// and needs `countNeeds` of them.
    static let countDays = 5
    static let countNeeds = 2
    /// The personal day-sleep target needs this many full days.
    static let daySleepNeeds = 3
    /// A median is held to the table's value ± this, in minutes.
    static let heldWithin = 10

    /// The baby's weight, by full days 0, 1 … 7 and more: the table never weighs under 0.20.
    static let weights: [Double] = [0, 0.30, 0.45, 0.60, 0.65, 0.70, 0.75, 0.80]

    static func weight(fullDays: Int) -> Double {
        weights[min(max(0, fullDays), weights.count - 1)]
    }

    /// How far the day-sleep target follows the baby, by age.
    static func trust(month: Int) -> Double {
        month < 4 ? 1.0 : (month < 12 ? 0.75 : 0.6)
    }

    /// nil with no full day: the plan is then the table's.
    static func read(_ days: [SleepHistoryDay]) -> SleepFit? {
        read(shapes: days.filter(\.isFull).sorted { $0.day.date < $1.day.date }.compactMap(\.shape))
    }

    /// - Parameter shapes: the full days, oldest first.
    static func read(shapes: [SleepDayShape]) -> SleepFit? {
        guard !shapes.isEmpty else { return nil }
        var positions: [Int: Positions] = [:]
        for (count, group) in Dictionary(grouping: shapes, by: \.napCount) {
            positions[count] = Positions(windows: (0...count).map { i in median(group.map { $0.windows[i] }) },
                                         naps: (0..<count).map { i in median(group.map { $0.naps[i] }) },
                                         days: group.count)
        }
        return SleepFit(fullDays: shapes.count, recentCounts: shapes.suffix(countDays).map(\.napCount),
                        positions: positions,
                        daySleepMedian: shapes.count >= daySleepNeeds ? median(shapes.map(\.daySleep)) : nil)
    }

    /// The automatic nap transition: the median of the recent counts
    /// (of two middles, the one nearer the table's), held to the age's band
    /// ± 1, which is inside the parent's own limits. A count the day cannot hold steps
    /// toward the table's, as a plan's own count is kept inside the day.
    /// nil before `countNeeds` full days.
    func napCount(row: SleepUsualRow, dayMinutes day: Int, tableCount: Int) -> Int? {
        guard recentCounts.count >= Self.countNeeds else { return nil }
        let sorted = recentCounts.sorted()
        let lower = sorted[(sorted.count - 1) / 2], upper = sorted[sorted.count / 2]
        var count = abs(lower - tableCount) <= abs(upper - tableCount) ? lower : upper
        count = min(max(count, max(1, row.naps.lowerBound - 1)), row.naps.upperBound + 1)
        while count != tableCount, !(row.dayRange(napCount: count)?.contains(day) ?? false) {
            count += count < tableCount ? 1 : -1
        }
        return count
    }

    /// The middle value; of an even count, the mean of the two middles,
    /// halves up.
    static func median(_ values: [Int]) -> Int {
        let sorted = values.sorted()
        let middle = sorted.count / 2
        guard sorted.count % 2 == 0 else { return sorted[middle] }
        return Int((Double(sorted[middle - 1] + sorted[middle]) / 2).rounded())
    }
}

/// The row the fitted plan is laid from: the table's row unchanged, plus the
/// baby's targets by position and for the day's sleep. With no fit the
/// targets are the table's own, so the plan is the table's by construction.
struct SleepFittedRow: Equatable, Sendable {
    let row: SleepUsualRow
    let fit: SleepFit?

    /// The windows and naps the baby's plan aims at, over the table's plan
    /// for the same day and count. The first window after the wake is the
    /// table's; every other one, and each nap, moves toward the baby's median
    /// at its position, held to the table's ± `heldWithin`, by the fit's weight
    /// for the full days with that count.
    func targets(over table: SleepBasePlan) -> (windows: [Int], naps: [Int]) {
        let windows = table.windows.map(\.minutes), naps = table.naps.map(\.minutes)
        guard let medians = fit?.positions[naps.count] else { return (windows, naps) }
        let weight = SleepFit.weight(fullDays: medians.days)
        func toward(_ usual: Int, _ median: Int) -> Int {
            let held = min(max(median, usual - SleepFit.heldWithin), usual + SleepFit.heldWithin)
            return usual + Int((weight * Double(held - usual)).rounded())
        }
        return ([windows[0]] + zip(windows.dropFirst(), medians.windows.dropFirst()).map(toward),
                zip(naps, medians.naps).map(toward))
    }

    /// The day sleep the baby's plan aims at: from `daySleepNeeds` full days,
    /// the table's moved toward the baby's median by the fit's weight times
    /// the trust for the age; before that, the table's.
    func daySleepTarget(over table: SleepBasePlan) -> Int {
        guard let fit, let median = fit.daySleepMedian else { return table.daySleepMinutes }
        let weight = SleepFit.weight(fullDays: fit.fullDays) * SleepFit.trust(month: row.month)
        return table.daySleepMinutes + Int((weight * Double(median - table.daySleepMinutes)).rounded())
    }
}

/// What the parent is told about the fit, from one value. The strip
/// counts full days and goes at 3; the mark shows only once the strip is
/// gone and the fitted plan differs from the table's. Nothing here says
/// "ready": the planned times keep their "≈" at every step.
struct SleepFitStatus: Equatable, Sendable {
    enum Strip: Equatable, Sendable {
        case logSleeps
        case counted(Int)
    }

    /// The full days after which the strip is gone.
    static let stripDays = 3

    let fullDays: Int
    let differsFromTable: Bool

    var strip: Strip? {
        switch fullDays {
        case ..<1: .logSleeps
        case ..<Self.stripDays: .counted(fullDays)
        default: nil
        }
    }

    var showsMark: Bool { strip == nil && differsFromTable }
}
