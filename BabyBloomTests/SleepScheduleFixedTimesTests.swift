import SwiftData
import XCTest
@testable import BabyBloom

/// The parent's fixed nap times: the plan that reads them, the day's rules on
/// it, and the schedule screen's edit model. The 6-month day on 07:00–20:15
/// at three naps is the usual example (base naps 09:00, 12:22, 16:35).
final class SleepScheduleFixedTimesTests: XCTestCase {

    private typealias Edit = SleepScheduleEdit

    override func setUp() {
        super.setUp()
        // Fixed nap times are 1.6's; their flag-off side is in FlagOffTests.
        forceRhythm(true)
    }

    private func row(_ month: Int) throws -> SleepUsualRow { try XCTUnwrap(SleepUsualTable.row(month: month)) }

    private func schedule(_ wake: Int, _ bedtime: Int, naps: Int?, fixed: [Int?] = []) -> SleepSchedule {
        SleepSchedule(wakeMinutes: wake, bedtimeMinutes: bedtime, napCount: naps, hintsOn: true,
                      wakeIsSet: true, bedtimeIsSet: true, fixedNapTimes: fixed)
    }

    private func free(_ naps: Int) -> [Int?] { Array(repeating: nil, count: 2 * naps) }

    private func points(_ plan: SleepBasePlan) -> [Int] { plan.naps.flatMap { [$0.start, $0.end] } }

    /// A 6-month baby on 07:00–20:15, nap count Auto.
    private func edit(naps: Int? = nil, fixed: [Int]? = nil) -> Edit {
        Edit(saved: .init(wakeMinutes: 420, bedtimeMinutes: 1215, napCount: naps, fixedNapTimes: fixed), ageMonths: 6)
    }

    // MARK: The plan

    func testFixedTimesGiveTheSolversPlanAndNothingElseDoes() throws {
        let row = try row(6)
        var fixed = free(3)
        fixed[2] = 770
        let solved = try XCTUnwrap(SleepBasePlan.solved(row: row, wakeMinutes: 420, bedtimeMinutes: 1215, fixed: fixed))
        XCTAssertEqual(SleepBasePlan.make(row: row, schedule: schedule(420, 1215, naps: 3, fixed: fixed)), solved)
        XCTAssertEqual(solved.naps[1].start, 770)
        // A fit is not read beside fixed times.
        let fit = SleepFit(fullDays: 7, recentCounts: [3, 3, 3, 3, 3],
                           positions: [3: .init(windows: [150, 150, 150, 150], naps: [60, 60, 30], days: 7)],
                           daySleepMedian: 150)
        XCTAssertEqual(SleepBasePlan.make(row: row, schedule: schedule(420, 1215, naps: 3, fixed: fixed), fit: fit),
                       solved)
        // Stored times read only beside the parent's count.
        let auto = SleepSchedule.resolve(wakeMinutes: 420, bedtimeMinutes: 1215, napCountManual: nil, hintsOn: nil,
                                         fixedNapTimes: [-1, -1, 770, -1, -1, -1], correctedAgeMonths: 6)
        XCTAssertFalse(auto.hasFixedTimes)
        XCTAssertEqual(SleepBasePlan.make(row: row, schedule: auto),
                       SleepBasePlan.make(row: row, schedule: schedule(420, 1215, naps: nil)))
    }

    /// Stored times the day no longer answers: the table's plan at the
    /// parent's count, with no fit.
    func testStoredTimesWithNoAnswerGiveTheTablesPlanAtTheParentsCount() throws {
        let row = try row(6)
        var fixed = free(3)
        fixed[0] = 425
        XCTAssertNil(SleepBasePlan.solved(row: row, wakeMinutes: 420, bedtimeMinutes: 1215, fixed: fixed))
        XCTAssertEqual(SleepBasePlan.make(row: row, schedule: schedule(420, 1215, naps: 3, fixed: fixed)),
                       SleepBasePlan.make(row: row, wakeMinutes: 420, bedtimeMinutes: 1215, napCount: 3))
    }

