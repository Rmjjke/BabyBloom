import XCTest
@testable import BabyBloom

/// The plan fitted to the baby: the figures read from the full
/// days, the fitted row they give, the fitted day of `SleepBasePlan` and the
/// one value the strip and the mark come from.
final class SleepFitTests: XCTestCase {

    private func row(_ month: Int) -> SleepUsualRow { SleepUsualTable.row(month: month)! }

    private func plan(_ month: Int, wake: Int? = nil, bedtime: Int? = nil, napCount: Int? = nil,
                      fit: SleepFit? = nil) -> SleepBasePlan {
        let row = row(month)
        return SleepBasePlan.make(row: row, wakeMinutes: wake ?? row.defaultWake,
                                  bedtimeMinutes: bedtime ?? row.defaultBedtime, napCount: napCount, fit: fit)
    }

    /// Full days shaped like `plan`, with the windows after the first and the
    /// naps moved by the given minutes, and the last window set when given.
    private func days(_ count: Int, like plan: SleepBasePlan, windows moved: Int = 0, naps napsMoved: Int = 0,
                      lastWindow: Int? = nil) -> [SleepDayShape] {
        var windows = plan.windows.enumerated().map { $0.offset == 0 ? $0.element.minutes : $0.element.minutes + moved }
        if let lastWindow { windows[windows.count - 1] = lastWindow }
        return Array(repeating: SleepDayShape(windows: windows, naps: plan.naps.map { $0.minutes + napsMoved }),
                     count: count)
    }

    /// A day of `n` naps of an hour with 2½ hours awake around each.
    private func counted(_ n: Int) -> SleepDayShape {
        SleepDayShape(windows: Array(repeating: 150, count: n + 1), naps: Array(repeating: 60, count: n))
    }

    private func fit(counts: [Int]) -> SleepFit { SleepFit.read(shapes: counts.map(counted))! }

    // MARK: Weights, trust, median

    func testTheWeightFollowsTheFullDays() {
        XCTAssertEqual((0...9).map(SleepFit.weight(fullDays:)), [0, 0.30, 0.45, 0.60, 0.65, 0.70, 0.75, 0.80, 0.80, 0.80])
        // What is usual for the age never weighs under 0.20.
        XCTAssertLessThanOrEqual(SleepFit.weights.max()!, 0.80)
    }

    func testTheDaySleepTrustFollowsTheAge() {
        XCTAssertEqual([0, 3, 4, 11, 12, 35].map(SleepFit.trust(month:)), [1.0, 1.0, 0.75, 0.75, 0.6, 0.6])
    }

    func testAnEvenMedianIsTheMeanOfTheMiddlesHalvesUp() {
        XCTAssertEqual(SleepFit.median([3, 1, 2]), 2)
        XCTAssertEqual(SleepFit.median([10, 20]), 15)
        XCTAssertEqual(SleepFit.median([1, 2]), 2)
    }

    /// A position's median comes from the days with that count only; the day
    /// sleep from every full day, once there are three.
    func testThePositionsComeFromTheDaysOfTheSameCount() {
        let twos = [SleepDayShape(windows: [100, 120, 140], naps: [60, 90]),
                    SleepDayShape(windows: [110, 130, 150], naps: [70, 100]),
                    SleepDayShape(windows: [120, 140, 160], naps: [80, 110])]
        let three = SleepDayShape(windows: [90, 90, 90, 90], naps: [40, 40, 40])
        let fit = SleepFit.read(shapes: twos + [three])!

        XCTAssertEqual(fit.fullDays, 4)
        XCTAssertEqual(fit.recentCounts, [2, 2, 2, 3])
        XCTAssertEqual(fit.positions[2], SleepFit.Positions(windows: [110, 130, 150], naps: [70, 100], days: 3))
        XCTAssertEqual(fit.positions[3], SleepFit.Positions(windows: [90, 90, 90, 90], naps: [40, 40, 40], days: 1))
        // Day sleeps 150, 170, 190 and 120.
        XCTAssertEqual(fit.daySleepMedian, 160)
        XCTAssertNil(SleepFit.read(shapes: Array(twos.prefix(2)))!.daySleepMedian)
        XCTAssertNil(SleepFit.read(shapes: []))
    }

