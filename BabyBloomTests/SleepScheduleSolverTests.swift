import XCTest
@testable import BabyBloom

/// The parent's own nap times: the solver keeps every limit of the age on the
/// 5-minute grid, keeps the fixed times, and is nearest the table's plan in
/// lengths; with no answer it names the one time to free.
final class SleepScheduleSolverTests: XCTestCase {

    // MARK: Helpers

    private func row(_ month: Int) throws -> SleepUsualRow { try XCTUnwrap(SleepUsualTable.row(month: month)) }

    /// The table's points at the count, on the grid: what the solver aims at.
    private func tablePoints(_ row: SleepUsualRow, wake: Int, bedtime: Int, naps: Int) -> [Int] {
        let target = SleepScheduleSolver.targets(row: row, wakeMinutes: wake, bedtimeMinutes: bedtime, napCount: naps)
        var clock = wake, points: [Int] = []
        for i in 0..<naps {
            clock += target.windows[i]
            points.append(clock)
            clock += target.naps[i]
            points.append(clock)
        }
        return points
    }

    private func free(_ naps: Int) -> [Int?] { Array(repeating: nil, count: 2 * naps) }

    /// Every limit of an answer; a message for the first one broken.
    private func broken(_ points: [Int], row: SleepUsualRow, wake: Int, bedtime: Int) -> String? {
        let chain = [wake] + points + [bedtime]
        let gaps = zip(chain.dropFirst(), chain).map { $0 - $1 }
        for (i, gap) in gaps.enumerated() {
            if i % 2 == 0, !(row.shortestWindow...row.windowCap).contains(gap) { return "window \(i / 2) is \(gap)" }
            if i % 2 == 1, !(row.shortNap...row.longestNap).contains(gap) { return "nap \(i / 2) is \(gap)" }
        }
        let sleep = stride(from: 1, to: gaps.count, by: 2).map { gaps[$0] }.reduce(0, +)
        guard let range = row.daySleepRange(napCount: points.count / 2), range.contains(sleep) else {
            return "day sleep \(sleep)"
        }
        if let off = points.first(where: { $0 % 5 != 0 }) { return "\(off) is off the grid" }
        if gaps.reduce(0, +) != bedtime - wake { return "the day does not add up" }
        return nil
    }

    private func answer(_ outcome: SleepScheduleSolver.Outcome) -> [Int]? {
        if case .answer(let points) = outcome { return points }
        return nil
    }

    // MARK: The measure: lengths

    /// 6 months, 07:00–20:15, three naps: a start fixed 30 minutes later
    /// keeps the nap's table length, so its end moves too.
    func testAStartFixedLaterKeepsTheNapsLength() throws {
        let row = try row(6)
        let table = tablePoints(row, wake: 420, bedtime: 1215, naps: 3)
        var fixed = free(3)
        fixed[0] = table[0] + 30
        let points = try XCTUnwrap(answer(SleepScheduleSolver.outcome(row: row, wakeMinutes: 420, bedtimeMinutes: 1215,
                                                                      fixed: fixed, changed: 0)))
        XCTAssertEqual(points[0], table[0] + 30)
        XCTAssertEqual(points[1] - points[0], table[1] - table[0], "the nap keeps its length")
        XCTAssertEqual(points[1], table[1] + 30, "its end moved")
        XCTAssertNil(broken(points, row: row, wake: 420, bedtime: 1215))
    }

    func testAnEndFixedLaterMovesTheStart() throws {
        let row = try row(6)
        let table = tablePoints(row, wake: 420, bedtime: 1215, naps: 3)
        var fixed = free(3)
        fixed[1] = table[1] + 30
        let points = try XCTUnwrap(answer(SleepScheduleSolver.outcome(row: row, wakeMinutes: 420, bedtimeMinutes: 1215,
                                                                      fixed: fixed, changed: 1)))
        XCTAssertEqual(points[0], table[0] + 30, "the start moved")
        XCTAssertEqual(points[1] - points[0], table[1] - table[0])
    }

    func testANapPinnedAtBothEdgesIsTheParentsLength() throws {
        let row = try row(6)
        let table = tablePoints(row, wake: 420, bedtime: 1215, naps: 3)
        var fixed = free(3)
        fixed[2] = table[2]
        fixed[3] = table[2] + row.shortNap + 10
        let points = try XCTUnwrap(answer(SleepScheduleSolver.outcome(row: row, wakeMinutes: 420, bedtimeMinutes: 1215,
                                                                      fixed: fixed)))
        XCTAssertEqual(points[3] - points[2], row.shortNap + 10)
        XCTAssertNil(broken(points, row: row, wake: 420, bedtime: 1215))
    }