    // MARK: The day's rules on the solver's plan

    /// A nap logged ten minutes late that runs its planned length is done as
    /// planned: the next start keeps its time, so a fixed one does too.
    func testANapLoggedTenMinutesLateKeepsTheNextFixedStart() throws {
        let row = try row(6)
        var fixed = free(3)
        fixed[2] = 740
        let schedule = schedule(420, 1215, naps: 3, fixed: fixed)
        let base = SleepBasePlan.make(row: row, schedule: schedule)
        XCTAssertEqual(base.naps[1].start, 740)
        let first = base.naps[0]
        let facts = SleepDayFacts(naps: [.init(start: first.start + 10, end: first.end + 10)])
        let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: first.end + 10)
        XCTAssertEqual(plan.naps[0].state, .done(.fulfilled))
        XCTAssertEqual(plan.naps[1].start, 740)
    }

    /// A morning that starts early is re-solved from the real wake with the
    /// fixed times kept.
    func testAnEarlyWakeKeepsTheFixedStart() throws {
        let row = try row(6)
        var fixed = free(3)
        fixed[2] = 740
        let schedule = schedule(420, 1215, naps: 3, fixed: fixed)
        let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil,
                                     facts: SleepDayFacts(wakeMinutes: 395, naps: []), now: 400)
        XCTAssertEqual(plan.wakeMinutes, 395)
        XCTAssertEqual(plan.naps.count, 3)
        XCTAssertEqual(plan.naps[1].start, 740)
        XCTAssertNotEqual(plan.naps[0].start, SleepBasePlan.make(row: row, schedule: schedule).naps[0].start,
                          "the first nap moves with the wake")
    }

    // MARK: The count

    func testFixingTheFirstTimeMakesTheCountInUseTheParents() throws {
        var edit = edit()
        XCTAssertTrue(edit.isAutoNaps)
        let count = edit.napCount
        let start = try XCTUnwrap(edit.planNapTime(0))
        edit.fixNapTime(0, at: SleepScheduleSolver.nearestGrid(start) + 30)
        XCTAssertFalse(edit.isHeld)
        XCTAssertEqual(edit.saved.napCount, count)
        XCTAssertEqual(edit.saved.fixedNapTimes,
                       [SleepScheduleSolver.nearestGrid(start) + 30] + Array(repeating: -1, count: 2 * count - 1))
        XCTAssertFalse(edit.isAutoNaps)
        XCTAssertEqual(edit.napTimesState, .plan)
        XCTAssertEqual(edit.plan.naps[0].start, SleepScheduleSolver.nearestGrid(start) + 30)
    }

    func testBackToAutoWaitsUntilEveryTimeIsFree() throws {
        var edit = edit()
        edit.setNapTime(2)
        XCTAssertFalse(edit.canGoBackToAuto)
        let saved = edit.saved
        edit.backToAuto()
        XCTAssertEqual(edit.saved, saved, "no Back to Auto while a time is fixed")
        edit.clearAllNapTimes()
        XCTAssertNil(edit.saved.fixedNapTimes)
        XCTAssertNotNil(edit.saved.napCount, "the count stays the parent's")
        XCTAssertTrue(edit.canGoBackToAuto)
        edit.backToAuto()
        XCTAssertNil(edit.saved.napCount)
    }

    /// Clearing every time behind a held wake saves at once, so the count
    /// beside it still moves and keeps its newer number once the day fits.
    func testClearAllBehindAHeldWakeLeavesTheCountFree() throws {
        var edit = Edit(saved: .init(wakeMinutes: nil, bedtimeMinutes: nil, napCount: nil), ageMonths: 36)
        edit.setNapTime(0)
        let count = try XCTUnwrap(edit.saved.napCount)
        edit.set(.wake, to: 570)
        edit.set(.bedtime, to: 1110)
        XCTAssertNotNil(edit.misfit)
        edit.clearAllNapTimes()
        XCTAssertNil(edit.saved.fixedNapTimes)
        XCTAssertNil(edit.heldNaps)
        edit.increaseNaps()
        XCTAssertEqual(edit.napCount, count + 1)
        XCTAssertEqual(edit.saved.napCount, count + 1)
        edit.applyFix(bedtime: try XCTUnwrap(edit.misfit?.fixBedtimeMinutes))
        XCTAssertFalse(edit.isHeld)
        XCTAssertEqual(edit.saved.napCount, count + 1, "the newer count stands")
    }

    func testALowerCountFreesTheRemovedNapsAndAHigherOneAddsFreeNaps() throws {
        var edit = edit(naps: 3)
        edit.setNapTime(0)
        edit.setNapTime(4)
        XCTAssertEqual(edit.saved.fixedNapTimes?.filter { $0 >= 0 }.count, 2)
        let first = try XCTUnwrap(edit.fixedNapTime(0))
        edit.decreaseNaps()
        XCTAssertEqual(edit.shown.napCount, 2)
        XCTAssertEqual(edit.shown.fixedNapTimes, [first, nil, nil, nil])
        edit.increaseNaps()
        XCTAssertEqual(edit.shown.napCount, 3)
        XCTAssertEqual(edit.shown.fixedNapTimes, [first, nil, nil, nil, nil, nil])
    }

    // MARK: Set, held changes and the time to free

    /// Set fixes the value on screen: the table's own times stay its answer.
    func testSetKeepsThePlanOnScreen() throws {
        var edit = edit(naps: 3)
        let before = (0..<6).map { edit.planNapTime($0) }
        edit.setNapTime(2)
        XCTAssertEqual(edit.fixedNapTime(2), before[2].map(SleepScheduleSolver.nearestGrid))
        XCTAssertEqual(edit.napTimesState, .plan)
        for point in [0, 1, 3, 4, 5] {
            let shown = try XCTUnwrap(edit.planNapTime(point))
            XCTAssertLessThanOrEqual(abs(shown - (before[point] ?? 0)), 5, "point \(point)")
        }
    }

    /// A time with no answer is held: the store keeps the last answer, free
    /// values read a dash, one time is named, and undoing it ends the hold.
    func testAChangeWithNoAnswerIsHeldUntilUndoneOrTheNamedTimeIsFreed() throws {
        var edit = edit(naps: 3)
        edit.setNapTime(0)
        edit.setNapTime(1)
        let saved = edit.saved
        let end = try XCTUnwrap(edit.fixedNapTime(1))
        let start = try XCTUnwrap(edit.fixedNapTime(0))
        // A nap 30 minutes over the longest the age allows.
        let tooLong = start + edit.row!.longestNap + 30
        edit.fixNapTime(1, at: tooLong)
        XCTAssertTrue(edit.isHeld)
        XCTAssertEqual(edit.saved, saved)
        guard case .noAnswer(let named) = edit.napTimesState else { return XCTFail("\(edit.napTimesState)") }
        XCTAssertEqual(named, 0, "the start beside it, whose freeing lets the nap move")
        XCTAssertNil(edit.planNapTime(3), "free values read a dash")
        // Undone: back at the saved time.
        edit.fixNapTime(1, at: end)
        XCTAssertFalse(edit.isHeld)
        XCTAssertEqual(edit.saved, saved)
        XCTAssertEqual(edit.napTimesState, .plan)
        // Again, and freeing the named time saves the rest.
        edit.fixNapTime(1, at: tooLong)
        edit.freeNamedNapTime()
        XCTAssertFalse(edit.isHeld)
        XCTAssertEqual(edit.saved.fixedNapTimes?[0], -1)
        XCTAssertEqual(edit.saved.fixedNapTimes?[1], tooLong)
        XCTAssertEqual(edit.napTimesState, .plan)
    }

    /// A wake moved on this screen that leaves the fixed times no answer is
    /// held too, and names a time with no changed one: the day's order.
    func testAWakeThatLeavesNoAnswerIsHeld() throws {
        var edit = edit(naps: 3)
        edit.setNapTime(0)
        let start = try XCTUnwrap(edit.fixedNapTime(0))
        let saved = edit.saved
        edit.set(.wake, to: start - 60)
        XCTAssertTrue(edit.isHeld)
        XCTAssertEqual(edit.saved, saved)
        XCTAssertEqual(edit.napTimesState, .noAnswer(free: 0))
        edit.freeNamedNapTime()
        XCTAssertFalse(edit.isHeld)
        XCTAssertEqual(edit.saved.wakeMinutes, start - 60)
        XCTAssertNil(edit.saved.fixedNapTimes)
    }

    /// Stored times the day no longer answers hold nothing: the screen names
    /// the time to free and freeing it saves.
    func testStoredTimesWithNoAnswerNameATimeAndHoldNothing() {
        var edit = edit(naps: 3, fixed: [425, -1, 740, -1, -1, -1])
        XCTAssertFalse(edit.isHeld)
        XCTAssertEqual(edit.napTimesState, .noAnswer(free: 0))
        XCTAssertEqual(edit.plan, SleepBasePlan.make(row: edit.row, wakeMinutes: 420, bedtimeMinutes: 1215, napCount: 3))
        edit.freeNamedNapTime()
        XCTAssertFalse(edit.isHeld)
        XCTAssertEqual(edit.saved.fixedNapTimes, [-1, -1, 740, -1, -1, -1])
        XCTAssertEqual(edit.napTimesState, .plan)
    }

    /// A count the day cannot hold has no plan to read, whatever is fixed.
    func testACountTheDayCannotHoldReadsNoPlan() {
        let edit = edit(naps: 1, fixed: [600, -1])
        XCTAssertEqual(edit.napTimesState, .noPlan)
        XCTAssertNil(edit.planNapTime(0))
        XCTAssertNil(edit.planNapTime(1))
    }

    // MARK: The fields

    /// A fixed time's field runs between its fixed neighbours, or wake and
    /// bedtime, on the grid; a value off the grid rounds to it.
    func testAFieldRunsBetweenItsFixedNeighbours() throws {
        var edit = edit(naps: 3)
        edit.setNapTime(0)
        edit.setNapTime(3)
        let start = try XCTUnwrap(edit.fixedNapTime(0)), end = try XCTUnwrap(edit.fixedNapTime(3))
        XCTAssertEqual(edit.napTimeRange(1), (start + 5)...(end - 5))
        XCTAssertEqual(edit.napTimeRange(0), 425...(end - 5))
        XCTAssertEqual(edit.napTimeRange(5), (end + 5)...1210)
        edit.fixNapTime(5, at: 1003)
        XCTAssertEqual(edit.fixedNapTime(5), 1005, "on the grid, saved or held")
    }

    /// The UI test's path on the `myScheduleFixed` seed: nap 2's start Set,
    /// then two naps leave no answer, which is held, undone, held again and
    /// saved by freeing the named time.
    func testTheSeedsDayHoldsTwoNapsAndFreeingNapTwosStartSavesThem() {
        var edit = edit(naps: 3, fixed: [570, -1, -1, -1, -1, -1])
        edit.setNapTime(2)
        XCTAssertEqual(edit.saved.fixedNapTimes, [570, -1, 740, -1, -1, -1])
        edit.decreaseNaps()
        XCTAssertEqual(edit.napTimesState, .noAnswer(free: 2))
        XCTAssertTrue(edit.isHeld)
        XCTAssertEqual(edit.saved.napCount, 3)
        edit.increaseNaps()
        XCTAssertFalse(edit.isHeld, "undone")
        edit.decreaseNaps()
        edit.freeNamedNapTime()
        XCTAssertFalse(edit.isHeld)
        XCTAssertEqual(edit.saved.napCount, 2)
        XCTAssertEqual(edit.saved.fixedNapTimes, [570, -1, -1, -1])
    }

    func testVoiceOverHearsTheMissingAnswerAndTheTimeThatComesBack() throws {
        var edit = edit(naps: 3, fixed: [570, -1, -1, -1, -1, -1])
        edit.setNapTime(2)
        let answered = try XCTUnwrap(SleepNapTimesContent(edit))
        edit.decreaseNaps()
        let missing = try XCTUnwrap(SleepNapTimesContent(edit))
        XCTAssertEqual(missing.noFitNews(since: answered),
                       "schedule.mine.no_fit".l + " " + "schedule.fit_not_saved".l)
        XCTAssertNil(missing.noFitNews(since: missing), "said once, when it appears")
        edit.freeNamedNapTime()
        let freed = try XCTUnwrap(SleepNapTimesContent(edit))
        XCTAssertNil(freed.noFitNews(since: missing))
        let moved = try XCTUnwrap(freed.firstMoved(since: missing), "a dash turned into a time")
        XCTAssertEqual(moved.point, 1)
        XCTAssertNotEqual(moved.shown.spoken, "schedule.mine.not_set_a11y".l)
    }

    // MARK: The section

    func testTheSectionReadsThePlanWhileNothingIsFixed() throws {
        let edit = edit(naps: 3)
        let content = try XCTUnwrap(SleepNapTimesContent(edit))
        XCTAssertEqual(content.rows.map(\.identifier),
                       ["schedule.mine.1.start", "schedule.mine.1.end", "schedule.mine.2.start",
                        "schedule.mine.2.end", "schedule.mine.3.start", "schedule.mine.3.end"])
        XCTAssertEqual(content.rows.map(\.value), (0..<6).map { .free(edit.planNapTime($0)) })
        XCTAssertTrue(content.rows.allSatisfy(\.canSet))
        XCTAssertEqual(content.rows[3].label, String(format: "schedule.mine.end_fmt".l, 2))
        let first = try XCTUnwrap(edit.planNapTime(0))
        XCTAssertEqual(content.rows[0].shown, SpokenText("≈ " + SleepPlanText.clock(first),
                                                          spoken: SleepPlanText.clock(first)))
        XCTAssertNil(content.noFit)
        XCTAssertFalse(content.showsClearAll)
        XCTAssertEqual(content.footer, ["schedule.mine.footer".l])
    }

    func testAHeldChangeReadsDashesNamesTheTimeAndSaysItIsNotSaved() throws {
        var edit = edit(naps: 3)
        edit.setNapTime(0)
        let start = try XCTUnwrap(edit.fixedNapTime(0))
        let tooLong = start + edit.row!.longestNap + 30
        edit.fixNapTime(1, at: tooLong)
        let content = try XCTUnwrap(SleepNapTimesContent(edit))
        XCTAssertEqual(content.rows[1].value, .fixed(tooLong, range: edit.napTimeRange(1)))
        XCTAssertEqual(content.rows[2].value, .free(nil))
        XCTAssertFalse(content.rows[2].canSet, "nothing to set while it reads a dash")
        XCTAssertEqual(content.rows[2].shown, SpokenText("—", spoken: "schedule.mine.not_set_a11y".l))
        XCTAssertEqual(content.noFit, .init(point: 0))
        XCTAssertEqual(content.noFit?.button, String(format: "schedule.mine.clear_start_fmt".l, 1))
        XCTAssertTrue(content.showsClearAll)
        XCTAssertEqual(content.footer, ["schedule.mine.footer".l, "schedule.fit_not_saved".l])
    }

    func testStoredTimesWithNoAnswerNameTheTimeWithNoHeldLine() throws {
        let content = try XCTUnwrap(SleepNapTimesContent(edit(naps: 3, fixed: [425, -1, 740, -1, -1, -1])))
        XCTAssertEqual(content.noFit, .init(point: 0))
        XCTAssertEqual(content.footer, ["schedule.mine.footer".l])
    }

    func testACountWithNoPlanSaysSoUnderTheSection() throws {
        let content = try XCTUnwrap(SleepNapTimesContent(edit(naps: 1, fixed: [600, -1])))
        XCTAssertNil(content.noFit)
        XCTAssertEqual(content.footer, ["schedule.mine.footer".l, "schedule.mine.fit_line".l])
    }

    func testNoSectionPastTheTable() {
        let edit = Edit(saved: .init(wakeMinutes: 420, bedtimeMinutes: 1215, napCount: nil, fixedNapTimes: nil),
                        ageMonths: 60)
        XCTAssertNil(edit.row)
        XCTAssertNil(SleepNapTimesContent(edit))
    }

    /// A start fixed 30 minutes later moves its nap's end: that is the first
    /// free value VoiceOver says.
    func testTheFirstMovedValueIsTheOneAfterTheChangedTime() throws {
        var edit = edit(naps: 3)
        edit.setNapTime(0)
        let before = SleepNapTimesContent(edit)
        let start = try XCTUnwrap(edit.fixedNapTime(0))
        edit.fixNapTime(0, at: start + 30)
        let content = try XCTUnwrap(SleepNapTimesContent(edit))
        XCTAssertEqual(content.firstMoved(since: before)?.point, 1)
        XCTAssertNil(content.firstMoved(since: content))
    }
}

