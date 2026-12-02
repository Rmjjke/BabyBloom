import Foundation

/// The plan of a day before the day has happened: from the age's row and the
/// parent's schedule only, wake → window → nap → … → window → bedtime.
///
/// Pure: no store, no clock. Times are minutes from local midnight, the same
/// as the schedule, so a plan means the same clock times on any day;
/// `Slot.interval(on:calendar:)` puts one on a date.
struct SleepBasePlan: Equatable, Sendable {
    /// A stretch of the day, in minutes from midnight.
    struct Slot: Equatable, Sendable {
        let start: Int
        let end: Int

        var minutes: Int { end - start }

        /// The slot on a calendar day. Built from clock times, so the 23- and
        /// 25-hour days of a DST change keep the plan's clock times.
        func interval(on day: Date, calendar: Calendar = .current) -> DateInterval? {
            guard let from = Self.date(start, on: day, calendar: calendar),
                  let to = Self.date(end, on: day, calendar: calendar), to >= from else { return nil }
            return DateInterval(start: from, end: to)
        }

        /// A time on the day before is negative: 20:00 of the evening before is -240.
        static func date(_ minutes: Int, on day: Date, calendar: Calendar) -> Date? {
            // Rounded down, so the clock part stays in 0..<1440.
            let days = minutes >= 0 ? minutes / 1440 : -((-minutes + 1439) / 1440)
            let clock = minutes - days * 1440
            guard let base = calendar.date(byAdding: .day, value: days, to: calendar.startOfDay(for: day)) else { return nil }
            return calendar.date(bySettingHour: clock / 60, minute: clock % 60, second: 0, of: base)
        }
    }

    let wakeMinutes: Int
    let bedtimeMinutes: Int
    /// The wake windows in order, one more than the naps; empty on a night-only plan.
    let windows: [Slot]
    let naps: [Slot]
    let daySleepMinutes: Int
    /// Whether the count fits the day within the age's limits. Always true for
    /// "Auto" when the schedule fits; false for a parent's count that cannot
    /// fit, which the plan still lays out as asked.
    let napCountFits: Bool

    var napCount: Int { naps.count }
    var isNightOnly: Bool { naps.isEmpty }

    /// The plan for a schedule; `row == nil` is a baby past the table's range.
    static func make(row: SleepUsualRow?, schedule: SleepSchedule) -> SleepBasePlan {
        make(row: row, wakeMinutes: schedule.wakeMinutes, bedtimeMinutes: schedule.bedtimeMinutes,
             napCount: schedule.napCount)
    }

    /// - Parameter napCount: the parent's count, `nil` for "Auto". A 0 means
    ///   "No naps" and gives the same plan as a baby past the table.
    static func make(row: SleepUsualRow?, wakeMinutes: Int, bedtimeMinutes: Int, napCount: Int?) -> SleepBasePlan {
        let day = bedtimeMinutes - wakeMinutes
        guard let row, napCount != 0, day > 0 else {
            return SleepBasePlan(wakeMinutes: wakeMinutes, bedtimeMinutes: bedtimeMinutes,
                                 windows: [], naps: [], daySleepMinutes: 0, napCountFits: true)
        }
        let naps = max(1, napCount ?? autoNapCount(row: row, dayMinutes: day))
        let fits = row.dayRange(napCount: naps)?.contains(day) ?? false

        // Day sleep takes what the usual windows leave, kept inside its range;
        // a count whose range is empty (a parent's count only) gets the end
        // nearest the day's sleep range.
        let sleep: Int
        if let range = row.daySleepRange(napCount: naps) {
            sleep = min(max(day - (naps + 1) * row.usualWindow, range.lowerBound), range.upperBound)
        } else {
            sleep = naps * row.shortNap > row.daySleep.upperBound ? naps * row.shortNap : naps * row.longestNap
        }
        // Never more sleep than the day can hold with a minute for each window.
        let daySleep = min(sleep, max(0, day - (naps + 1)))
        let windows = windowLengths(row: row, awakeMinutes: day - daySleep, napCount: naps)
        let napLengths = napLengths(row: row, wakeMinutes: wakeMinutes, windows: windows,
                                    daySleepMinutes: daySleep)

        var windowSlots: [Slot] = [], napSlots: [Slot] = []
        var clock = wakeMinutes
        for i in 0..<windows.count {
            windowSlots.append(Slot(start: clock, end: clock + windows[i]))
            clock += windows[i]
            if i < napLengths.count {
                napSlots.append(Slot(start: clock, end: clock + napLengths[i]))
                clock += napLengths[i]
            }
        }
        return SleepBasePlan(wakeMinutes: wakeMinutes, bedtimeMinutes: bedtimeMinutes,
                             windows: windowSlots, naps: napSlots, daySleepMinutes: daySleep, napCountFits: fits)
    }

