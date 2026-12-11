import XCTest
@testable import BabyBloom

/// The day's edges on top of the re-plan: yesterday's carry-over and the four
/// early-bedtime rules, a short night, thin data, the shown values and the
/// new age. Times are minutes from midnight. The 6-month day on 07:00–20:15
/// is the usual example: windows 120/140/160/180, naps 09:00 (62 min), 12:22
/// (93 min) and 16:35 (40 min, the bridge); the cap is 210, the shortest
/// window 105.
final class SleepDayEdgesTests: XCTestCase {

    private let twoNaps: [SleepDayFacts.Nap] = [.init(start: 540, end: 602), .init(start: 742, end: 835)]

    // MARK: - Early bedtime

    /// Never before 17:00, never more than an hour before the schedule's
    /// bedtime, never after it (unless a nap runs past it), and an applied
    /// early bedtime is the plan's bedtime. Every month's default schedule,
    /// with no, short, usual and long naps logged up to now, every 15 minutes,
    /// with and without a whole missed day yesterday.
    func testEarlyBedtimeNeverBeforeTheLimits() throws {
        var checked = 0
        for month in 0...36 {
            let row = try row(month)
            let schedule = schedule(row.defaultWake, row.defaultBedtime)
            let base = SleepBasePlan.make(row: row, schedule: schedule)
            guard !base.isNightOnly else { continue }
            let sched = schedule.bedtimeMinutes
            let floor = min(sched, max(sched - 60, 1020))
            for count in 0...base.napCount {
                for length in [25, row.shortNap, 90] {
                    var naps: [SleepDayFacts.Nap] = []
                    var clock = schedule.wakeMinutes
                    for _ in 0..<count {
                        clock += row.usualWindow
                        naps.append(.init(start: clock, end: clock + length))
                        clock += length
                    }
                    for yesterday in [nil, SleepDayFacts.PreviousDay(daySleepMinutes: 0, isFull: true)] {
                        for now in stride(from: schedule.wakeMinutes, through: sched + 60, by: 15) {
                            let logged = naps.filter { $0.start < now }.map { nap in
                                SleepDayFacts.Nap(start: nap.start, end: nap.end.flatMap { $0 <= now ? $0 : nil })
                            }
                            var facts = SleepDayFacts(wakeMinutes: schedule.wakeMinutes, naps: logged)
                            facts.yesterday = yesterday
                            let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: now)
                            let label = "month \(month), \(count)×\(length), yesterday \(yesterday != nil), now \(now)"
                            checked += 1
                            if let early = plan.earlyBedtime {
                                XCTAssertGreaterThanOrEqual(early.bedtimeMinutes, floor, label)
                                XCTAssertLessThanOrEqual(early.bedtimeMinutes, sched, label)
                                if early.applied { XCTAssertEqual(early.bedtimeMinutes, plan.bedtimeMinutes, label) }
                                if month < 4 { XCTAssertNotEqual(early.reason, .longWindow, label) }
                            }
                            if !plan.naps.contains(where: { $0.state == .running }) {
                                // A logged nap that ended past bedtime moves it: a fact never moves.
                                let lastLogged = logged.compactMap(\.end).max() ?? 0
                                XCTAssertGreaterThanOrEqual(plan.bedtimeMinutes, floor, label)
                                XCTAssertLessThanOrEqual(plan.bedtimeMinutes, max(sched, lastLogged), label)
                            }
                            if month < 4 { XCTAssertEqual(plan.carryOverMinutes, 0, label) }
                        }
                    }
                }
            }
        }
        XCTAssertGreaterThan(checked, 10_000)
    }

    /// Two good naps, then nothing: at 16:40 the bridge is 5 min late and the
    /// window would pass the cap by more than an hour, so 19:15 is offered
    /// while the bridge still fits; at 18:00 a short nap and the shortest
    /// window no longer fit before 20:15, the bridge goes and bedtime is 19:15.
    func testLongWindowOffersThenAppliesEarlyBedtime() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        let facts = SleepDayFacts(wakeMinutes: 420, naps: twoNaps)

        let offered = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: 1000)
        XCTAssertEqual(offered.overdueMinutes, 5)
        XCTAssertEqual(offered.earlyBedtime, .init(reason: .longWindow, bedtimeMinutes: 1155, applied: false))
        XCTAssertEqual(offered.bedtimeMinutes, 1215)
        XCTAssertEqual(offered.nextSleep, .nap(startMinutes: 995, overdue: true))

        let stillFits = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: 1070)
        XCTAssertEqual(stillFits.overdueMinutes, 75, "1070 + 40 + 105 = 1215: the bridge still fits")
        XCTAssertEqual(stillFits.earlyBedtime?.applied, false)

        let atSix = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: 1080)
        XCTAssertNil(atSix.overdueMinutes)
        XCTAssertEqual(atSix.earlyBedtime, .init(reason: .longWindow, bedtimeMinutes: 1155, applied: true))
        XCTAssertEqual(atSix.bedtimeMinutes, 1155)
        XCTAssertEqual(atSix.naps.count, 2)
        XCTAssertEqual(atSix.windows.map(\.minutes), [120, 140, 320])
        XCTAssertEqual(atSix.nextSleep, .night(bedtimeMinutes: 1155))
        XCTAssertTrue(atSix.changes.isSuperset(of: [.bedtimeEarlier, .napRemoved]))
        XCTAssertEqual(atSix.lastRealSleepEndMinutes, 835)
    }

    /// The day sleep is done (270 of 270): offered at 17:40, applied at 18:00.
    func testDaySleepDoneReason() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        let facts = SleepDayFacts(wakeMinutes: 420, naps: [.init(start: 540, end: 675), .init(start: 800, end: 935)])

        let offered = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: 1060)
        XCTAssertEqual(offered.overdueMinutes, 16)
        XCTAssertEqual(offered.earlyBedtime, .init(reason: .daySleepDone, bedtimeMinutes: 1155, applied: false))

        let applied = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: 1080)
        XCTAssertEqual(applied.earlyBedtime, .init(reason: .daySleepDone, bedtimeMinutes: 1155, applied: true))
        XCTAssertEqual(applied.bedtimeMinutes, 1155)
        XCTAssertEqual(applied.windows.map(\.minutes), [120, 125, 220])
    }

    /// Three naps under 30 min: no real nap is left, but 19:15 (the 60-min
    /// limit) leaves 6 h 10 min after the last nap, and a bridge after its
    /// short window does not fit: the day with two bridges stands and 19:15 is
    /// offered. Once the first bridge is late and a short nap no longer fits,
    /// 19:15 is the bedtime.
    func testShortNapsReasonOffersTheEarlyBedtime() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        let facts = SleepDayFacts(wakeMinutes: 420, naps: [.init(start: 540, end: 565), .init(start: 640, end: 665),
                                                           .init(start: 760, end: 785)])
        let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: 800)
        XCTAssertEqual(plan.earlyBedtime, .init(reason: .shortNaps, bedtimeMinutes: 1155, applied: false))
        XCTAssertEqual(plan.bedtimeMinutes, 1215)
        XCTAssertEqual(plan.naps.count, 5)
        XCTAssertEqual([plan.naps[3].start, plan.naps[3].end], [876, 916])
        XCTAssertEqual(plan.naps[3].state, .planned)
        XCTAssertNil(plan.overdueMinutes)
        XCTAssertEqual(layoutProblems(plan), [])

        let late = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: 1080)
        XCTAssertEqual(late.earlyBedtime, .init(reason: .shortNaps, bedtimeMinutes: 1155, applied: true))
        XCTAssertEqual(late.bedtimeMinutes, 1155)
        XCTAssertEqual(late.naps.count, 3)
        XCTAssertNil(late.overdueMinutes)
    }

    /// With no new facts, an applied early bedtime stays applied and never
    /// moves later as the evening goes on, even once a bridge of the day
    /// before the rule would have started.
    func testAppliedEarlyBedtimeHoldsAsTimePasses() throws {
        let days: [(month: Int, schedule: SleepSchedule, naps: [SleepDayFacts.Nap])] = [
            (5, schedule(420, 1230), [.init(start: 591, end: 681), .init(start: 790, end: 807),
                                      .init(start: 961, end: 976)]),
            (6, schedule(420, 1215), [.init(start: 540, end: 565), .init(start: 640, end: 665),
                                      .init(start: 760, end: 785)]),
        ]
        for day in days {
            let row = try row(day.month)
            let facts = SleepDayFacts(wakeMinutes: 420, naps: day.naps)
            var applied: Int?
            for now in stride(from: day.naps.last!.end! + 1, to: day.schedule.bedtimeMinutes, by: 1) {
                let plan = SleepDayPlan.make(row: row, schedule: day.schedule, fit: nil, facts: facts, now: now)
                XCTAssertEqual(layoutProblems(plan), [], "month \(day.month) at \(now)")
                if let before = applied {
                    XCTAssertEqual(plan.earlyBedtime?.applied, true, "month \(day.month) at \(now)")
                    XCTAssertLessThanOrEqual(plan.bedtimeMinutes, before, "month \(day.month) at \(now)")
                }
                if plan.earlyBedtime?.applied == true { applied = plan.bedtimeMinutes }
            }
            XCTAssertNotNil(applied, "month \(day.month)")
        }
    }

    /// 80 min of day sleep against at least 135: offered at 16:40, applied at
    /// 18:00.
    func testLittleDaySleepReason() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        let facts = SleepDayFacts(wakeMinutes: 420, naps: [.init(start: 540, end: 580), .init(start: 720, end: 760)])

        let offered = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: 1000)
        XCTAssertEqual(offered.earlyBedtime, .init(reason: .littleDaySleep, bedtimeMinutes: 1155, applied: false))
        XCTAssertEqual(offered.overdueMinutes, 80)

        let applied = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: 1080)
        XCTAssertEqual(applied.earlyBedtime, .init(reason: .littleDaySleep, bedtimeMinutes: 1155, applied: true))
        XCTAssertEqual(applied.bedtimeMinutes, 1155)
    }

    /// The rules check the evening only: with real naps still to come nothing
    /// is offered.
    func testNoEarlyBedtimeWhileRealNapsAreLeft() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        let facts = SleepDayFacts(wakeMinutes: 420, naps: [.init(start: 540, end: 580)])
        let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: 700)
        XCTAssertNil(plan.earlyBedtime)
        XCTAssertEqual(plan.bedtimeMinutes, 1215)
    }

    /// "Put down" and a running nap keep the four rules out.
    func testPutDownAndRunningNapKeepTheRulesOut() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        let putDown = SleepDayPlan.make(row: row, schedule: schedule,
                                        fit: nil, facts: .init(wakeMinutes: 420, naps: twoNaps, putDownMinutes: 1060), now: 1060)
        XCTAssertNil(putDown.earlyBedtime)
        XCTAssertEqual(putDown.naps[2].start, 1060)
        XCTAssertEqual(putDown.bedtimeMinutes, 1215)

        let running = SleepDayPlan.make(row: row, schedule: schedule,
                                        fit: nil, facts: .init(wakeMinutes: 420, naps: twoNaps + [.init(start: 1060, end: nil)]), now: 1080)
        XCTAssertNil(running.earlyBedtime)
        XCTAssertNil(running.nextSleep)
    }

    /// A nap that runs past bedtime: bedtime is its expected end and the last
    /// window is empty.
    func testRunningNapPastBedtime() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        let facts = SleepDayFacts(wakeMinutes: 420, naps: twoNaps + [.init(start: 1180, end: nil)])
        let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: 1230)
        XCTAssertEqual(plan.naps.last?.state, .running)
        XCTAssertEqual(plan.naps.last?.end, 1230)
        XCTAssertEqual(plan.bedtimeMinutes, 1230)
        XCTAssertEqual(plan.windows.last?.minutes, 0)
        XCTAssertNil(plan.earlyBedtime)
        XCTAssertNil(plan.nextSleep)
    }

    /// After a short last nap E counts from the shortest window, not the cap:
    /// a newborn's three short naps end at 20:55, bedtime 21:35.
    func testShortLastNapCountsFromTheShortestWindow() throws {
        let row = try row(0), schedule = schedule(420, 1350)
        let facts = SleepDayFacts(wakeMinutes: 420, naps: [.init(start: 1100, end: 1125), .init(start: 1170, end: 1195),
                                                           .init(start: 1230, end: 1255)])
        let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: 1260)
        XCTAssertEqual(plan.earlyBedtime, .init(reason: .shortNaps, bedtimeMinutes: 1295, applied: true))
        XCTAssertEqual(plan.bedtimeMinutes, 1295, "1255 + the shortest window 40")
    }

    // MARK: - Yesterday's carry-over

    /// From 4 months, after a full day more than 60 min under the low end:
    /// a quarter of it, at most 30, off the evening.
    func testCarryOverOnlyAfterAFullDayAndFromFourMonths() throws {
        let six = try row(6), four = try row(4), three = try row(3)   // day sleep from 135; 4 months from 180
        XCTAssertEqual(SleepDayPlan.carryOverMinutes(row: six, yesterday: .init(daySleepMinutes: 60, isFull: true)), 19)
        XCTAssertEqual(SleepDayPlan.carryOverMinutes(row: six, yesterday: .init(daySleepMinutes: 74, isFull: true)), 15)
        XCTAssertEqual(SleepDayPlan.carryOverMinutes(row: six, yesterday: .init(daySleepMinutes: 75, isFull: true)), 0,
                       "60 under is not more than 60")
        XCTAssertEqual(SleepDayPlan.carryOverMinutes(row: six, yesterday: .init(daySleepMinutes: 0, isFull: true)), 30)
        XCTAssertEqual(SleepDayPlan.carryOverMinutes(row: six, yesterday: .init(daySleepMinutes: 60, isFull: false)), 0,
                       "a day not fully logged says nothing")
        XCTAssertEqual(SleepDayPlan.carryOverMinutes(row: six, yesterday: nil), 0)
        XCTAssertEqual(SleepDayPlan.carryOverMinutes(row: four, yesterday: .init(daySleepMinutes: 100, isFull: true)), 20)
        XCTAssertEqual(SleepDayPlan.carryOverMinutes(row: three, yesterday: .init(daySleepMinutes: 0, isFull: true)), 0)

        var facts = SleepDayFacts(wakeMinutes: 420)
        facts.yesterday = .init(daySleepMinutes: 60, isFull: true)
        let plan = SleepDayPlan.make(row: six, schedule: schedule(420, 1215), fit: nil, facts: facts, now: 430)
        XCTAssertEqual(plan.carryOverMinutes, 19)
        XCTAssertEqual(plan.bedtimeMinutes, 1196)
        XCTAssertEqual(plan.scheduleBedtimeMinutes, 1215)
        XCTAssertEqual(layoutProblems(plan), [])

        facts.yesterday = .init(daySleepMinutes: 0, isFull: true)
        let early = SleepDayPlan.make(row: three, schedule: schedule(420, 1215), fit: nil, facts: facts, now: 430)
        XCTAssertEqual(early.carryOverMinutes, 0)
        XCTAssertEqual(early.bedtimeMinutes, SleepDayPlan.make(row: three, schedule: schedule(420, 1215),
                                                               fit: nil, facts: .init(wakeMinutes: 420), now: 430).bedtimeMinutes)
    }

    /// The carry-over moves the latest bedtime; the early limit stays the
    /// schedule's: a long window with 30 min carried still ends at 19:15.
    func testCarryOverWithTheFourRules() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        var facts = SleepDayFacts(wakeMinutes: 420, naps: twoNaps)
        facts.yesterday = .init(daySleepMinutes: 0, isFull: true)

        let offered = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: 1000)
        XCTAssertEqual(offered.bedtimeMinutes, 1185)
        XCTAssertEqual(offered.overdueMinutes, 28)
        XCTAssertEqual(offered.earlyBedtime, .init(reason: .longWindow, bedtimeMinutes: 1155, applied: false))

        let applied = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: 1050)
        XCTAssertEqual(applied.earlyBedtime, .init(reason: .longWindow, bedtimeMinutes: 1155, applied: true))
        XCTAssertEqual(applied.bedtimeMinutes, 1155)
    }

    // MARK: - A short night

    /// 0.4 of what the night missed under its low end (615 at 6 months), at
    /// most 20, only when it missed more than 30.
    func testShortNightAddsDaySleep() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        XCTAssertEqual(SleepDayPlan.addedDaySleep(row: row, nightMinutes: 600), 0)
        XCTAssertEqual(SleepDayPlan.addedDaySleep(row: row, nightMinutes: 585), 0, "30 under is not more than 30")
        XCTAssertEqual(SleepDayPlan.addedDaySleep(row: row, nightMinutes: 584), 12)
        XCTAssertEqual(SleepDayPlan.addedDaySleep(row: row, nightMinutes: 560), 20)
        XCTAssertEqual(SleepDayPlan.addedDaySleep(row: row, nightMinutes: nil), 0)

        var facts = SleepDayFacts(wakeMinutes: 420)
        facts.nightMinutes = 500
        let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: 430)
        XCTAssertEqual(plan.addedDaySleepMinutes, 20)
        XCTAssertEqual(plan.daySleepTargetMinutes, 215)
        XCTAssertEqual(plan.naps.map(\.plannedMinutes).compactMap { $0 }.reduce(0, +), 215)
        XCTAssertEqual(plan.windows.map(\.minutes), [115, 135, 155, 175])
        XCTAssertEqual(plan.bedtimeMinutes, 1215)
        XCTAssertEqual(layoutProblems(plan), [])
    }

    /// The short night's addition survives the fit of the day. Every month's
    /// default schedule, a night 100 min short: the planned naps hold the
    /// whole target, which gained what the range allows.
    func testShortNightAdditionSurvivesTheFit() throws {
        var checked = 0
        for month in 0...36 {
            let row = try row(month)
            let schedule = schedule(row.defaultWake, row.defaultBedtime)
            let base = SleepBasePlan.make(row: row, schedule: schedule)
            guard !base.isNightOnly else { continue }
            var facts = SleepDayFacts(wakeMinutes: schedule.wakeMinutes)
            facts.nightMinutes = row.night.lowerBound - 100
            let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: schedule.wakeMinutes)
            let upper = try XCTUnwrap(row.daySleepRange(napCount: base.napCount)).upperBound
            let expected = min(20, upper - base.daySleepMinutes)
            XCTAssertEqual(plan.addedDaySleepMinutes, max(0, expected), "month \(month)")
            XCTAssertEqual(plan.daySleepTargetMinutes, base.daySleepMinutes + plan.addedDaySleepMinutes, "month \(month)")
            XCTAssertEqual(plan.naps.compactMap(\.plannedMinutes).reduce(0, +), plan.daySleepTargetMinutes, "month \(month)")
            XCTAssertLessThanOrEqual(plan.bedtimeMinutes, schedule.bedtimeMinutes, "month \(month)")
            XCTAssertEqual(layoutProblems(plan), [], "month \(month)")
            checked += 1
        }
        XCTAssertGreaterThan(checked, 30)
    }

    // MARK: - Under 4 months (the full plan from birth)

    /// A 2-month day runs the short night and the four rules, except the long
    /// window, which starts at 4 months.
    func testTwoMonthDayRunsTheRulesButTheLongWindow() throws {
        let row = try row(2), schedule = schedule(420, 1305)   // cap 120, shortest 60, short nap 30

        var night = SleepDayFacts(wakeMinutes: 420)
        night.nightMinutes = 400
        let shortNight = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: night, now: 430)
        XCTAssertEqual(shortNight.addedDaySleepMinutes, 20)
        XCTAssertEqual(shortNight.daySleepTargetMinutes, 365)
        XCTAssertEqual(shortNight.naps.compactMap(\.plannedMinutes).reduce(0, +), 365)

        let five = (0..<5).map { SleepDayFacts.Nap(start: 490 + $0 * 95, end: 515 + $0 * 95) }
        let shortNaps = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: .init(wakeMinutes: 420, naps: five), now: 905)
        XCTAssertEqual(shortNaps.earlyBedtime, .init(reason: .shortNaps, bedtimeMinutes: 1245, applied: true))
        XCTAssertEqual(shortNaps.bedtimeMinutes, 1245)
        XCTAssertEqual(layoutProblems(shortNaps), [])

        let little = SleepDayFacts(wakeMinutes: 420, naps: [.init(start: 480, end: 520), .init(start: 600, end: 640),
                                                           .init(start: 720, end: 760), .init(start: 840, end: 880)])
        let littlePlan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: little, now: 1010)
        XCTAssertEqual(littlePlan.earlyBedtime, .init(reason: .littleDaySleep, bedtimeMinutes: 1245, applied: false))

        // 360 min of good naps, then a 195-min window: over the cap by more
        // than an hour, yet no long-window rule before 4 months. The last
        // nap, 42 minutes late, no longer fits before 21:45: the day ends.
        let good = SleepDayFacts(wakeMinutes: 420, naps: [.init(start: 480, end: 570), .init(start: 660, end: 750),
                                                         .init(start: 840, end: 930), .init(start: 1020, end: 1110)])
        let goodPlan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: good, now: 1230)
        XCTAssertNil(goodPlan.overdueMinutes)
        XCTAssertEqual(goodPlan.nextSleep, .night(bedtimeMinutes: goodPlan.bedtimeMinutes))
        XCTAssertNil(goodPlan.earlyBedtime)
    }

    // MARK: - Thin data

    /// The first day: the next window is the usual one from the last real
    /// sleep, not the plan's.
    func testFirstDayUsesTheUsualWindow() throws {
        let row = try row(6), schedule = schedule(420, 1215)   // usual window 150
        var morning = SleepDayFacts(wakeMinutes: 420)
        morning.history = .firstDay
        let fresh = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: morning, now: 430)
        XCTAssertEqual(fresh.windows.first?.minutes, 150)
        XCTAssertEqual(fresh.naps.first?.start, 570)
        XCTAssertEqual(fresh.nextSleep, .nap(startMinutes: 570, overdue: false))
        XCTAssertEqual(fresh.bedtimeMinutes, 1215)
        XCTAssertEqual(layoutProblems(fresh), [])

        var afterNap = SleepDayFacts(wakeMinutes: 420, naps: [.init(start: 540, end: 580)])
        afterNap.history = .firstDay
        let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: afterNap, now: 600)
        XCTAssertEqual(plan.windows[1].minutes, 150)
        XCTAssertEqual(plan.naps[1].start, 730)
        XCTAssertEqual(layoutProblems(plan), [])

        // A nap running as planned shows the next one where it will be once
        // it ends: the usual window from its expected end.
        func withNap(_ end: Int?, history: SleepDayFacts.History, now: Int) -> SleepDayPlan {
            var facts = SleepDayFacts(wakeMinutes: 420, naps: [.init(start: 570, end: end)])
            facts.history = history
            return SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: now)
        }
        let running = withNap(nil, history: .firstDay, now: 590)
        let expected = running.naps[0].end
        let ended = withNap(expected, history: .firstDay, now: expected)
        XCTAssertEqual(running.windows, ended.windows)
        XCTAssertEqual(running.bedtimeMinutes, ended.bedtimeMinutes)
        XCTAssertEqual(running.naps[1].start, expected + 150)
        // A later day keeps the plan's own window, so the case above is the
        // first day's.
        XCTAssertNotEqual(withNap(nil, history: .days, now: 590).naps[1].start, expected + 150)
    }

    /// No record at all: the plain plan from the schedule; facts are ignored.
    func testNoRecordIsThePlainSchedulePlan() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        var facts = SleepDayFacts(wakeMinutes: 500, naps: [.init(start: 540, end: 560)])
        facts.history = .noRecord
        let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: 600)
        let base = SleepBasePlan.make(row: row, schedule: schedule)
        XCTAssertEqual(plan.wakeMinutes, 420)
        XCTAssertEqual(plan.windows, base.windows)
        XCTAssertEqual(plan.naps.map(\.start), [540, 742, 995])
        XCTAssertEqual(plan.naps.map(\.state), [.planned, .planned, .planned])
        XCTAssertNil(plan.overdueMinutes)
        XCTAssertFalse(plan.seemsNotLogged)
        XCTAssertEqual(plan.changes, [])
        XCTAssertNil(plan.earlyBedtime)
        XCTAssertFalse(plan.abandoned)
        XCTAssertEqual(plan.nextSleep, .nap(startMinutes: 742, overdue: false))
    }

    /// Fewer than half the naps logged and nothing for longer than the cap
    /// plus an hour: the morning plan as planned.
    func testAbandonedDayShowsTheMorningPlan() throws {
        let row = try row(6), schedule = schedule(420, 1215)

        let wakeOnly = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: .init(wakeMinutes: 420), now: 700)
        XCTAssertTrue(wakeOnly.abandoned, "700 − 420 = 280 > 210 + 60")
        XCTAssertEqual(wakeOnly.naps.map(\.state), [.planned, .planned, .planned])
        XCTAssertNil(wakeOnly.overdueMinutes)
        XCTAssertEqual(wakeOnly.changes, [])
        XCTAssertEqual(wakeOnly.nextSleep, .nap(startMinutes: 742, overdue: false))

        let notYet = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: .init(wakeMinutes: 420), now: 690)
        XCTAssertFalse(notYet.abandoned)
        XCTAssertEqual(notYet.overdueMinutes, 150)

        let oneNap = SleepDayFacts(wakeMinutes: 420, naps: [.init(start: 540, end: 602)])
        XCTAssertTrue(SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: oneNap, now: 873).abandoned)
        XCTAssertFalse(SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: oneNap, now: 872).abandoned)

        XCTAssertFalse(SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: .init(naps: []), now: 900).abandoned,
                       "no logged wake: nothing was started, so nothing was abandoned")
        XCTAssertFalse(SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: .init(wakeMinutes: 420, naps: twoNaps),
                                         now: 1150).abandoned, "half the naps logged")
    }

    // MARK: - Shown values

    func testRoundingTable() {
        let table: [(Int, Int)] = [(1, 0), (2, 0), (3, 5), (4, 5), (7, 5), (8, 10), (12, 10), (13, 15), (22, 20), (23, 25), (62, 60)]
        for (minutes, shown) in table {
            XCTAssertEqual(SleepPlanRounding.rounded(minutes), shown, "\(minutes)")
        }
        XCTAssertNil(SleepPlanRounding.timeLeft(0))
        XCTAssertNil(SleepPlanRounding.timeLeft(-3))
        for minutes in 1...4 { XCTAssertEqual(SleepPlanRounding.timeLeft(minutes), .soon, "\(minutes)") }
        XCTAssertEqual(SleepPlanRounding.timeLeft(6), .minutes(5))
        XCTAssertEqual(SleepPlanRounding.timeLeft(48), .minutes(50))
        XCTAssertNil(SleepPlanRounding.pastPlan(4))
        XCTAssertEqual(SleepPlanRounding.pastPlan(6), 5)
        XCTAssertEqual(SleepPlanRounding.pastPlan(85), 85)
    }

    // MARK: - A new age

    /// An age crossed with the plan unchanged still has a bedtime to move
    /// when the parent's bedtime is past the new age's limits (24 months,
    /// three naps set by hand, 07:00 to 23:00): its message is shown, and
    /// titled "the plan stays the same" in every language, never a raw key.
    func testAnUnchangedAgeStepWithABedtimeToMoveIsTitledThePlanStaysTheSame() throws {
        let schedule = { (month: Int) in
            SleepSchedule.resolve(wakeMinutes: 420, bedtimeMinutes: 1380, napCountManual: 3,
                                  hintsOn: true, correctedAgeMonths: month)
        }
        let step = try XCTUnwrap(SleepNewAge.step(referenceMonth: 23, currentMonth: 24, schedule: schedule))
        XCTAssertFalse(step.changed)
        XCTAssertNotNil(step.moveBedtimeTo, "a step with no move is moved past quietly")

        let plan = SleepDayPlan.make(row: SleepUsualTable.row(month: 24), schedule: schedule(24),
                                     fit: nil, facts: .init(wakeMinutes: 420), now: 480)
        let content = SleepNoticeContent(notice: .newAge(step), plan: plan, schedule: schedule(24),
                                         age: .init(month: 24, isCorrected: false), weakEvidence: false)
        XCTAssertNotEqual(content.title, "newage.same_title", "the key is missing from the table")
        XCTAssertEqual(content.title, "newage.same_title".l)
        XCTAssertEqual(content.action, .moveBedtime(try XCTUnwrap(step.moveBedtimeTo)))

        for language in SupportedLanguage.available {
            let url = try XCTUnwrap(Bundle.main.url(forResource: language.rawValue, withExtension: "json"))
            let table = try JSONDecoder().decode([String: String].self, from: Data(contentsOf: url))
            XCTAssertFalse(table["newage.same_title", default: ""].isEmpty, "\(language.rawValue).json")
        }
    }

    func testNewAgeAtEachFixedAge() throws {
        let schedule = schedule(420, 1215)
        for (reference, month) in [(2, 3), (3, 4), (4, 6), (6, 12), (12, 18), (18, 24)] {
            let step = try XCTUnwrap(SleepNewAge.step(referenceMonth: reference, currentMonth: month,
                                                      schedule: { _ in schedule }),
                                     "\(reference) → \(month)")
            XCTAssertEqual(step.month, month)
            XCTAssertTrue(step.changed, "\(reference) → \(month)")
            let before = SleepBasePlan.make(row: try row(reference), schedule: schedule)
            XCTAssertEqual(step.before.napCount, before.napCount)
            XCTAssertEqual(step.before.daySleepMinutes, SleepPlanRounding.rounded(before.daySleepMinutes))
        }
        XCTAssertEqual(SleepNewAge.step(referenceMonth: 2, currentMonth: 7, schedule: { _ in schedule })?.month, 6,
                       "several ages at once give one message, the highest")
        XCTAssertNil(SleepNewAge.step(referenceMonth: 5, currentMonth: 5, schedule: { _ in schedule }))
        XCTAssertNil(SleepNewAge.step(referenceMonth: 4, currentMonth: 5, schedule: { _ in schedule }))
        XCTAssertNil(SleepNewAge.step(referenceMonth: nil, currentMonth: 12, schedule: { _ in schedule }))
        XCTAssertNil(SleepNewAge.step(referenceMonth: 24, currentMonth: 30, schedule: { _ in schedule }))
    }

    func testNewAgeCompareWithThePreviousMessageAndSuggestABedtime() throws {
        let step = try XCTUnwrap(SleepNewAge.step(referenceMonth: 12, currentMonth: 18, schedule: { _ in schedule(420, 1350) }))
        XCTAssertEqual(step.before, .init(napCount: 2, daySleepMinutes: 195, longestWindowMinutes: 305))
        XCTAssertEqual(step.now, .init(napCount: 1, daySleepMinutes: 165, longestWindowMinutes: 385))
        XCTAssertEqual(step.moveBedtimeTo, 1335, "22:30 is too late a bedtime at 18 months")

        XCTAssertNil(SleepNewAge.step(referenceMonth: 12, currentMonth: 18, schedule: { _ in schedule(420, 1290) })?.moveBedtimeTo)
    }

    /// Each plan takes the schedule of its own age: default times, and a
    /// stored 0, which is Auto before 12 months.
    func testNewAgeComparesTwoPlansEachAtItsOwnAge() throws {
        func schedule(naps: Int?) -> (Int) -> SleepSchedule {
            { .resolve(wakeMinutes: nil, bedtimeMinutes: nil, napCountManual: naps, hintsOn: nil,
                       correctedAgeMonths: $0) }
        }
        let defaults = schedule(naps: nil)
        let step = try XCTUnwrap(SleepNewAge.step(referenceMonth: 2, currentMonth: 3, schedule: defaults))
        let before = SleepBasePlan.make(row: try row(2), schedule: defaults(2))
        XCTAssertEqual(step.before.daySleepMinutes, SleepPlanRounding.rounded(before.daySleepMinutes))
        let mixed = SleepBasePlan.make(row: try row(2), schedule: defaults(3))
        XCTAssertNotEqual(step.before.daySleepMinutes, SleepPlanRounding.rounded(mixed.daySleepMinutes))

        let noNaps = try XCTUnwrap(SleepNewAge.step(referenceMonth: 6, currentMonth: 12, schedule: schedule(naps: 0)))
        XCTAssertGreaterThan(noNaps.before.napCount, 0)
        XCTAssertEqual(noNaps.now.napCount, 0)
        XCTAssertTrue(noNaps.changed)
    }

    /// The first plan sets the reference; only a shown message moves it.
    func testNewAgeReferenceIsMarkedOnlyWhenShown() throws {
        let name = "SleepDayEdgesTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = SleepPlanDeviceSettings(defaults: defaults)
        let baby = UUID(), other = UUID()

        XCTAssertNil(settings.newAgeReference(babyID: baby))
        settings.startNewAgeReference(babyID: baby, month: 2)
        settings.startNewAgeReference(babyID: baby, month: 5)
        XCTAssertEqual(settings.newAgeReference(babyID: baby), 2, "only the first plan sets it")

        let step = try XCTUnwrap(SleepNewAge.step(referenceMonth: settings.newAgeReference(babyID: baby), currentMonth: 4,
                                                  schedule: { _ in schedule(420, 1215) }))
        XCTAssertEqual(step.month, 4)
        XCTAssertEqual(settings.newAgeReference(babyID: baby), 2, "working the step out stores nothing")

        settings.markNewAgeShown(babyID: baby, month: step.month)
        XCTAssertEqual(SleepPlanDeviceSettings(defaults: defaults).newAgeReference(babyID: baby), 4)
        XCTAssertNil(SleepNewAge.step(referenceMonth: 4, currentMonth: 4, schedule: { _ in schedule(420, 1215) }))
        XCTAssertNil(settings.newAgeReference(babyID: other), "kept per baby")
    }

    // MARK: - Next sleep

    func testNextSleep() throws {
        let row = try row(6), schedule = schedule(420, 1215)
        XCTAssertEqual(SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: .init(wakeMinutes: 420), now: 430).nextSleep,
                       .nap(startMinutes: 540, overdue: false))
        XCTAssertEqual(SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: .init(wakeMinutes: 420, naps: twoNaps),
                                         now: 900).nextSleep, .nap(startMinutes: 995, overdue: false))
        let afterThree = twoNaps + [.init(start: 995, end: 1035)]
        XCTAssertEqual(SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: .init(wakeMinutes: 420, naps: afterThree),
                                         now: 1040).nextSleep, .night(bedtimeMinutes: 1215))
        XCTAssertNil(SleepDayPlan.make(row: row, schedule: schedule,
                                       fit: nil, facts: .init(wakeMinutes: 420, naps: [.init(start: 540, end: nil)]), now: 560).nextSleep)
    }

    // MARK: - Helpers

    private func row(_ month: Int) throws -> SleepUsualRow {
        try XCTUnwrap(SleepUsualTable.row(month: month))
    }

    private func schedule(_ wake: Int, _ bedtime: Int) -> SleepSchedule {
        SleepSchedule(wakeMinutes: wake, bedtimeMinutes: bedtime, napCount: nil,
                      hintsOn: true, wakeIsSet: true, bedtimeIsSet: true)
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
}
