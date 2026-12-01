import Foundation

/// What is usual for a baby's sleep at each month of corrected age, 0 to 36:
/// the one table every sleep threshold of the day plan reads.
///
/// Typed in by hand from `teamdocs/content/sleep-usual-table.md`, block for
/// block and row for row; a test parses that file and fails when the two
/// differ, so a number is changed there first, with its reason, and then
/// here. Every time is in minutes.
enum SleepUsualTable {
    /// The `windows` block: the wake windows of an anchor month.
    struct WindowsRow: Equatable, Sendable {
        let month, shortest, usual, longestUsual, cap: Int
        let weak: Bool
    }

    /// The `day-night` block: the day and night ranges and the default times.
    struct DayNightRow: Equatable, Sendable {
        let month: Int
        let daySleep: ClosedRange<Int>
        let usualDay: Int
        let night: ClosedRange<Int>
        let usualNight, defaultWake, defaultBedtime: Int
        let weak: Bool
    }

    /// The `lengths` block: the lengths that ask a question or send a reminder.
    struct LengthsRow: Equatable, Sendable {
        let month, longestNap, shortNap, lateStart, saneNap, saneNight, dayReminder, nightReminder: Int
        let weak: Bool
    }

    /// The `steps` block: the nap band and total sleep by whole months.
    struct StepsRow: Equatable, Sendable {
        let months: ClosedRange<Int>
        let naps: ClosedRange<Int>
        let usualNaps: Int
        let totalHours: ClosedRange<Int>
        let weak: Bool
    }

    private static func hm(_ hours: Int, _ minutes: Int = 0) -> Int { hours * 60 + minutes }

    static let windows: [WindowsRow] = [
        WindowsRow(month: 0, shortest: hm(0, 40), usual: hm(1, 5), longestUsual: hm(1, 15), cap: hm(1, 30), weak: true),
        WindowsRow(month: 1, shortest: hm(0, 45), usual: hm(1, 15), longestUsual: hm(1, 30), cap: hm(1, 45), weak: true),
        WindowsRow(month: 2, shortest: hm(1), usual: hm(1, 30), longestUsual: hm(1, 50), cap: hm(2), weak: true),
        WindowsRow(month: 3, shortest: hm(1, 15), usual: hm(1, 55), longestUsual: hm(2, 15), cap: hm(2, 30), weak: true),
        WindowsRow(month: 4, shortest: hm(1, 30), usual: hm(2), longestUsual: hm(2, 30), cap: hm(2, 45), weak: false),
        WindowsRow(month: 6, shortest: hm(1, 45), usual: hm(2, 30), longestUsual: hm(3), cap: hm(3, 30), weak: false),
        WindowsRow(month: 9, shortest: hm(2, 15), usual: hm(3, 25), longestUsual: hm(3, 45), cap: hm(4, 30), weak: false),
        WindowsRow(month: 12, shortest: hm(2, 45), usual: hm(3, 30), longestUsual: hm(4, 30), cap: hm(6), weak: false),
        WindowsRow(month: 18, shortest: hm(3), usual: hm(5, 20), longestUsual: hm(5, 45), cap: hm(6, 15), weak: false),
        WindowsRow(month: 24, shortest: hm(4, 30), usual: hm(5, 30), longestUsual: hm(6), cap: hm(6, 30), weak: false),
        WindowsRow(month: 36, shortest: hm(4, 45), usual: hm(5, 40), longestUsual: hm(6, 15), cap: hm(6, 45), weak: false),
    ]

