import XCTest
@testable import BabyBloom

/// The plan of today as the naps and the morning happen. Times are minutes
/// from midnight. The 6-month day on 07:00–20:15 is the usual example: its
/// base plan has windows 120/140/160/180 and naps 09:00 (62 min), 12:22
/// (93 min) and 16:35 (40 min, the bridge).
final class SleepDayPlanTests: XCTestCase {

    // MARK: - A day on plan

    func testDayOnPlanEqualsTheBasePlan() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        let base = SleepBasePlan.make(row: row, schedule: schedule)
        let facts = SleepDayFacts(naps: base.naps.map { .init(start: $0.start, end: $0.end) })

        let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: 1215)

        XCTAssertEqual(plan.windows, base.windows)
        XCTAssertEqual(plan.naps.map { [$0.start, $0.end] }, base.naps.map { [$0.start, $0.end] })
        XCTAssertEqual(plan.naps.map(\.state), Array(repeating: .done(.fulfilled), count: 3))
        XCTAssertEqual(plan.bedtimeMinutes, 1215)
        XCTAssertEqual(plan.changes, [])
        XCTAssertEqual(plan.lastRealSleepEndMinutes, 1035)
    }

    func testMorningWithNoFactsIsTheBasePlan() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: .init(), now: 420)
        let base = SleepBasePlan.make(row: row, schedule: schedule)
        XCTAssertEqual(plan.windows, base.windows)
        XCTAssertEqual(plan.naps.map(\.start), [540, 742, 995])
        XCTAssertEqual(plan.naps.map(\.plannedMinutes), [62, 93, 40])
        XCTAssertEqual(plan.naps.map(\.state), [.planned, .planned, .planned])
        XCTAssertEqual(plan.daySleepTargetMinutes, 195)
        XCTAssertNil(plan.overdueMinutes)
    }

    // MARK: - Outcome of a nap

    func testOutcomeAgainstThePlan() throws {
        let row = try row(6)   // short nap 40
        XCTAssertEqual(SleepDayPlan.outcome(actual: 63, planned: 62, row: row), .long)
        XCTAssertEqual(SleepDayPlan.outcome(actual: 62, planned: 62, row: row), .fulfilled)
        XCTAssertEqual(SleepDayPlan.outcome(actual: 56, planned: 62, row: row), .fulfilled, "90 % of 62 is 55.8")
        XCTAssertEqual(SleepDayPlan.outcome(actual: 52, planned: 62, row: row), .fulfilled, "short by 10 minutes")
        XCTAssertEqual(SleepDayPlan.outcome(actual: 51, planned: 62, row: row), .underPlan)
        XCTAssertEqual(SleepDayPlan.outcome(actual: 40, planned: 62, row: row), .underPlan)
        XCTAssertEqual(SleepDayPlan.outcome(actual: 39, planned: 62, row: row), .short)
        XCTAssertEqual(SleepDayPlan.outcome(actual: 30, planned: 32, row: row), .fulfilled, "done as planned wins over short")
        XCTAssertEqual(SleepDayPlan.outcome(actual: 30, planned: nil, row: row), .unplanned)
    }

    // MARK: - A short nap

    func testShortFirstNapShortensTheNextWindowAndLengthensTheNextNap() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        let plan = SleepDayPlan.make(row: row, schedule: schedule,
                                     fit: nil, facts: .init(naps: [.init(start: 540, end: 565)]), now: 565)

        XCTAssertEqual(plan.naps[0].state, .done(.short))
        let next = try XCTUnwrap(plan.windows.first { $0.start == 565 }, "the plan goes on from the real end")
        XCTAssertEqual(next.minutes, 98, "70 % of the planned 140, under the shortest 105")
        XCTAssertEqual(plan.naps[1].start, 663)
        XCTAssertEqual(plan.naps[1].plannedMinutes, 130, "93 planned + 37 missed, under the longest nap")
        XCTAssertLessThanOrEqual(plan.bedtimeMinutes, 1215)
        XCTAssertTrue(plan.changes.contains(.shortNap))
        XCTAssertEqual(layoutProblems(plan), [])
    }

    func testNapDoneAsPlannedMovesNothingAfterIt() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        let plan = SleepDayPlan.make(row: row, schedule: schedule,
                                     fit: nil, facts: .init(naps: [.init(start: 540, end: 596)]), now: 596)

        XCTAssertEqual(plan.naps[0].state, .done(.fulfilled))
        XCTAssertEqual(plan.naps.dropFirst().map(\.plannedMinutes), [93, 40])
        XCTAssertEqual(plan.naps.dropFirst().map(\.start), [742, 995], "the later naps keep their times")
        XCTAssertEqual(plan.windows[1], SleepBasePlan.Slot(start: 596, end: 742))
        XCTAssertEqual(plan.bedtimeMinutes, 1215)
        XCTAssertEqual(plan.changes, [])
    }

    func testNapUnderPlanGivesItsMissingSleepToTheRestOnly() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        let plan = SleepDayPlan.make(row: row, schedule: schedule,
                                     fit: nil, facts: .init(naps: [.init(start: 540, end: 590)]), now: 590)

        XCTAssertEqual(plan.naps[0].state, .done(.underPlan))
        XCTAssertEqual(plan.naps.dropFirst().compactMap(\.plannedMinutes).reduce(0, +), 93 + 40 + 12)
        XCTAssertEqual(plan.bedtimeMinutes, 1215)
        XCTAssertEqual(plan.changes, [])
    }

    // MARK: - A long nap

    func testLongNapShrinksTheLaterNapsAndKeepsBedtime() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        let plan = SleepDayPlan.make(row: row, schedule: schedule,
                                     fit: nil, facts: .init(naps: [.init(start: 540, end: 647)]), now: 647)

        XCTAssertEqual(plan.naps[0].state, .done(.long))
        XCTAssertEqual(plan.naps.dropFirst().compactMap(\.plannedMinutes).reduce(0, +), 195 - 107)
        XCTAssertEqual(plan.bedtimeMinutes, 1215)
        XCTAssertTrue(plan.changes.contains(.longNap))
        XCTAssertTrue(plan.windows.dropFirst().allSatisfy { (row.shortestWindow...row.windowCap).contains($0.minutes) })
        XCTAssertEqual(layoutProblems(plan), [])
    }

    func testRunningNapHoldsItsPlanThenReportsHowFarItIsPast() throws {
        let row = try row(6), schedule = schedule(420, 1215)

        let early = SleepDayPlan.make(row: row, schedule: schedule,
                                      fit: nil, facts: .init(naps: [.init(start: 540, end: nil)]), now: 580)
        XCTAssertEqual(early.naps[0].state, .running)
        XCTAssertEqual(early.naps[0].end, 602)
        XCTAssertNil(early.overByMinutes)
        XCTAssertFalse(early.seemsNotLogged)

        let late = SleepDayPlan.make(row: row, schedule: schedule,
                                     fit: nil, facts: .init(naps: [.init(start: 540, end: nil)]), now: 622)
        XCTAssertEqual(late.naps[0].state, .running)
        XCTAssertEqual(late.overByMinutes, 20)
        XCTAssertEqual(late.windows[1].start, 622, "the rest is laid out from now")
        XCTAssertEqual(late.bedtimeMinutes, 1215)
        XCTAssertEqual(layoutProblems(late), [])
    }

    // MARK: - A missed nap

    func testMissedNapIsOverdueUntilPutDownReplansFromThatMoment() throws {
        // 9 months, 07:00–20:30: windows 185/205/225, naps 10:05 (117) and 15:27 (78).
        let row = try row(9), schedule = schedule(420, 1230)
        let logged = SleepDayFacts.Nap(start: 605, end: 722)

        let missed = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: .init(naps: [logged]), now: 960)
        XCTAssertEqual(missed.naps[1].state, .overdue)
        XCTAssertEqual(missed.overdueMinutes, 33)
        XCTAssertEqual(missed.bedtimeMinutes, 1230)
        XCTAssertEqual(missed.lastRealSleepEndMinutes, 722)

        let putDown = SleepDayPlan.make(row: row, schedule: schedule,
                                        fit: nil, facts: .init(naps: [logged], putDownMinutes: 960), now: 960)
        XCTAssertEqual(putDown.overdueMinutes, 0)
        XCTAssertEqual(putDown.naps[1].start, 960)
        XCTAssertEqual(putDown.naps[1].state, .overdue, "Put down now starts no sleep")
        XCTAssertEqual(putDown.windows[1].start, 722)
        XCTAssertEqual(putDown.windows[1].minutes, 238)
        XCTAssertEqual(putDown.lastRealSleepEndMinutes, 722)
        XCTAssertLessThanOrEqual(putDown.bedtimeMinutes, 1230)
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(putDown.windows.last).minutes, row.shortestWindow)
        XCTAssertEqual(layoutProblems(putDown), [])
    }

    func testAfterPutDownTheNapIsLateFromTheLastTapAndTheDayStays() throws {
        let row = try row(9), schedule = schedule(420, 1230)
        let logged = SleepDayFacts.Nap(start: 605, end: 722)
        func plan(_ tap: Int, at now: Int) -> SleepDayPlan {
            SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: .init(naps: [logged], putDownMinutes: tap), now: now)
        }
        let tapped = plan(960, at: 960)
        for now in [960, 961, 964, 965, 980] {
            XCTAssertEqual(plan(960, at: now).overdueMinutes, now - 960, "\(now)")
            XCTAssertEqual(plan(960, at: now).naps, tapped.naps, "\(now)")
            XCTAssertEqual(plan(960, at: now).bedtimeMinutes, tapped.bedtimeMinutes, "\(now)")
        }
        XCTAssertEqual(plan(980, at: 980).naps[1].start, 980)
        XCTAssertEqual(plan(980, at: 980).overdueMinutes, 0)
        XCTAssertEqual(plan(980, at: 987).overdueMinutes, 7)
    }

    func testANapStillFitsUntilTheShortNapAndTheShortestWindowReachTheLatestBedtime() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        let last = 1215 - row.shortNap - row.shortestWindow
        func fits(_ facts: SleepDayFacts, _ now: Int) -> Bool {
            SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: now).napStillFits
        }
        let logged: [SleepDayFacts.Nap] = [.init(start: 540, end: 602), .init(start: 742, end: 835)]
        XCTAssertTrue(fits(.init(naps: logged), last))
        XCTAssertFalse(fits(.init(naps: logged), last + 1))

        // Yesterday's missing sleep makes the day's latest bedtime earlier.
        let short = SleepDayFacts(naps: logged, yesterday: .init(daySleepMinutes: 0, isFull: true))
        let carry = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: short, now: 900).carryOverMinutes
        XCTAssertGreaterThan(carry, 0)
        XCTAssertTrue(fits(short, last - carry))
        XCTAssertFalse(fits(short, last - carry + 1))
    }

    func testATapCountsUntilItsNapsTimeHasPassedAndNoNapFits() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        let logged: [SleepDayFacts.Nap] = [.init(start: 540, end: 602), .init(start: 742, end: 835)]
        func plan(_ tap: Int?, at now: Int) -> SleepDayPlan {
            SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: .init(naps: logged, putDownMinutes: tap), now: now)
        }
        let length = plan(1060, at: 1060).naps[2].minutes
        XCTAssertFalse(plan(1060, at: 1060 + length - 1).napStillFits)
        XCTAssertEqual(plan(1060, at: 1060 + length - 1).naps[2].start, 1060, "its time has not passed")
        for now in [1060 + length, 1060 + length + 1, 1215, 1300] {
            XCTAssertEqual(plan(1060, at: now), plan(nil, at: now), "\(now)")
        }

        // Its time has passed, but a nap still fits: the tap counts.
        let nine = try self.row(9), nineSchedule = self.schedule(420, 1230)
        let last = 1230 - nine.shortNap - nine.shortestWindow
        func early(_ now: Int) -> SleepDayPlan {
            SleepDayPlan.make(row: nine, schedule: nineSchedule,
                              fit: nil, facts: .init(naps: [.init(start: 605, end: 722)], putDownMinutes: 930), now: now)
        }
        let earlyLength = early(930).naps[1].minutes
        XCTAssertLessThan(930 + earlyLength, last)
        XCTAssertEqual(early(last).naps[1].start, 930)
        XCTAssertEqual(early(last).overdueMinutes, last - 930)
        XCTAssertNotEqual(early(last + 1).naps.last?.start, 930)
    }

    /// Every age on its default schedule, the naps as planned or 20 and 45
    /// minutes shorter. The facts hold only the last tap, so a first and a
    /// later tap in one minute give one plan, and each tap here stands for
    /// both. Every 15 minutes, and the last two a nap still fits.
    func testNoTapThatStillFitsMovesBedtimeLaterThanTheSchedule() throws {
        var failures: [String] = []
        var taps = 0
        for month in 0...36 {
            let row = try row(month), schedule = schedule(row.defaultWake, row.defaultBedtime)
            let bedtime = schedule.bedtimeMinutes
            let last = bedtime - row.shortNap - row.shortestWindow
            for cut in [0, 20, 45] {
                var naps: [SleepDayFacts.Nap] = []
                while naps.count < 8 {
                    let logged = naps
                    func plan(_ tap: Int?, at now: Int) -> SleepDayPlan {
                        SleepDayPlan.make(row: row, schedule: schedule,
                                          fit: nil, facts: .init(naps: logged, putDownMinutes: tap), now: now)
                    }
                    let from = naps.last?.end ?? schedule.wakeMinutes
                    for tap in Set(Array(stride(from: from, through: last, by: 15)) + [last - 1, last])
                    where tap >= from {
                        let tapped = plan(tap, at: tap)
                        guard case .nap(tap, true)? = tapped.nextSleep else { continue }
                        XCTAssertTrue(tapped.napStillFits)
                        taps += 1
                        let at = "month \(month), \(cut) min cut, \(naps.count) naps, tap \(tap)"
                        if tapped.bedtimeMinutes > bedtime { failures.append("\(at): \(tapped.bedtimeMinutes)") }
                        if !layoutProblems(tapped).isEmpty { failures.append("\(at): \(layoutProblems(tapped))") }
                        // And while time passes with no sleep, the tap dropped too.
                        if tap == last {
                            for now in stride(from: tap, to: 1440, by: 20) where plan(tap, at: now).bedtimeMinutes > bedtime {
                                failures.append("\(at), at \(now): \(plan(tap, at: now).bedtimeMinutes)")
                            }
                        }
                    }
                    guard let next = plan(nil, at: from).naps.first(where: { $0.state == .planned }),
                          next.end - cut < bedtime else { break }
                    naps.append(.init(start: next.start, end: max(next.start + 10, next.end - cut)))
                }
            }
        }
        XCTAssertGreaterThan(taps, 1000)
        XCTAssertEqual(failures.prefix(10), [])
    }

    func testATapCountsOnlyWhileItsNapFitsTheDayAsItIsNow() throws {
        let row = try row(6)
        func plan(_ tap: Int?, at now: Int, bedtime: Int, carryOver: Bool = false) -> SleepDayPlan {
            SleepDayPlan.make(row: row, schedule: schedule(420, bedtime), fit: nil, facts: .init(
                naps: [.init(start: 570, end: 645), .init(start: 780, end: 870)], putDownMinutes: tap,
                yesterday: carryOver ? .init(daySleepMinutes: 10, isFull: true) : nil), now: now)
        }
        // 07:00–19:30: a nap fits until 17:05, and leaves the shortest window.
        let last = plan(1025, at: 1025, bedtime: 1170)
        XCTAssertEqual(last.naps.last?.start, 1025)
        XCTAssertEqual(last.windows.last?.minutes, row.shortestWindow)
        XCTAssertEqual(last.bedtimeMinutes, 1170)
        for now in [1026, 1030] {
            XCTAssertEqual(plan(1026, at: now, bedtime: 1170), plan(nil, at: now, bedtime: 1170), "\(now)")
            XCTAssertNotEqual(plan(1026, at: now, bedtime: 1170), plan(1025, at: now, bedtime: 1170), "\(now)")
        }
        // A tap at 17:50 fits a 20:15 bedtime, but not one set to 19:15
        // after it (its nap is still in that day's plan), nor the earlier
        // one after a day short of sleep.
        XCTAssertEqual(plan(1070, at: 1071, bedtime: 1215).naps.last?.start, 1070)
        XCTAssertEqual(plan(1070, at: 1071, bedtime: 1155), plan(nil, at: 1071, bedtime: 1155))
        XCTAssertGreaterThan(plan(nil, at: 1071, bedtime: 1215, carryOver: true).carryOverMinutes, 0)
        XCTAssertEqual(plan(1070, at: 1071, bedtime: 1215, carryOver: true),
                       plan(nil, at: 1071, bedtime: 1215, carryOver: true))
    }

    func testAUsedTapDoesNotKeepAnAbandonedDay() throws {
        let row = try row(6), schedule = schedule(420, 1170)
        func plan(_ tap: Int?) -> SleepDayPlan {
            SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: .init(
                wakeMinutes: 420, naps: [.init(start: 570, end: 645)], putDownMinutes: tap), now: 916)
        }
        XCTAssertTrue(plan(565).abandoned)
        XCTAssertEqual(plan(565), plan(nil))
        XCTAssertFalse(plan(645).abandoned, "a tap after the sleep")
    }

    /// Every age on its default schedule: each tap that is offered, then the
    /// bedtime set earlier, a short yesterday or a nap logged after the tap.
    /// Whatever the reading, the tap alone never puts bedtime past the day's
    /// latest, nor the last window under the shortest. A tap whose nap no
    /// longer fits leaves the plan as with no tap.
    func testNoChangeAfterATapLetsItMoveBedtimeLater() throws {
        var failures: [String] = []
        var counted = 0, unfitAfterBedtime = 0, unfitAfterYesterday = 0
        for month in 0...36 {
            let row = try row(month), schedule = schedule(row.defaultWake, row.defaultBedtime)
            let (wake, bedtime) = (schedule.wakeMinutes, schedule.bedtimeMinutes)
            var naps: [SleepDayFacts.Nap] = []
            while naps.count < 8 {
                let from = naps.last?.end ?? wake
                for tap in stride(from: from, through: bedtime, by: 15) {
                    let offer = SleepDayPlan.make(row: row, schedule: schedule,
                                                  fit: nil, facts: .init(wakeMinutes: wake, naps: naps), now: tap)
                    guard (offer.overdueMinutes ?? 0) >= 5, offer.napStillFits, !offer.abandoned,
                          !offer.seemsNotLogged else { continue }

                    var changes: [(name: String, schedule: SleepSchedule, facts: SleepDayFacts, from: Int)] = []
                    for earlier in [30, 60, 90, 120] {
                        let moved = self.schedule(wake, bedtime - earlier)
                        guard SleepScheduleFit.check(row: row, schedule: moved) == nil else { continue }
                        changes.append(("bedtime \(earlier) earlier", moved, .init(wakeMinutes: wake, naps: naps), tap))
                    }
                    changes.append(("a short yesterday", schedule, .init(
                        wakeMinutes: wake, naps: naps, yesterday: .init(daySleepMinutes: 10, isFull: true)), tap))
                    let nap = SleepDayFacts.Nap(start: tap + 5, end: tap + 25)
                    changes.append(("a nap added", schedule, .init(wakeMinutes: wake, naps: naps + [nap]), tap + 25))

                    for change in changes {
                        for now in [change.from, tap + 30, tap + 60, tap + 120] {
                            var facts = change.facts
                            let without = SleepDayPlan.make(row: row, schedule: change.schedule, fit: nil, facts: facts, now: now)
                            facts.putDownMinutes = tap
                            let with = SleepDayPlan.make(row: row, schedule: change.schedule, fit: nil, facts: facts, now: now)
                            if with != without { counted += 1 }
                            let latest = max(SleepDayRules.earliestBedtimeMinutes, change.schedule.bedtimeMinutes
                                - max(with.carryOverMinutes, without.carryOverMinutes))
                            func isLate(_ plan: SleepDayPlan) -> Bool { plan.bedtimeMinutes > latest }
                            func isShort(_ plan: SleepDayPlan) -> Bool {
                                plan.windows.last.map { $0.minutes < row.shortestWindow } ?? false
                            }
                            let at = "month \(month), \(naps.count) naps, tap \(tap), \(change.name), at \(now)"
                            if isLate(with), !isLate(without) { failures.append("\(at): \(with.bedtimeMinutes)") }
                            if isShort(with), !isShort(without) { failures.append("\(at): a short last window") }
                            if tap + row.shortNap + row.shortestWindow > latest {
                                if change.schedule != schedule { unfitAfterBedtime += 1 } else { unfitAfterYesterday += 1 }
                                if with != without { failures.append("\(at): counts, its nap does not fit") }
                            }
                        }
                    }
                }
                let logged = SleepDayPlan.make(row: row, schedule: schedule,
                                               fit: nil, facts: .init(wakeMinutes: wake, naps: naps), now: from)
                guard let next = logged.naps.first(where: { $0.state == .planned }) else { break }
                naps.append(.init(start: next.start, end: next.end))
            }
        }
        XCTAssertGreaterThan(counted, 1000)
        XCTAssertGreaterThan(unfitAfterBedtime, 1000)
        XCTAssertGreaterThan(unfitAfterYesterday, 50)
        XCTAssertEqual(failures.prefix(10), [])
    }

    func testSeemsNotLoggedAfterTheLongerOfThreeHoursAndTheCapFactor() throws {
        for month in 0...36 {
            let row = try row(month)
            let schedule = schedule(row.defaultWake, row.defaultBedtime)
            let after = max(SleepDayRules.notLoggedMinimumMinutes,
                            Int((SleepDayRules.notLoggedCapFactor * Double(row.windowCap)).rounded()))
            let facts = SleepDayFacts(naps: [.init(start: row.defaultWake + 60, end: row.defaultWake + 90)])
            let end = row.defaultWake + 90
            XCTAssertFalse(SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: end + after - 1).seemsNotLogged,
                           "month \(month)")
            XCTAssertTrue(SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: end + after).seemsNotLogged,
                          "month \(month)")
        }
    }

    // MARK: - An early or late morning

    func testEarlyWakeStartsThePlanThereAndKeepsTheScheduleBedtime() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: .init(wakeMinutes: 345), now: 345)

        XCTAssertEqual(plan.wakeMinutes, 345)
        XCTAssertEqual(plan.windows.first?.start, 345)
        XCTAssertEqual(plan.bedtimeMinutes, 1215)
        XCTAssertTrue(plan.windows.allSatisfy { (row.shortestWindow...row.windowCap).contains($0.minutes) })
        XCTAssertEqual(layoutProblems(plan), [])
    }

    func testLateWakeDropsTheBridgeAndKeepsTheShortestLastWindow() throws {
        let row = try row(6)
        let fourNaps = schedule(420, 1215, naps: 4)
        XCTAssertEqual(SleepBasePlan.make(row: row, schedule: fourNaps).napCount, 4)

        let plan = SleepDayPlan.make(row: row, schedule: fourNaps, fit: nil, facts: .init(wakeMinutes: 570), now: 570)
        XCTAssertEqual(plan.naps.count, 3, "the 09:30 morning has no room for the bridge")
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(plan.windows.last).minutes, row.shortestWindow)
        XCTAssertEqual(plan.bedtimeMinutes, 1215)
        XCTAssertEqual(layoutProblems(plan), [])

        let auto = SleepDayPlan.make(row: row, schedule: schedule(420, 1215), fit: nil, facts: .init(wakeMinutes: 510), now: 510)
        XCTAssertEqual(auto.windows.first?.start, 510)
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(auto.windows.last).minutes, row.shortestWindow)
        XCTAssertEqual(auto.bedtimeMinutes, 1215)
    }

    // MARK: - Edge cases that broke earlier plans

    /// A missed nap changes the plan: the bridge not started is late by +N
    /// while it still fits, "Put down now" moves it, and at 18:00, when it no
    /// longer fits, it goes and bedtime comes earlier.
    func testMissedBridgeNapChangesThePlan() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        let logged: [SleepDayFacts.Nap] = [.init(start: 540, end: 602), .init(start: 742, end: 835)]

        let missed = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: .init(naps: logged), now: 1060)
        XCTAssertEqual(missed.naps[2].state, .overdue)
        XCTAssertEqual(missed.overdueMinutes, 65)
        XCTAssertEqual(missed.earlyBedtime, .init(reason: .longWindow, bedtimeMinutes: 1155, applied: false))
        XCTAssertEqual(missed.lastRealSleepEndMinutes, 835, "the last real sleep, never a planned one")

        let atSix = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: .init(naps: logged), now: 1080)
        XCTAssertEqual(atSix.naps.count, 2)
        XCTAssertNil(atSix.overdueMinutes)
        XCTAssertEqual(atSix.bedtimeMinutes, 1155)
        XCTAssertEqual(atSix.earlyBedtime?.applied, true)
        XCTAssertEqual(layoutProblems(atSix), [])

        let putDown = SleepDayPlan.make(row: row, schedule: schedule,
                                        fit: nil, facts: .init(naps: logged, putDownMinutes: 1060), now: 1060)
        XCTAssertEqual(putDown.naps[2].start, 1060)
        XCTAssertEqual(putDown.naps[2].state, .overdue)
        XCTAssertEqual(putDown.overdueMinutes, 0)
        XCTAssertEqual(putDown.lastRealSleepEndMinutes, 835)
        XCTAssertLessThanOrEqual(putDown.bedtimeMinutes, 1215)
        XCTAssertEqual(layoutProblems(putDown), [])
    }

    /// Short naps never move bedtime later than the schedule's: two short naps
    /// (24 and 25 min) on every month with two naps or more and every schedule
    /// that fits.
    func testShortNapsNeverMoveBedtimeLaterThanTheSchedule() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        let plan = SleepDayPlan.make(row: row, schedule: schedule,
                                     fit: nil, facts: .init(naps: [.init(start: 540, end: 564), .init(start: 669, end: 694)]),
                                     now: 694)
        XCTAssertEqual(plan.naps.prefix(2).map(\.state), [.done(.short), .done(.short)])
        XCTAssertEqual(plan.windows.first { $0.start == 694 }?.minutes, 105)
        XCTAssertLessThanOrEqual(plan.bedtimeMinutes, 1215)
        XCTAssertTrue(plan.changes.contains(.bedtimeEarlier))

        var failures: [String] = []
        forEveryFittingDay { row, schedule, base in
            guard base.napCount >= 2 else { return }
            let first = base.naps[0].start
            let second = first + 24 + row.shortestWindow
            let facts = SleepDayFacts(naps: [.init(start: first, end: first + 24), .init(start: second, end: second + 25)])
            let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: second + 25)
            let at = "m\(row.month) \(schedule.wakeMinutes)–\(schedule.bedtimeMinutes)"
            if plan.bedtimeMinutes > schedule.bedtimeMinutes { failures.append("\(at): bedtime \(plan.bedtimeMinutes)") }
            guard let next = plan.windows.first(where: { $0.start == second + 25 }) else {
                failures.append("\(at): no window from the real end"); return
            }
            if plan.naps.count > 2, plan.naps[1].state == .done(.short), next.minutes > row.shortestWindow {
                failures.append("\(at): window after a short nap \(next.minutes)")
            }
        }
        XCTAssertEqual(failures, [])
    }

    /// No window is above the cap after a short main nap.
    func testShortMainNapLeavesNoWindowAboveTheCap() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        let plan = SleepDayPlan.make(row: row, schedule: schedule,
                                     fit: nil, facts: .init(naps: [.init(start: 540, end: 602), .init(start: 742, end: 772)]),
                                     now: 772)

        XCTAssertEqual(plan.naps[1].state, .done(.short))
        let future = plan.windows.filter { $0.start >= 772 }
        XCTAssertEqual(future.first?.start, 772, "the plan goes on from the real end")
        XCTAssertEqual(future.first?.minutes, 105)
        XCTAssertTrue(future.allSatisfy { $0.minutes <= row.windowCap }, "\(future.map(\.minutes))")
        XCTAssertEqual(plan.bedtimeMinutes, 1190)
        XCTAssertEqual(plan.changes, [.shortNap, .bedtimeEarlier])
        XCTAssertEqual(layoutProblems(plan), [])
    }

    // MARK: - Facts move only the future

    func testFinishedSleepNeverMoves() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        let days: [[SleepDayFacts.Nap]] = [
            [.init(start: 540, end: 565)],
            [.init(start: 540, end: 565), .init(start: 650, end: 760)],
            [.init(start: 530, end: 640), .init(start: 800, end: 820), .init(start: 900, end: 960)],
            [.init(start: 540, end: 602), .init(start: 742, end: 835), .init(start: 995, end: 1035), .init(start: 1100, end: 1120)],
        ]
        for naps in days {
            for count in 1...naps.count {
                let facts = Array(naps.prefix(count))
                let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: .init(naps: facts), now: facts.last!.end!)
                XCTAssertEqual(plan.naps.prefix(count).map { [$0.start, $0.end] }, facts.map { [$0.start, $0.end!] }, "\(facts)")
                var awake = 420
                for (i, nap) in facts.enumerated() {
                    XCTAssertEqual(plan.windows[i], SleepBasePlan.Slot(start: awake, end: nap.start), "\(facts) window \(i)")
                    awake = nap.end!
                }
                XCTAssertEqual(plan.lastRealSleepEndMinutes, facts.last!.end!)
                XCTAssertEqual(layoutProblems(plan), [], "\(facts)")
            }
        }
        let extra = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: .init(naps: days[3]), now: 1120)
        XCTAssertEqual(extra.naps[3].state, .done(.unplanned))
        XCTAssertNil(extra.naps[3].plannedMinutes)
    }

    // MARK: - The table decides

    func testAnotherTableRowChangesThePlan() throws {
        let real = try row(6), schedule = schedule(420, 1215)
        // 45 min: under the real plan of 62; with a short nap of 55 the first
        // nap's plan becomes 56, and 45 is short of it by more than the slack.
        let under = SleepDayFacts(naps: [.init(start: 540, end: 585)])
        XCTAssertEqual(SleepDayPlan.make(row: real, schedule: schedule, fit: nil, facts: under, now: 585).naps[0].state, .done(.underPlan))
        let longerShortNap = made(from: real, shortNap: 55)
        XCTAssertEqual(SleepDayPlan.make(row: longerShortNap, schedule: schedule, fit: nil, facts: under, now: 585).naps[0].state,
                       .done(.short))

        let shortMain = SleepDayFacts(naps: [.init(start: 540, end: 602), .init(start: 742, end: 772)])
        let lowerCap = made(from: real, cap: 190)
        let plan = SleepDayPlan.make(row: lowerCap, schedule: schedule, fit: nil, facts: shortMain, now: 772)
        XCTAssertEqual(plan.bedtimeMinutes, 1170, "the real cap of 210 gives 19:50")
        XCTAssertTrue(plan.windows.filter { $0.start >= 772 }.allSatisfy { $0.minutes <= 190 })
    }

    // MARK: - A late nap, and a nap that runs as planned

    func testALateNapIsPlannedToLeaveTheShortestWindow() throws {
        let row = try row(6), schedule = schedule(420, 1215)   // shortest window 105, short nap 40
        let short = [SleepDayFacts.Nap(start: 570, end: 600), SleepDayFacts.Nap(start: 780, end: 810)]
        func plan(_ start: Int, end: Int? = nil, now: Int) -> SleepDayPlan {
            SleepDayPlan.make(row: row, schedule: schedule,
                              fit: nil, facts: .init(naps: short + [.init(start: start, end: end)]), now: now)
        }
        for (start, length) in [(975, 135), (976, 134), (1053, 57), (1070, 40), (1130, 40)] {
            let running = plan(start, now: start), done = plan(start, end: start + length, now: start + length)
            XCTAssertEqual(running.naps[2].plannedMinutes, length, "\(start)")
            XCTAssertEqual(running.naps[2].end, start + length)
            XCTAssertEqual(running.bedtimeMinutes, 1215, "\(start)")
            XCTAssertEqual(done.naps[2].plannedMinutes, length, "the same once it has ended")
            XCTAssertEqual(done.naps[2].state, .done(.fulfilled))
            XCTAssertEqual(done.bedtimeMinutes, 1215)
        }
        XCTAssertEqual(plan(1130, now: 1200).bedtimeMinutes, 1215, "past its plan, before bedtime")
        XCTAssertEqual(plan(1130, now: 1200).overByMinutes, 30)

        // It cannot end by bedtime, or has run past it: bedtime is its end.
        XCTAssertEqual(plan(1180, now: 1180).bedtimeMinutes, 1220)
        XCTAssertEqual(plan(1180, end: 1220, now: 1220).bedtimeMinutes, 1220)
        XCTAssertEqual(plan(1130, now: 1230).bedtimeMinutes, 1230)
    }

    func testARunningNapKeepsTheLaterTimesUntilItPassesItsPlan() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        func plan(_ end: Int?, now: Int) -> SleepDayPlan {
            SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: .init(naps: [.init(start: 550, end: end)]), now: now)
        }
        for running in [plan(nil, now: 550), plan(nil, now: 612)] {
            XCTAssertEqual(running.naps.map(\.start), [550, 742, 995], "the base plan's times")
            XCTAssertEqual(running.windows, plan(612, now: 612).windows)
            XCTAssertEqual(running.bedtimeMinutes, 1215)
        }
        XCTAssertNotEqual(plan(nil, now: 642).naps[1].start, 742, "past its plan the rest is re-planned")
    }

    /// Default schedules, the earlier naps as planned or short, then one more
    /// nap begun every 5 minutes up to bedtime: on an ordinary day, and after
    /// a day and a night with too little sleep. The nap is read as it starts,
    /// in its middle, past its planned end and once it has ended as planned.
    func testNoRunningNapMovesBedtimeOrThePlanItWillEndWith() throws {
        var failures: [String] = []
        var starts = 0, afterTheNaps = 0, tooLate = 0, earlyBedtimes = 0, pastPlan = 0, pastLatest = 0
        enum Day { case usual, tired, first }
        for month in [0, 1, 2, 3, 4, 5, 6, 9, 12, 18, 24, 36] {
            let row = try row(month), schedule = schedule(row.defaultWake, row.defaultBedtime)
            let count = SleepBasePlan.make(row: row, schedule: schedule).napCount
            for (day, short, earlier) in [Day.usual, .tired, .first].flatMap({ day in
                [false, true].flatMap { short in [count - 1, count].map { (day, short, $0) } }
            }) {
                func plan(_ naps: [SleepDayFacts.Nap], now: Int) -> SleepDayPlan {
                    var facts = SleepDayFacts(naps: naps, history: day == .first ? .firstDay : .days)
                    if day == .tired {
                        facts.yesterday = .init(daySleepMinutes: 20, isFull: true)
                        facts.nightMinutes = row.night.lowerBound - 180
                    }
                    return SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: now)
                }
                var naps: [SleepDayFacts.Nap] = []
                for _ in 0..<earlier {
                    let before = plan(naps, now: naps.last?.end ?? row.defaultWake)
                    guard let next = before.naps.first(where: { $0.state == .planned }) else { break }
                    naps.append(.init(start: next.start, end: next.start + (short ? row.shortNap - 10 : next.minutes)))
                }
                guard naps.count == earlier else { continue }
                for start in stride(from: (naps.last?.end ?? row.defaultWake) + 30, to: row.defaultBedtime, by: 5) {
                    let at = "m\(month) \(day) short \(short) after \(earlier), start \(start)"
                    let running = plan(naps + [.init(start: start, end: nil)], now: start)
                    let end = running.naps[earlier].end
                    let done = plan(naps + [.init(start: start, end: end)], now: end)
                    let latest = running.scheduleBedtimeMinutes - running.carryOverMinutes
                    let least = min(row.shortNap, running.naps[earlier].plannedMinutes ?? row.shortNap)
                    starts += 1
                    if start + least > latest {
                        tooLate += 1
                        if running.bedtimeMinutes != end { failures.append("\(at): bedtime is not its end \(end)") }
                    } else if running.bedtimeMinutes > latest {
                        failures.append("\(at): bedtime \(running.bedtimeMinutes) after \(latest)")
                    }
                    failures += layoutProblems(running).map { "\(at): \($0)" }

                    let sleeping = naps + [SleepDayFacts.Nap(start: start, end: nil)]
                    let middle = plan(sleeping, now: (start + end) / 2)
                    if middle.windows != running.windows || middle.bedtimeMinutes != running.bedtimeMinutes {
                        failures.append("\(at): another plan in its middle")
                    }
                    for now in [end + 30, latest, latest + 20] where now > end {
                        let over = plan(sleeping, now: now)
                        let bedtime = over.bedtimeMinutes
                        if now > latest { pastLatest += 1 } else { pastPlan += 1 }
                        if over.naps[earlier].end != now || (now > latest ? bedtime != now : bedtime > latest) {
                            failures.append("\(at), asleep at \(now): bedtime \(bedtime), latest \(latest)")
                        }
                        failures += layoutProblems(over).map { "\(at), asleep at \(now): \($0)" }
                    }

                    let lastPlannedEnd = plan(naps, now: start).naps
                        .map { max($0.end, $0.start + ($0.plannedMinutes ?? 0)) }.max() ?? 0
                    let isAfterTheNaps = start >= lastPlannedEnd && start < row.defaultBedtime - 60
                    if isAfterTheNaps { afterTheNaps += 1 }
                    // The early-bedtime rules wait for the nap to end. On these
                    // default schedules they change nothing for a nap begun
                    // after all the planned ones.
                    if !isAfterTheNaps, let early = done.earlyBedtime, early.applied {
                        // Only that rule may differ: it brings bedtime earlier.
                        earlyBedtimes += 1
                        if early.bedtimeMinutes != done.bedtimeMinutes || done.bedtimeMinutes >= running.bedtimeMinutes {
                            failures.append("\(at): bedtime \(running.bedtimeMinutes) running, \(done.bedtimeMinutes) ended")
                        }
                    } else if running.windows != done.windows || running.bedtimeMinutes != done.bedtimeMinutes {
                        failures.append("\(at): \(running.windows) running, \(done.windows) ended")
                    }
                }
            }
        }
        XCTAssertEqual(failures.prefix(10), [])
        XCTAssertEqual(failures.count, 0)
        for reached in [starts, afterTheNaps, tooLate, earlyBedtimes, pastPlan, pastLatest] {
            XCTAssertGreaterThan(reached, 100)
        }
    }

    // MARK: - Over the real table

    /// Every month 0–36, every schedule that fits with bedtime from 18:00, each
    /// nap in turn short or long after the earlier ones as planned.
    func testReplanOverTheRealTable() throws {
        var failures: [String] = []
        var aboveCap = 0
        forEveryFittingDay { row, schedule, base in
            let bedtime = schedule.bedtimeMinutes
            for i in base.naps.indices {
                let before = base.naps.prefix(i).map { SleepDayFacts.Nap(start: $0.start, end: $0.end) }
                for actual in [row.shortNap - 1, row.shortNap / 2, base.naps[i].minutes + 45] {
                    let start = base.naps[i].start, end = start + actual
                    let plan = SleepDayPlan.make(row: row, schedule: schedule,
                                                 fit: nil, facts: .init(naps: before + [.init(start: start, end: end)]), now: end)
                    let longLast = actual > base.naps[i].minutes && i == base.naps.count - 1
                    let at = "m\(row.month) \(schedule.wakeMinutes)–\(bedtime) nap \(i) of \(base.napCount), \(actual) min"
                    if plan.bedtimeMinutes > bedtime { failures.append("\(at): bedtime later \(plan.bedtimeMinutes)") }
                    failures += layoutProblems(plan).map { "\(at): \($0)" }
                    if !longLast, let last = plan.windows.last, last.minutes < row.shortestWindow {
                        failures.append("\(at): last window \(last.minutes) under the shortest")
                    }
                    let added = plan.naps.dropFirst(base.napCount).filter { $0.state == .planned }
                    if added.contains(where: { $0.plannedMinutes != row.shortNap }) {
                        failures.append("\(at): added nap \(added.map(\.minutes)) not the short nap")
                    }
                    let future = plan.windows.filter { $0.start >= end }
                    if future.contains(where: { $0.minutes > row.windowCap }) {
                        // Allowed only where neither fix fits: bedtime at its
                        // earliest and no room for a bridge nap.
                        let limit = max(bedtime - SleepDayRules.earlyBedtimeLimitMinutes, SleepDayRules.earliestBedtimeMinutes)
                        let bridge = 2 * row.shortestWindow + row.shortNap
                        if plan.bedtimeMinutes == limit, bedtime - end < bridge, future.count == 1 {
                            aboveCap += 1
                        } else {
                            failures.append("\(at): window above the cap \(future.map(\.minutes)), bedtime \(plan.bedtimeMinutes)")
                        }
                    }
                }
            }
            let all = base.naps.map { SleepDayFacts.Nap(start: $0.start, end: $0.end) }
            let onPlan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: .init(naps: all), now: bedtime)
            if onPlan.windows != base.windows || onPlan.bedtimeMinutes != bedtime {
                failures.append("m\(row.month) \(schedule.wakeMinutes)–\(bedtime): a day on plan differs from the base")
            }
        }
        XCTAssertEqual(failures.prefix(20), [])
        XCTAssertEqual(failures.count, 0)
        XCTAssertGreaterThan(aboveCap, 0, "the one-nap days where neither fix fits are reached")
    }

    /// A morning far from the schedule's keeps the same limits as the rest of
    /// the day: no window over the cap or under the shortest, bedtime never later.
    func testMorningFarFromTheScheduleKeepsTheLimits() throws {
        let early = SleepDayPlan.make(row: try row(18), schedule: schedule(300, 1200),
                                      fit: nil, facts: .init(wakeMinutes: 270), now: 270)
        XCTAssertEqual(early.windows.map(\.minutes), [375, 375], "at the cap, bedtime earlier")
        XCTAssertEqual(early.bedtimeMinutes, 1185)
        let late = SleepDayPlan.make(row: try row(21), schedule: schedule(510, 1110),
                                     fit: nil, facts: .init(wakeMinutes: 588), now: 588)
        XCTAssertEqual(late.windows.map(\.minutes), [225, 225], "the nap shrinks so the windows keep the shortest")
        XCTAssertEqual(late.naps.map(\.minutes), [72])

        var failures: [String] = []
        var aboveCap = 0
        forEveryFittingDay { row, schedule, _ in
            let bedtime = schedule.bedtimeMinutes
            for wake in stride(from: schedule.wakeMinutes - 90, through: schedule.wakeMinutes + 150, by: 30)
            where wake != schedule.wakeMinutes {
                let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: .init(wakeMinutes: wake), now: wake)
                let at = "m\(row.month) \(schedule.wakeMinutes)–\(bedtime) woke \(wake)"
                if plan.bedtimeMinutes > bedtime { failures.append("\(at): bedtime later \(plan.bedtimeMinutes)") }
                failures += layoutProblems(plan).map { "\(at): \($0)" }
                if plan.windows.contains(where: { $0.minutes < row.shortestWindow }) {
                    failures.append("\(at): window under the shortest \(plan.windows.map(\.minutes))")
                }
                if plan.windows.contains(where: { $0.minutes > row.windowCap }) {
                    let limit = max(bedtime - SleepDayRules.earlyBedtimeLimitMinutes, SleepDayRules.earliestBedtimeMinutes)
                    if plan.bedtimeMinutes == limit, plan.naps.count <= 1 { aboveCap += 1 } else {
                        failures.append("\(at): window above the cap \(plan.windows.map(\.minutes))")
                    }
                }
            }
        }
        XCTAssertEqual(failures.prefix(20), [])
        XCTAssertEqual(failures.count, 0)
        XCTAssertGreaterThan(aboveCap, 0)
    }

    /// An added bridge nap is the short-nap length; the missed sleep goes to
    /// the next planned nap.
    func testAddedBridgeNapIsTheShortNapLength() throws {
        let row = try row(7), schedule = schedule(330, 1080)
        let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: .init(naps: [.init(start: 475, end: 495)]), now: 495)
        XCTAssertEqual(plan.naps.map(\.plannedMinutes), [96, 150, row.shortNap])
        XCTAssertEqual(plan.windows.map(\.minutes), [145, 115, 140, 140])
        XCTAssertEqual(plan.changes, [.shortNap, .napAdded])
        XCTAssertEqual(layoutProblems(plan), [])
    }

    // MARK: - An overdue nap that no longer fits

    /// 3 months on 07:00–21:00, three naps done as planned, a minute past
    /// bedtime: no early-bedtime rule holds at this age, and the plan used to
    /// keep a fourth nap overdue at 18:06, 175 minutes late.
    func testAnOverdueNapPastBedtimeAtThreeMonthsEndsTheDay() throws {
        let row = try row(3), schedule = schedule(420, 1260)
        let facts = SleepDayFacts(naps: [.init(start: 515, end: 579), .init(start: 684, end: 781),
                                         .init(start: 896, end: 961)])

        let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: 1261)

        XCTAssertEqual(plan.nextSleep, .night(bedtimeMinutes: plan.bedtimeMinutes))
        XCTAssertNil(plan.overdueMinutes)
        XCTAssertFalse(plan.naps.contains { $0.state == .overdue })
        XCTAssertLessThanOrEqual(plan.bedtimeMinutes, 1260)
        XCTAssertEqual(layoutProblems(plan), [])
    }

    /// At every age, on the age's own schedule, with the naps logged as
    /// planned up to any count and at every five minutes of the day: an
    /// overdue last nap is the next sleep only while a nap begun now still
    /// fits.
    func testAnOverdueNextNapAlwaysStillFits() {
        for month in 0...36 {
            guard let row = SleepUsualTable.row(month: month) else { continue }
            let schedule = schedule(row.defaultWake, row.defaultBedtime)
            let base = SleepBasePlan.make(row: row, schedule: schedule)
            guard !base.isNightOnly else { continue }
            for logged in 0...base.naps.count {
                let facts = SleepDayFacts(naps: base.naps.prefix(logged).map { .init(start: $0.start, end: $0.end) })
                let from = logged == 0 ? schedule.wakeMinutes : base.naps[logged - 1].end
                for now in stride(from: from, through: schedule.bedtimeMinutes + 121, by: 5) {
                    let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: now)
                    let left = plan.naps.filter { $0.state == .planned || $0.state == .overdue }
                    if case .nap(_, overdue: true) = plan.nextSleep, left.count == 1 {
                        XCTAssertTrue(plan.napStillFits, "\(month) m, \(logged) naps, at \(now)")
                    }
                }
            }
        }
    }

    // MARK: - An abandoned day after a short one

    /// 6 months on 07:00–20:15, the wake logged and no nap by 11:34, after a
    /// full day with 10 minutes of day sleep: the day is too thin to follow,
    /// and its plain plan used to end at the schedule's 20:15 although
    /// yesterday's missing sleep moves the latest bedtime 30 minutes earlier.
    func testAnAbandonedDayEndsAtTheCarryOversBedtime() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        let facts = SleepDayFacts(wakeMinutes: 420, yesterday: .init(daySleepMinutes: 10, isFull: true))

        let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: 694)

        XCTAssertTrue(plan.abandoned)
        XCTAssertEqual(plan.carryOverMinutes, 30)
        XCTAssertEqual(plan.bedtimeMinutes, 1185)
        XCTAssertEqual(plan.scheduleBedtimeMinutes, 1215)
        XCTAssertEqual(plan.changes, [.bedtimeEarlier])
        XCTAssertEqual(layoutProblems(plan), [])
    }

    /// From the age the carry-over starts, every fitting schedule: an
    /// abandoned day never ends later than the carry-over allows.
    func testAnAbandonedDayNeverEndsPastTheLatestBedtime() {
        let yesterday = SleepDayFacts.PreviousDay(daySleepMinutes: 10, isFull: true)
        forEveryFittingDay { row, schedule, _ in
            guard row.month >= SleepDayRules.carryOverFromMonth else { return }
            let facts = SleepDayFacts(wakeMinutes: schedule.wakeMinutes, yesterday: yesterday)
            let now = schedule.wakeMinutes + row.windowCap + 61
            let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: now)
            guard plan.abandoned else { return }
            let carry = SleepDayPlan.carryOverMinutes(row: row, yesterday: yesterday)
            let latest = min(schedule.bedtimeMinutes,
                             max(schedule.bedtimeMinutes - carry, SleepDayRules.earliestBedtimeMinutes))
            XCTAssertEqual(plan.bedtimeMinutes, latest, "\(row.month) m on \(schedule.wakeMinutes)–\(schedule.bedtimeMinutes)")
            XCTAssertEqual(layoutProblems(plan), [], "\(row.month) m on \(schedule.wakeMinutes)–\(schedule.bedtimeMinutes)")
        }
    }

    // MARK: - Helpers

    private func row(_ month: Int) throws -> SleepUsualRow {
        try XCTUnwrap(SleepUsualTable.row(month: month))
    }

    private func schedule(_ wake: Int, _ bedtime: Int, naps: Int? = nil) -> SleepSchedule {
        SleepSchedule(wakeMinutes: wake, bedtimeMinutes: bedtime, napCount: naps,
                      hintsOn: true, wakeIsSet: true, bedtimeIsSet: true)
    }

    /// Every month 0–36 and every schedule on the half hour with bedtime from
    /// 18:00 that sits inside the schedule limits and fits the age, with naps.
    private func forEveryFittingDay(_ body: (SleepUsualRow, SleepSchedule, SleepBasePlan) -> Void) {
        for month in 0...36 {
            guard let row = SleepUsualTable.row(month: month) else { continue }
            for wake in stride(from: 300, through: 570, by: 30) {
                for bedtime in stride(from: max(wake + 30, 1080), through: SleepScheduleLimits.latestBedtime, by: 30)
                where SleepScheduleLimits.contains(wakeMinutes: wake, bedtimeMinutes: bedtime)
                    && SleepScheduleFit.check(row: row, wakeMinutes: wake, bedtimeMinutes: bedtime) == nil {
                    let schedule = schedule(wake, bedtime)
                    let base = SleepBasePlan.make(row: row, schedule: schedule)
                    if !base.isNightOnly { body(row, schedule, base) }
                }
            }
        }
    }

    /// The day runs wake → window → nap → … → window → bedtime with no gap.
    private func layoutProblems(_ plan: SleepDayPlan) -> [String] {
        var problems: [String] = []
        if plan.windows.count != plan.naps.count + 1 { problems.append("\(plan.windows.count) windows for \(plan.naps.count) naps") }
        var clock = plan.wakeMinutes
        for (i, window) in plan.windows.enumerated() {
            if window.start != clock || window.minutes < 0 { problems.append("window \(i) at \(window)") }
            clock = window.end
            if i < plan.naps.count {
                if plan.naps[i].start != clock || plan.naps[i].minutes <= 0 { problems.append("nap \(i) at \(plan.naps[i])") }
                clock = plan.naps[i].end
            }
        }
        if clock != plan.bedtimeMinutes { problems.append("ends at \(clock), not at bedtime \(plan.bedtimeMinutes)") }
        return problems
    }

    private func made(from row: SleepUsualRow, shortNap: Int? = nil, cap: Int? = nil) -> SleepUsualRow {
        SleepUsualRow(month: row.month, shortestWindow: row.shortestWindow, usualWindow: row.usualWindow,
                      longestUsualWindow: row.longestUsualWindow, windowCap: cap ?? row.windowCap,
                      daySleep: row.daySleep, usualDay: row.usualDay, night: row.night, usualNight: row.usualNight,
                      defaultWake: row.defaultWake, defaultBedtime: row.defaultBedtime,
                      longestNap: row.longestNap, shortNap: shortNap ?? row.shortNap, lateStart: row.lateStart,
                      saneNap: row.saneNap, saneNight: row.saneNight,
                      dayReminder: row.dayReminder, nightReminder: row.nightReminder,
                      naps: row.naps, usualNaps: row.usualNaps, totalHours: row.totalHours,
                      weakEvidence: row.weakEvidence, interpolated: row.interpolated)
    }
}