#if targetEnvironment(simulator)
/// While a time is fixed the fit is paused: the mode the plan is read in
/// changes, and nothing else does.
@MainActor
final class SleepScheduleFitPauseTests: XCTestCase {

    private var stores: [SeededStore] = []
    private var suiteName = ""
    private var suite: UserDefaults!
    private var settings: SleepPlanDeviceSettings!

    override func setUp() {
        super.setUp()
        forceRhythm(true)
        SleepFitCache.shared.reset()
        SleepWeekCache.shared.reset()
        suiteName = "SleepScheduleFitPauseTests.\(UUID().uuidString)"
        suite = UserDefaults(suiteName: suiteName)
        settings = SleepPlanDeviceSettings(defaults: suite)
        settings.markScheduleCheckDone()
    }

    override func tearDown() {
        suite.removePersistentDomain(forName: suiteName)
        stores.removeAll()
        SleepFitCache.shared.reset()
        super.tearDown()
    }

    private func seeded() throws -> SeededStore {
        let store = try SeededStore(.rhythmDays7, at: "2026-11-30T12:35:00")
        stores.append(store)
        return store
    }

    private func reading(_ store: SeededStore) throws -> HomeSleepModel.Reading {
        let model = HomeSleepModel(settings: settings, context: { store.context }, storePutDown: { _ in },
                                   mode: { .fitted })
        model.refresh(now: store.now)
        return try XCTUnwrap(model.reading)
    }