    static let dayNight: [DayNightRow] = [
        DayNightRow(month: 0, daySleep: hm(5)...hm(8), usualDay: hm(7), night: hm(7)...hm(10), usualNight: hm(8, 30),
                    defaultWake: hm(7), defaultBedtime: hm(22, 30), weak: true),
        DayNightRow(month: 1, daySleep: hm(4, 15)...hm(6, 45), usualDay: hm(6, 30), night: hm(7)...hm(10), usualNight: hm(8, 30),
                    defaultWake: hm(7), defaultBedtime: hm(22, 30), weak: true),
        DayNightRow(month: 2, daySleep: hm(3, 45)...hm(6, 15), usualDay: hm(5, 45), night: hm(8)...hm(10, 30), usualNight: hm(9, 15),
                    defaultWake: hm(7), defaultBedtime: hm(21, 45), weak: true),
        DayNightRow(month: 3, daySleep: hm(3, 30)...hm(5, 45), usualDay: hm(4, 30), night: hm(9)...hm(11), usualNight: hm(10),
                    defaultWake: hm(7), defaultBedtime: hm(21), weak: true),
        DayNightRow(month: 4, daySleep: hm(3)...hm(5, 30), usualDay: hm(4), night: hm(9, 15)...hm(11, 15), usualNight: hm(10, 15),
                    defaultWake: hm(7), defaultBedtime: hm(20, 45), weak: false),
        DayNightRow(month: 6, daySleep: hm(2, 15)...hm(4, 30), usualDay: hm(3, 15), night: hm(10, 15)...hm(11, 45), usualNight: hm(10, 45),
                    defaultWake: hm(7), defaultBedtime: hm(20, 15), weak: false),
        DayNightRow(month: 9, daySleep: hm(1, 45)...hm(3, 45), usualDay: hm(2, 45), night: hm(10, 30)...hm(12), usualNight: hm(11),
                    defaultWake: hm(7), defaultBedtime: hm(20), weak: false),
        DayNightRow(month: 12, daySleep: hm(1, 30)...hm(3, 15), usualDay: hm(2, 15), night: hm(11)...hm(12, 30), usualNight: hm(11, 15),
                    defaultWake: hm(7), defaultBedtime: hm(19, 45), weak: false),
        DayNightRow(month: 18, daySleep: hm(1, 30)...hm(2, 45), usualDay: hm(2), night: hm(11)...hm(12, 15), usualNight: hm(11, 15),
                    defaultWake: hm(7), defaultBedtime: hm(19, 45), weak: false),
        DayNightRow(month: 24, daySleep: hm(1, 15)...hm(2, 15), usualDay: hm(1, 45), night: hm(10, 45)...hm(12, 15), usualNight: hm(11, 15),
                    defaultWake: hm(7), defaultBedtime: hm(19, 45), weak: false),
        DayNightRow(month: 36, daySleep: hm(1, 15)...hm(2), usualDay: hm(1, 30), night: hm(10, 45)...hm(12), usualNight: hm(11, 15),
                    defaultWake: hm(7, 15), defaultBedtime: hm(20), weak: false),
    ]

    static let lengths: [LengthsRow] = [
        LengthsRow(month: 0, longestNap: hm(3), shortNap: hm(0, 30), lateStart: hm(0, 20), saneNap: hm(5), saneNight: hm(14),
                   dayReminder: hm(3, 30), nightReminder: hm(10, 30), weak: true),
        LengthsRow(month: 1, longestNap: hm(3), shortNap: hm(0, 30), lateStart: hm(0, 20), saneNap: hm(5), saneNight: hm(14),
                   dayReminder: hm(3, 30), nightReminder: hm(10, 30), weak: true),
        LengthsRow(month: 2, longestNap: hm(3), shortNap: hm(0, 30), lateStart: hm(0, 20), saneNap: hm(5), saneNight: hm(14),
                   dayReminder: hm(3, 30), nightReminder: hm(11), weak: true),
        LengthsRow(month: 3, longestNap: hm(2, 30), shortNap: hm(0, 30), lateStart: hm(0, 20), saneNap: hm(5), saneNight: hm(14),
                   dayReminder: hm(3), nightReminder: hm(11, 30), weak: true),
        LengthsRow(month: 4, longestNap: hm(2, 30), shortNap: hm(0, 40), lateStart: hm(0, 25), saneNap: hm(4), saneNight: hm(14),
                   dayReminder: hm(3), nightReminder: hm(11, 45), weak: false),
        LengthsRow(month: 6, longestNap: hm(2, 30), shortNap: hm(0, 40), lateStart: hm(0, 25), saneNap: hm(4), saneNight: hm(14),
                   dayReminder: hm(3), nightReminder: hm(12, 15), weak: false),
        LengthsRow(month: 9, longestNap: hm(2, 30), shortNap: hm(0, 40), lateStart: hm(0, 30), saneNap: hm(4), saneNight: hm(14),
                   dayReminder: hm(3), nightReminder: hm(12, 30), weak: false),
        LengthsRow(month: 12, longestNap: hm(3), shortNap: hm(0, 45), lateStart: hm(0, 30), saneNap: hm(4), saneNight: hm(14),
                   dayReminder: hm(3, 30), nightReminder: hm(13), weak: false),
        LengthsRow(month: 18, longestNap: hm(3), shortNap: hm(0, 45), lateStart: hm(0, 30), saneNap: hm(4), saneNight: hm(14),
                   dayReminder: hm(3, 30), nightReminder: hm(12, 45), weak: false),
        LengthsRow(month: 24, longestNap: hm(3), shortNap: hm(0, 45), lateStart: hm(0, 30), saneNap: hm(4), saneNight: hm(14),
                   dayReminder: hm(3, 30), nightReminder: hm(12, 45), weak: false),
        LengthsRow(month: 36, longestNap: hm(2, 30), shortNap: hm(0, 45), lateStart: hm(0, 30), saneNap: hm(4), saneNight: hm(14),
                   dayReminder: hm(3), nightReminder: hm(12, 30), weak: false),
    ]