    // MARK: The nap count

    func testTheCountNeedsTwoDaysAndIsTheMedianOfTheLastFive() {
        let row = row(9), day = 13 * 60
        XCTAssertNil(fit(counts: [3]).napCount(row: row, dayMinutes: day, tableCount: 2))
        XCTAssertEqual(fit(counts: [3, 3]).napCount(row: row, dayMinutes: day, tableCount: 2), 3)
        // The last five of seven: 3, 3, 2, 2, 2.
        XCTAssertEqual(fit(counts: [3, 3, 3, 3, 2, 2, 2]).napCount(row: row, dayMinutes: day, tableCount: 3), 2)
    }

    func testOfTwoMiddlesTheCountTakesTheOneNearerTheTables() {
        let row = row(9), day = 13 * 60
        XCTAssertEqual(fit(counts: [2, 3]).napCount(row: row, dayMinutes: day, tableCount: 2), 2)
        XCTAssertEqual(fit(counts: [2, 3]).napCount(row: row, dayMinutes: day, tableCount: 3), 3)
    }

    /// Held to the band ± 1 (9 months: 2–3, so 1–4), then to a count the day
    /// holds, stepping toward the table's.
    func testTheCountStaysInTheBandAndInsideTheDay() {
        let row = row(9)
        XCTAssertEqual(fit(counts: [5, 5]).napCount(row: row, dayMinutes: 1020, tableCount: 3), 4)
        XCTAssertEqual(fit(counts: [5, 5]).napCount(row: row, dayMinutes: 780, tableCount: 2), 3)
        XCTAssertEqual(fit(counts: [1, 1]).napCount(row: row, dayMinutes: 690, tableCount: 2), 1)
        XCTAssertEqual(fit(counts: [1, 1]).napCount(row: row, dayMinutes: 780, tableCount: 2), 2)
        for counts in [[1, 1], [5, 5], [3, 3]] {
            let count = fit(counts: counts).napCount(row: row, dayMinutes: 780, tableCount: 2)!
            XCTAssertTrue(row.dayRange(napCount: count)!.contains(780), "\(counts)")
        }
    }

    /// The automatic transition moves the plan; the parent's count wins.
    func testTheFittedCountIsThePlansUnlessTheParentSetOne() {
        let fit = fit(counts: [3, 3, 3])
        XCTAssertEqual(plan(9, wake: 420, bedtime: 1200).napCount, 2)
        XCTAssertEqual(plan(9, wake: 420, bedtime: 1200, fit: fit).napCount, 3)
        XCTAssertEqual(plan(9, wake: 420, bedtime: 1200, napCount: 2, fit: fit).napCount, 2)
    }

    // MARK: By construction

    /// No fit, a fit of no full day, or one day of a count the plan never
    /// takes (no positions at the plan's count, too few days for a count, no
    /// day-sleep target) is the table's plan, at every age and on the
    /// schedules a parent can set.
    func testWithoutFullDaysThePlanIsTheTables() {
        let empty = SleepFit(fullDays: 0, recentCounts: [], positions: [:], daySleepMedian: nil)
        let otherCount = SleepFit(fullDays: 1, recentCounts: [9],
                                  positions: [9: .init(windows: Array(repeating: 100, count: 10),
                                                       naps: Array(repeating: 60, count: 9), days: 1)],
                                  daySleepMedian: nil)
        var rng = SplitMix64(seed: 1)
        for month in 0...SleepUsualTable.lastMonth {
            XCTAssertEqual(plan(month, fit: empty), plan(month), "month \(month)")
            XCTAssertEqual(plan(month, fit: otherCount), plan(month), "month \(month), another count")
            for _ in 0..<50 {
                let wake = Int.random(in: SleepScheduleLimits.wake, using: &rng)
                let bedtime = Int.random(in: SleepScheduleLimits.bedtimes(wakeMinutes: wake)!, using: &rng)
                let count: Int? = Bool.random(using: &rng) ? nil : Int.random(in: 0...6, using: &rng)
                XCTAssertEqual(plan(month, wake: wake, bedtime: bedtime, napCount: count, fit: empty),
                               plan(month, wake: wake, bedtime: bedtime, napCount: count),
                               "month \(month) \(wake)–\(bedtime) \(String(describing: count))")
            }
        }
    }