    /// Fixes the first nap's start 30 minutes after the table's; returns it.
    private func fixFirstStart(_ store: SeededStore) throws -> Int {
        let baby = store.baby
        let month = SleepUsualTable.correctedAgeMonths(birthDate: baby.birthDate,
                                                       gestationalWeeks: baby.gestationalWeeks, now: store.now)
        let row = SleepUsualTable.row(month: month)
        let schedule = baby.sleepSchedule(correctedAgeMonths: month)
        let table = SleepBasePlan.make(row: row, schedule: schedule)
        let start = SleepScheduleSolver.nearestGrid(table.naps[0].start) + 30
        var stored = Array(repeating: -1, count: 2 * table.napCount)
        stored[0] = start
        baby.sleepNapCountManual = table.napCount
        baby.sleepFixedNapTimes = stored
        XCTAssertTrue(baby.sleepSchedule(correctedAgeMonths: month).hasFixedTimes)
        XCTAssertNotNil(SleepBasePlan.solved(row: row, wakeMinutes: schedule.wakeMinutes,
                                             bedtimeMinutes: schedule.bedtimeMinutes,
                                             fixed: baby.sleepSchedule(correctedAgeMonths: month).fixedNapTimes))
        return start
    }

    func testAFixedTimeHidesTheStripAndTheMark() throws {
        let store = try seeded()
        let before = try reading(store)
        XCTAssertNotNil(before.fitStatus, "the seed reads a fit")
        _ = try fixFirstStart(store)
        let after = try reading(store)
        XCTAssertNil(after.fitStatus)
        XCTAssertEqual(after.mode, .table)
        let content = DayPlanContent(after, premium: true)
        XCTAssertNil(content.strip)
        XCTAssertFalse(content.showsMark)
        // Free again: the fit is back as it was.
        store.baby.sleepFixedNapTimes = nil
        XCTAssertEqual(try reading(store).fitStatus, before.fitStatus)
    }