    static let steps: [StepsRow] = [
        StepsRow(months: 0...0, naps: 6...8, usualNaps: 7, totalHours: 14...17, weak: true),
        StepsRow(months: 1...1, naps: 5...7, usualNaps: 6, totalHours: 14...17, weak: true),
        StepsRow(months: 2...2, naps: 4...6, usualNaps: 5, totalHours: 14...17, weak: true),
        StepsRow(months: 3...3, naps: 4...5, usualNaps: 4, totalHours: 14...17, weak: true),
        StepsRow(months: 4...4, naps: 3...4, usualNaps: 4, totalHours: 12...16, weak: false),
        StepsRow(months: 5...6, naps: 3...4, usualNaps: 3, totalHours: 12...16, weak: false),
        StepsRow(months: 7...7, naps: 2...3, usualNaps: 3, totalHours: 12...16, weak: false),
        StepsRow(months: 8...9, naps: 2...3, usualNaps: 2, totalHours: 12...16, weak: false),
        StepsRow(months: 10...11, naps: 2...2, usualNaps: 2, totalHours: 12...16, weak: false),
        StepsRow(months: 12...14, naps: 1...2, usualNaps: 2, totalHours: 11...14, weak: false),
        StepsRow(months: 15...17, naps: 1...2, usualNaps: 1, totalHours: 11...14, weak: false),
        StepsRow(months: 18...35, naps: 1...1, usualNaps: 1, totalHours: 11...14, weak: false),
        StepsRow(months: 36...36, naps: 1...1, usualNaps: 1, totalHours: 10...13, weak: false),
    ]

    /// The last month the table has a row for; above it the plan is night only.
    static let lastMonth = 36

    /// Every month's row, built once: anchors as typed, the months between by
    /// the table's own rule.
    static let rows: [SleepUsualRow] = (0...lastMonth).map(makeRow)

    /// The row of a month of corrected age; nil above the table's range.
    static func row(month: Int) -> SleepUsualRow? {
        guard month <= lastMonth else { return nil }
        return rows[max(0, month)]
    }

    /// Home's sleep target in minutes: the usual night and the usual day of
    /// the age's row, the last row past the table. «Auto» (nil) plans naps.
    static func dailyTargetMinutes(correctedAgeMonths: Int, napCount: Int?) -> Int {
        rows[min(max(correctedAgeMonths, 0), lastMonth)].dailyTargetMinutes(napCount: napCount)
    }

    /// The row for a baby on a day: its age corrected for prematurity (to two
    /// years), in whole months at `now`.
    static func row(birthDate: Date, gestationalWeeks: Int?, now: Date) -> SleepUsualRow? {
        row(month: correctedAgeMonths(birthDate: birthDate, gestationalWeeks: gestationalWeeks, now: now))
    }

    static func correctedAgeMonths(birthDate: Date, gestationalWeeks: Int?, now: Date) -> Int {
        let corrected = Baby.correctedBirthDate(birthDate: birthDate, gestationalWeeks: gestationalWeeks, now: now)
        return max(0, Baby.months(from: corrected, to: now))
    }

    /// Halves up, to a step in minutes.
    static func rounded(_ value: Double, to step: Int) -> Int {
        Int((value / Double(step) + 0.5).rounded(.down)) * step
    }