    /// The table's own times fixed are the table's plan: nothing to move.
    /// Where the table's plan on the grid breaks a limit (at 3 months its
    /// naps fall short of the day sleep range), the answer keeps the time and
    /// every limit.
    func testTheTablesTimesAreTheirOwnAnswer() throws {
        var exact = 0
        for month in [3, 6, 9, 12, 18] {
            let row = try row(month)
            let naps = SleepBasePlan.make(row: row, wakeMinutes: 420, bedtimeMinutes: 1200, napCount: nil).napCount
            let table = tablePoints(row, wake: 420, bedtime: 1200, naps: naps)
            var fixed = free(naps)
            fixed[0] = table[0]
            let points = try XCTUnwrap(answer(SleepScheduleSolver.outcome(row: row, wakeMinutes: 420,
                                                                          bedtimeMinutes: 1200, fixed: fixed)),
                                       "\(month) months")
            XCTAssertNil(broken(points, row: row, wake: 420, bedtime: 1200), "\(month) months")
            XCTAssertEqual(points[0], table[0], "\(month) months")
            if broken(table, row: row, wake: 420, bedtime: 1200) == nil {
                XCTAssertEqual(points, table, "\(month) months")
                exact += 1
            }
        }
        XCTAssertGreaterThanOrEqual(exact, 3, "most ages lay the table's plan inside the limits")
    }

    // MARK: No answer

    /// The nearest other time first, the earlier of two as near; the first
    /// whose freeing solves is named.
    func testNoAnswerNamesTheNearestTimeWhoseFreeingSolves() throws {
        let row = try row(6)
        let table = tablePoints(row, wake: 420, bedtime: 1215, naps: 3)
        var fixed = free(3)
        fixed[0] = table[0]
        fixed[1] = table[1] + 15
        fixed[2] = table[1] + 20
        // Freeing start 1 leaves end 1 five minutes before start 2; freeing
        // start 2 lets it move later.
        XCTAssertEqual(SleepScheduleSolver.outcome(row: row, wakeMinutes: 420, bedtimeMinutes: 1215,
                                                   fixed: fixed, changed: 1), .free(point: 2))
    }

    func testNoAnswerNamesTheChangedTimeWhenNoOtherFreeingSolves() throws {
        let row = try row(6)
        let table = tablePoints(row, wake: 420, bedtime: 1215, naps: 3)
        var fixed = free(3)
        fixed[4] = table[4]
        fixed[1] = 420 + 30
        XCTAssertEqual(SleepScheduleSolver.outcome(row: row, wakeMinutes: 420, bedtimeMinutes: 1215,
                                                   fixed: fixed, changed: 1), .free(point: 1))
    }

    /// With no time just changed: day order, and the last fixed time when no
    /// single freeing solves; the rule runs again after each freeing.
    func testWithNoChangedTimeTheDayOrderDecides() throws {
        let row = try row(6)
        var fixed = free(3)
        fixed[0] = 420 + 10
        fixed[5] = 1215 - 10
        XCTAssertEqual(SleepScheduleSolver.outcome(row: row, wakeMinutes: 420, bedtimeMinutes: 1215, fixed: fixed),
                       .free(point: 5))
        fixed[5] = nil
        XCTAssertEqual(SleepScheduleSolver.outcome(row: row, wakeMinutes: 420, bedtimeMinutes: 1215, fixed: fixed),
                       .free(point: 0))
        fixed[0] = nil
        XCTAssertNotNil(answer(SleepScheduleSolver.outcome(row: row, wakeMinutes: 420, bedtimeMinutes: 1215,
                                                           fixed: fixed)))

        let table = tablePoints(row, wake: 420, bedtime: 1215, naps: 3)
        var short = free(3)
        short[2] = table[2]
        short[3] = table[2] + 5
        XCTAssertEqual(SleepScheduleSolver.outcome(row: row, wakeMinutes: 420, bedtimeMinutes: 1215, fixed: short),
                       .free(point: 2), "the first in day order whose freeing solves")
    }