    /// A baby whose days are the table's own gets the table's plan.
    func testDaysLikeTheTablesGiveTheTablesPlan() {
        for month in 0...SleepUsualTable.lastMonth {
            let table = plan(month)
            guard table.napCountFits else { continue }
            XCTAssertEqual(plan(month, fit: SleepFit.read(shapes: days(7, like: table))), table, "month \(month)")
        }
    }

    // MARK: The fitted day

    /// The first window stays the table's; every target is within the
    /// table's ± 10 minutes before the day is scaled.
    func testTheFirstWindowIsNeverFittedAndTargetsAreHeld() {
        let table = plan(6)
        let fit = SleepFit.read(shapes: days(7, like: table, windows: -40, naps: 40))!
        let targets = SleepFittedRow(row: row(6), fit: fit).targets(over: table)
        XCTAssertEqual(targets.windows[0], table.windows[0].minutes)
        for (target, usual) in zip(targets.windows + targets.naps, (table.windows + table.naps).map(\.minutes)) {
            XCTAssertLessThanOrEqual(abs(target - usual), SleepFit.heldWithin)
        }
        let fitted = plan(6, fit: fit)
        XCTAssertNotEqual(fitted, table)
        XCTAssertEqual(fitted.windows[0], table.windows[0])
    }

    /// A seeded week generator: random ages, schedules inside the schedule's limits,
    /// counts around the age's band and lengths around and past its limits.
    /// No window of a day that holds its count is over the cap or under the
    /// shortest, every nap stays inside the age's lengths, the first window
    /// is the table's, and without a fitted count a later bedtime never gives
    /// fewer naps. It also reports the largest distance between the fitted
    /// day and the table's for the same schedule and count.
    func testNoWindowIsOverTheCapAfterTheFit() {
        var rng = SplitMix64(seed: 270)
        // The farthest a fitted length lands from the table's, without and with a day-sleep target.
        var farthest = [false: (nap: 0, window: 0), true: (nap: 0, window: 0)], checked = 0
        for _ in 0..<500 {
            let month = Int.random(in: 0...SleepUsualTable.lastMonth, using: &rng)
            let row = row(month)
            let wake = Int.random(in: SleepScheduleLimits.wake, using: &rng)
            let bedtime = Int.random(in: SleepScheduleLimits.bedtimes(wakeMinutes: wake)!, using: &rng)
            let shapes = (0..<Int.random(in: 1...7, using: &rng)).map { _ -> SleepDayShape in
                let n = Int.random(in: max(1, row.naps.lowerBound - 1)...(row.naps.upperBound + 1), using: &rng)
                return SleepDayShape(
                    windows: (0...n).map { _ in
                        Int.random(in: (row.shortestWindow - 30)...(row.windowCap + 60), using: &rng) },
                    naps: (0..<n).map { _ in
                        Int.random(in: max(5, row.shortNap - 20)...(row.longestNap + 30), using: &rng) })
            }
            let fit = SleepFit.read(shapes: shapes)!
            let fitted = plan(month, wake: wake, bedtime: bedtime, fit: fit)
            let context = "month \(month) \(wake)–\(bedtime) \(shapes)"
            XCTAssertEqual(fitted.windows.map(\.minutes).reduce(0, +) + fitted.daySleepMinutes, bedtime - wake, context)

            if fit.recentCounts.count < SleepFit.countNeeds, bedtime + 15 <= SleepScheduleLimits.bedtimes(wakeMinutes: wake)!.upperBound {
                XCTAssertLessThanOrEqual(fitted.napCount,
                                         plan(month, wake: wake, bedtime: bedtime + 15, fit: fit).napCount, context)
            }
            guard fitted.napCountFits else { continue }
            checked += 1
            for window in fitted.windows {
                XCTAssertTrue((row.shortestWindow...row.windowCap).contains(window.minutes), context)
            }
            for nap in fitted.naps {
                XCTAssertTrue((row.shortNap...row.longestNap).contains(nap.minutes), context)
            }
            let table = plan(month, wake: wake, bedtime: bedtime, napCount: fitted.napCount)
            XCTAssertEqual(fitted.windows.first, table.windows.first, context)
            let target = fit.daySleepMedian != nil
            for (a, b) in zip(fitted.naps, table.naps) {
                farthest[target]!.nap = max(farthest[target]!.nap, abs(a.minutes - b.minutes))
            }
            for (a, b) in zip(fitted.windows, table.windows) {
                farthest[target]!.window = max(farthest[target]!.window, abs(a.minutes - b.minutes))
            }
        }
        print("SleepFit distance from the table's plan over \(checked) days: under 3 full days naps \(farthest[false]!.nap) min, windows \(farthest[false]!.window) min; from 3 days naps \(farthest[true]!.nap) min, windows \(farthest[true]!.window) min")
        XCTAssertGreaterThan(checked, 300)
    }