    /// "Auto": the count of the age's band whose average window, with the
    /// usual day sleep, is closest to the usual window. A count that fits
    /// wins over one that does not; ties go to the usual count, then the
    /// lower one. Measured at the usual day sleep so, inside the schedule
    /// limits, a later bedtime never gives fewer naps (a day shorter than the
    /// usual day sleep, possible only past them, does not keep that order).
    static func autoNapCount(row: SleepUsualRow, dayMinutes day: Int) -> Int {
        var best: (key: (Int, Double, Int, Int), count: Int)?
        for n in row.naps where row.daySleepRange(napCount: n) != nil {
            let fits = row.dayRange(napCount: n)!.contains(day)
            let window = Double(day - row.usualDay) / Double(n + 1)
            let key = (fits ? 0 : 1, abs(window - Double(row.usualWindow)), abs(n - row.usualNaps), n)
            if best == nil || key < best!.key { best = (key, n) }
        }
        return best?.count ?? row.usualNaps
    }

    /// The windows grow toward the evening around their average, as far as
    /// the usual spread and the hard limits allow; they sum to the awake time.
    static func windowLengths(row: SleepUsualRow, awakeMinutes: Int, napCount n: Int) -> [Int] {
        let average = Double(awakeMinutes) / Double(n + 1)
        let spread = max(0, min(Double(row.longestUsualWindow - row.usualWindow),
                                average - Double(row.shortestWindow),
                                Double(row.windowCap) - average))
        let first = average - spread
        let step: Double = 2 * spread / Double(n)
        let lengths: [Double] = (0...n).map { first + step * Double($0) }
        return apportion(lengths, total: awakeMinutes)
    }

    /// The naps share the day sleep by weight: the one nearest 13:00 is the
    /// main nap and gets more, the last of three or more is a short bridge to
    /// bedtime; each stays inside the age's short and longest nap.
    static func napLengths(row: SleepUsualRow, wakeMinutes: Int, windows: [Int], daySleepMinutes: Int) -> [Int] {
        let n = windows.count - 1
        guard n > 0 else { return [] }
        // Where the naps would sit with equal lengths decides which is the main one.
        let even = Double(daySleepMinutes) / Double(n)
        var clock = Double(wakeMinutes)
        var middles: [Double] = []
        for i in 0..<n {
            clock += Double(windows[i])
            middles.append(clock + even / 2)
            clock += even
        }
        let main = middles.indices.min { abs(middles[$0] - 780) < abs(middles[$1] - 780) }!
        let weights = (0..<n).map { i -> Double in
            if i == main { return 1.5 }
            if n >= 3 && i == n - 1 { return 0.6 }
            return 1.0
        }
        let low = Double(min(row.shortNap, daySleepMinutes / n))
        let high = Double(max(row.longestNap, (daySleepMinutes + n - 1) / n))
        // The one share per weight unit that fills the day sleep exactly.
        func filled(_ unit: Double) -> [Double] { weights.map { min(max($0 * unit, low), high) } }
        var lower = 0.0, upper = high / weights.min()! + 1
        for _ in 0..<100 {
            let mid = (lower + upper) / 2
            if filled(mid).reduce(0, +) < Double(daySleepMinutes) { lower = mid } else { upper = mid }
        }
        return apportion(filled(upper), total: daySleepMinutes)
    }

    /// Whole minutes that sum to `total`: each value rounded down, and the
    /// minutes left over go to the latest values that had a fraction. A value
    /// never moves by a minute or more, so whole-minute limits hold, and a
    /// rising sequence stays rising.
    static func apportion(_ values: [Double], total: Int) -> [Int] {
        let snapped = values.map { abs($0 - $0.rounded()) < 1e-6 ? $0.rounded() : $0 }
        var result = snapped.map { Int($0.rounded(.down)) }
        var left = total - result.reduce(0, +)
        for i in snapped.indices.reversed() where left > 0 && snapped[i] != snapped[i].rounded() {
            result[i] += 1
            left -= 1
        }
        if !result.isEmpty { result[result.count - 1] += left }
        return result
    }
}

extension SleepUsualRow {
    /// The day sleep `n` naps can have: inside the age's day range and
    /// reachable with naps between the short and the longest. `nil` when the
    /// two do not overlap.
    func daySleepRange(napCount n: Int) -> ClosedRange<Int>? {
        let low = max(daySleep.lowerBound, n * shortNap)
        let high = min(daySleep.upperBound, n * longestNap)
        return low <= high ? low...high : nil
    }

    /// The day lengths, wake to bedtime, that `n` naps fit with every window
    /// between the shortest and the cap.
    func dayRange(napCount n: Int) -> ClosedRange<Int>? {
        guard let sleep = daySleepRange(napCount: n) else { return nil }
        return ((n + 1) * shortestWindow + sleep.lowerBound)...((n + 1) * windowCap + sleep.upperBound)
    }
}