    func testACountTheDayCannotHoldIsNamedSo() throws {
        let row = try row(6)
        XCTAssertFalse(try XCTUnwrap(row.dayRange(napCount: 1)).contains(1215 - 420), "the case needs a day too long")
        var fixed = free(1)
        fixed[0] = 600
        XCTAssertEqual(SleepScheduleSolver.outcome(row: row, wakeMinutes: 420, bedtimeMinutes: 1215, fixed: fixed),
                       .countDoesNotFit)
    }

    // MARK: Properties

    /// Seeded random days at every age: an answer always keeps the limits
    /// and the fixed times; times taken from an answer always solve; a time
    /// named to free solves once freed, or is the changed one when nothing
    /// else does.
    func testEveryAnswerKeepsTheLimitsAndEveryNamedTimeSolves() throws {
        var random = SplitMix64(seed: 287)
        var answered = 0, named = 0
        for _ in 0..<160 {
            let month = Int.random(in: 0...36, using: &random)
            let row = try row(month)
            let wake = Int.random(in: SleepScheduleLimits.wake, using: &random)
            let bedtimes = try XCTUnwrap(SleepScheduleLimits.bedtimes(wakeMinutes: wake))
            let bedtime = Int.random(in: bedtimes, using: &random)
            let naps = Int.random(in: 1...(row.naps.upperBound + 2), using: &random)
            let label = "\(month) months, \(wake)–\(bedtime), \(naps) naps"

            guard let base = SleepScheduleSolver.answer(row: row, wakeMinutes: wake, bedtimeMinutes: bedtime,
                                                        fixed: free(naps)) else { continue }
            XCTAssertNil(broken(base, row: row, wake: wake, bedtime: bedtime), label)

            // Times from an answer solve and stay.
            var kept = free(naps)
            for i in base.indices where Bool.random(using: &random) { kept[i] = base[i] }
            let solved = try XCTUnwrap(answer(SleepScheduleSolver.outcome(row: row, wakeMinutes: wake,
                                                                          bedtimeMinutes: bedtime, fixed: kept)), label)
            XCTAssertNil(broken(solved, row: row, wake: wake, bedtime: bedtime), label)
            for i in kept.indices { if let time = kept[i] { XCTAssertEqual(solved[i], time, label) } }
            answered += 1

            // A jittered time may leave no answer.
            var jittered = kept
            let at = Int.random(in: jittered.indices, using: &random)
            jittered[at] = base[at] + 5 * Int.random(in: -12...12, using: &random)
            switch SleepScheduleSolver.outcome(row: row, wakeMinutes: wake, bedtimeMinutes: bedtime,
                                               fixed: jittered, changed: at) {
            case .answer(let points):
                XCTAssertNil(broken(points, row: row, wake: wake, bedtime: bedtime), label)
                for i in jittered.indices { if let time = jittered[i] { XCTAssertEqual(points[i], time, label) } }
            case .free(let point):
                named += 1
                var freed = jittered
                freed[point] = nil
                let solves = SleepScheduleSolver.answer(row: row, wakeMinutes: wake, bedtimeMinutes: bedtime,
                                                        fixed: freed) != nil
                if point != at {
                    XCTAssertTrue(solves, label)
                } else {
                    for other in jittered.indices where other != at && jittered[other] != nil {
                        var tried = jittered
                        tried[other] = nil
                        XCTAssertNil(SleepScheduleSolver.answer(row: row, wakeMinutes: wake, bedtimeMinutes: bedtime,
                                                                fixed: tried), "\(label): \(other) solves")
                    }
                }
            case .countDoesNotFit:
                XCTFail("\(label): the free day had an answer")
            }
        }
        XCTAssertGreaterThan(answered, 60, "the cases reach answers")
        XCTAssertGreaterThan(named, 5, "the cases reach a time to free")
    }

    /// Against every chain on the grid, for one and two naps: the same days
    /// have an answer, and it is the cheapest, the earliest of equal cost.
    func testTheAnswerIsTheCheapestChainOnTheGrid() throws {
        var random = SplitMix64(seed: 2870)
        for _ in 0..<24 {
            let month = [6, 9, 12, 18, 24, 36].randomElement(using: &random)!
            let row = try row(month)
            let naps = Int.random(in: 1...2, using: &random)
            let wake = 5 * Int.random(in: 72...96, using: &random)
            let bedtime = 5 * Int.random(in: (wake + 600) / 5...min(1410, wake + 840) / 5, using: &random)
            var fixed = free(naps)
            if Bool.random(using: &random) {
                fixed[Int.random(in: fixed.indices, using: &random)] = 5 * Int.random(in: (wake + 60) / 5...(bedtime - 60) / 5,
                                                                                      using: &random)
            }
            let label = "\(month) months, \(wake)–\(bedtime), \(naps) naps, \(fixed)"
            let expected = cheapest(row: row, wake: wake, bedtime: bedtime, fixed: fixed)
            XCTAssertEqual(SleepScheduleSolver.answer(row: row, wakeMinutes: wake, bedtimeMinutes: bedtime, fixed: fixed),
                           expected, label)
        }
    }