    func testPremiumKeepsTomorrowOnTheSolversPlan() throws {
        let store = try seeded()
        let start = try fixFirstStart(store)
        let reading = try reading(store)
        let tomorrow = try XCTUnwrap(reading.tomorrow)
        XCTAssertEqual(tomorrow.naps.first?.start, start)
        XCTAssertNotNil(DayPlanContent(reading, premium: true).tomorrow)
    }

    func testPremiumSeesNoLockedCardWhileATimeIsFixed() throws {
        let store = try seeded()
        _ = try fixFirstStart(store)
        let reading = try reading(store)
        XCTAssertFalse(DayPlanContent(reading, premium: true).locked)
        XCTAssertTrue(DayPlanContent(reading, premium: false).locked, "a free parent's card is as before")
    }

    func testTheResolversModeIsUntouched() throws {
        let source = SleepPlanModeSource(defaults: suite, releaseOn: { true })
        _ = source.noteEntitlement(true)
        XCTAssertEqual(source.mode, .fitted)
        let store = try seeded()
        _ = try fixFirstStart(store)
        let reading = try XCTUnwrap(SleepPlanReading(in: store.context, settings: settings, mode: source.mode,
                                                     now: store.now))
        XCTAssertEqual(reading.mode, .table)
        XCTAssertNil(reading.fit)
        XCTAssertEqual(source.mode, .fitted)
        XCTAssertEqual(SleepPlanModeSource(defaults: suite, releaseOn: { true }).lastResolved, .fitted)
    }

    // MARK: The seeds

    func testTheFixedSeedPlansItsFixedStart() throws {
        let store = try SeededStore(.myScheduleFixed, at: "2026-11-30T08:00:00")
        stores.append(store)
        let reading = try XCTUnwrap(SleepPlanReading(in: store.context, settings: settings, mode: .fitted,
                                                     now: store.now))
        XCTAssertEqual(reading.schedule.fixedNapTimes, [570, nil, nil, nil, nil, nil])
        XCTAssertEqual(reading.plan.naps.first?.start, 570)
        XCTAssertEqual(reading.mode, .table)
    }

    func testTheNoFitSeedNamesItsFirstTime() throws {
        let store = try SeededStore(.myScheduleNoFit, at: "2026-11-30T08:00:00")
        stores.append(store)
        let edit = SleepScheduleEdit(saved: .init(store.baby), ageMonths: 6)
        XCTAssertEqual(edit.napTimesState, .noAnswer(free: 0))
        XCTAssertFalse(edit.isHeld)
        XCTAssertEqual(edit.plan, SleepBasePlan.make(row: edit.row, wakeMinutes: 420, bedtimeMinutes: 1215,
                                                     napCount: 3))
    }
}
#endif