    private static func makeRow(month: Int) -> SleepUsualRow {
        let step = steps.first { $0.months.contains(month) }!
        if let i = windows.firstIndex(where: { $0.month == month }) {
            let w = windows[i], d = dayNight[i], l = lengths[i]
            return SleepUsualRow(month: month,
                                 shortestWindow: w.shortest, usualWindow: w.usual,
                                 longestUsualWindow: w.longestUsual, windowCap: w.cap,
                                 daySleep: d.daySleep, usualDay: d.usualDay, night: d.night, usualNight: d.usualNight,
                                 defaultWake: d.defaultWake, defaultBedtime: d.defaultBedtime,
                                 longestNap: l.longestNap, shortNap: l.shortNap, lateStart: l.lateStart,
                                 saneNap: l.saneNap, saneNight: l.saneNight,
                                 dayReminder: l.dayReminder, nightReminder: l.nightReminder,
                                 naps: step.naps, usualNaps: step.usualNaps, totalHours: step.totalHours,
                                 weakEvidence: step.weak, interpolated: false)
        }
        // A month between two anchors: a straight line by month, halves up.
        let hi = windows.firstIndex { $0.month > month }!
        let lo = hi - 1
        let share = Double(month - windows[lo].month) / Double(windows[hi].month - windows[lo].month)
        func line(_ a: Int, _ b: Int, step: Int = 5) -> Int {
            rounded(Double(a) + share * Double(b - a), to: step)
        }
        let (w0, w1) = (windows[lo], windows[hi])
        let (d0, d1) = (dayNight[lo], dayNight[hi])
        let (l0, l1) = (lengths[lo], lengths[hi])
        let wake = line(d0.defaultWake, d1.defaultWake, step: 15)
        let bedtime = line(d0.defaultBedtime, d1.defaultBedtime, step: 15)
        let night = line(d0.night.lowerBound, d1.night.lowerBound)...line(d0.night.upperBound, d1.night.upperBound)
        let longestNap = line(l0.longestNap, l1.longestNap)
        return SleepUsualRow(month: month,
                             shortestWindow: line(w0.shortest, w1.shortest), usualWindow: line(w0.usual, w1.usual),
                             longestUsualWindow: line(w0.longestUsual, w1.longestUsual), windowCap: line(w0.cap, w1.cap),
                             daySleep: line(d0.daySleep.lowerBound, d1.daySleep.lowerBound)...line(d0.daySleep.upperBound, d1.daySleep.upperBound),
                             usualDay: line(d0.usualDay, d1.usualDay),
                             night: night,
                             // No line of its own, so it cannot disagree with the default times.
                             usualNight: 1440 - (bedtime - wake),
                             defaultWake: wake, defaultBedtime: bedtime,
                             longestNap: longestNap, shortNap: l0.shortNap, lateStart: line(l0.lateStart, l1.lateStart),
                             saneNap: l0.saneNap, saneNight: l0.saneNight,
                             dayReminder: longestNap + 30, nightReminder: night.upperBound + 30,
                             naps: step.naps, usualNaps: step.usualNaps, totalHours: step.totalHours,
                             weakEvidence: step.weak, interpolated: true)
    }
}

/// One month of the table, every time in minutes.
struct SleepUsualRow: Equatable, Sendable {
    let month: Int

    /// Shortest and cap are the hard limits of a planned window; the usual
    /// window is what the plan aims at; the longest usual triggers nothing.
    let shortestWindow, usualWindow, longestUsualWindow, windowCap: Int

    let daySleep: ClosedRange<Int>
    let usualDay: Int
    /// For information: the parent's schedule has its own limits.
    let night: ClosedRange<Int>
    let usualNight: Int
    let defaultWake, defaultBedtime: Int

    let longestNap, shortNap, lateStart, saneNap, saneNight: Int
    /// The "still sleeping?" reminder lengths, by day and at night.
    let dayReminder, nightReminder: Int

    /// The counts "Auto" chooses from, and the one it picks on the default day.
    let naps: ClosedRange<Int>
    let usualNaps: Int
    /// For information; one number for Home is `dailyTargetMinutes`.
    let totalHours: ClosedRange<Int>

    /// Under 4 months the rows are practice, not consensus.
    let weakEvidence: Bool
    /// Built from the anchors around it, not typed in.
    let interpolated: Bool

    static let firstMonthWithNoNaps = 12

    /// The parent may set "No naps" from 12 months.
    var allowsNoNaps: Bool { month >= Self.firstMonthWithNoNaps }

    /// The day's sleep target: the usual day and the usual night, or the
    /// usual night alone with "No naps".
    func dailyTargetMinutes(napCount: Int?) -> Int {
        napCount == 0 ? usualNight : usualDay + usualNight
    }
}