    /// Every chain, walked gap by gap.
    private func cheapest(row: SleepUsualRow, wake: Int, bedtime: Int, fixed: [Int?]) -> [Int]? {
        let naps = fixed.count / 2
        guard let range = row.daySleepRange(napCount: naps) else { return nil }
        let target = SleepScheduleSolver.targets(row: row, wakeMinutes: wake, bedtimeMinutes: bedtime, napCount: naps)
        var best: (cost: Int, points: [Int])?
        func walk(_ points: [Int], cost: Int) {
            let k = points.count, last = points.last ?? wake
            if k == fixed.count {
                let window = bedtime - last
                let sleep = stride(from: 0, to: k, by: 2).map { points[$0 + 1] - points[$0] }.reduce(0, +)
                guard (row.shortestWindow...row.windowCap).contains(window), range.contains(sleep) else { return }
                let total = cost + abs(window - target.windows[naps])
                if best == nil || total < best!.cost || (total == best!.cost && points.lexicographicallyPrecedes(best!.points)) {
                    best = (total, points)
                }
                return
            }
            let isNap = k % 2 == 1
            let limits = isNap ? row.shortNap...row.longestNap : row.shortestWindow...row.windowCap
            for time in stride(from: (last + 1 + 4) / 5 * 5, to: bedtime, by: 5) {
                let gap = time - last
                if gap > limits.upperBound { break }
                guard gap >= limits.lowerBound, fixed[k] == nil || fixed[k] == time else { continue }
                let step = isNap ? 2 * abs(gap - target.naps[k / 2]) : abs(gap - target.windows[k / 2])
                walk(points + [time], cost: cost + step)
            }
        }
        walk([], cost: 0)
        return best?.points
    }

    // MARK: Set

    /// "Set" on any one row of the plan in use has an answer: the table's
    /// plan at every age, for the counts the day holds.
    func testASetOfAnyRowOfThePlanInUseHasAnAnswer() throws {
        for month in 0...36 {
            let row = try row(month)
            for (wake, bedtime) in [(row.defaultWake, row.defaultBedtime), (390, 1170), (480, 1260)]
            where SleepScheduleLimits.contains(wakeMinutes: wake, bedtimeMinutes: bedtime) {
                for naps in 1...(row.naps.upperBound + 2) {
                    let plan = SleepBasePlan.make(row: row, wakeMinutes: wake, bedtimeMinutes: bedtime, napCount: naps)
                    guard plan.napCountFits else { continue }
                    let points = plan.naps.flatMap { [$0.start, $0.end] }
                    for (i, point) in points.enumerated() {
                        var fixed = free(naps)
                        fixed[i] = SleepScheduleSolver.nearestGrid(point)
                        XCTAssertNotNil(SleepScheduleSolver.answer(row: row, wakeMinutes: wake, bedtimeMinutes: bedtime,
                                                                   fixed: fixed),
                                        "\(month) months, \(wake)–\(bedtime), \(naps) naps, point \(i)")
                    }
                }
            }
        }
    }

    // MARK: Cost

    /// The largest search there is: a newborn's longest day at the most naps.
    func testTheLargestDayIsSolvedQuickly() throws {
        let row = try row(0)
        let naps = row.naps.upperBound + 2
        let bedtime = try XCTUnwrap(SleepScheduleLimits.bedtimes(wakeMinutes: 300)).upperBound
        // Two times no answer can keep: the search for the one to free runs too.
        var fixed = free(naps)
        fixed[0] = 300 + 10
        fixed[2 * naps - 1] = bedtime / 5 * 5 - 5
        let clock = ContinuousClock.now
        let outcome = SleepScheduleSolver.outcome(row: row, wakeMinutes: 300, bedtimeMinutes: bedtime, fixed: fixed)
        let elapsed = ContinuousClock.now - clock
        XCTAssertEqual(outcome, .free(point: 2 * naps - 1))
        // A debug build on the simulator; the release build is many times faster.
        XCTAssertLessThan(elapsed, .seconds(1), "\(elapsed)")
    }
}