    /// The first window is fixed, so only the later windows take what the
    /// day sleep leaves: 06:30–23:30 at 4 months on 4 naps of 45 min would
    /// ask 669 minutes of 4 windows with a cap of 165 if the day sleep were
    /// held as though every window were free.
    func testALowDaySleepTargetLeavesNoWindowOverTheCap() {
        let table = plan(4, wake: 390, bedtime: 1410)
        XCTAssertEqual(table.napCount, 4)
        let fit = SleepFit.read(shapes: Array(repeating: SleepDayShape(windows: Array(repeating: 168, count: 5),
                                                                       naps: Array(repeating: 45, count: 4)), count: 7))!
        let fitted = plan(4, wake: 390, bedtime: 1410, fit: fit)
        XCTAssertTrue(fitted.napCountFits)
        XCTAssertEqual(fitted.napCount, 4)
        XCTAssertLessThan(fitted.daySleepMinutes, table.daySleepMinutes)
        XCTAssertTrue(fitted.windows.allSatisfy { $0.minutes <= row(4).windowCap }, "\(fitted.windows.map(\.minutes))")
    }

    // MARK: The source's cases

    /// 3:00 awake before the night on 2 days at 4 months: the plan never
    /// asks more than the cap of 2:45.
    func testTwoDaysOfThreeHourLastWindowsStayUnderTheCap() {
        let table = plan(4)
        let fitted = plan(4, fit: SleepFit.read(shapes: days(2, like: table, lastWindow: 180)))
        XCTAssertTrue(fitted.napCountFits)
        XCTAssertTrue(fitted.windows.allSatisfy { $0.minutes <= 165 }, "\(fitted.windows.map(\.minutes))")
        XCTAssertGreaterThan(fitted.windows.last!.minutes, table.windows.last!.minutes)
    }

    /// 2 naps at 7 months with every window over the cap: the count is not
    /// taken, or the day it gives has no window over the cap.
    func testTwoNapsWithLongWindowsGiveNoWindowOverTheCap() {
        let row = row(7), table = plan(7)
        let shapes = Array(repeating: SleepDayShape(windows: Array(repeating: row.windowCap + 30, count: 3),
                                                    naps: [60, 60]), count: 2)
        let fitted = plan(7, fit: SleepFit.read(shapes: shapes))
        XCTAssertTrue(fitted.napCount == table.napCount
                      || fitted.windows.allSatisfy { $0.minutes <= row.windowCap },
                      "\(fitted.napCount) naps, windows \(fitted.windows.map(\.minutes))")
        if fitted.napCountFits {
            XCTAssertTrue(fitted.windows.allSatisfy { $0.minutes <= row.windowCap })
        }
    }

    // MARK: The strip and the mark

    func testTheStripAndTheMarkComeFromOneValue() {
        let steps = (0...3).map { SleepFitStatus(fullDays: $0, differsFromTable: true) }
        XCTAssertEqual(steps.map(\.strip), [.logSleeps, .counted(1), .counted(2), nil])
        XCTAssertEqual(steps.map(\.showsMark), [false, false, false, true])
        XCTAssertFalse(SleepFitStatus(fullDays: 7, differsFromTable: false).showsMark)
        XCTAssertNil(SleepFitStatus(fullDays: 7, differsFromTable: true).strip)
    }
}
