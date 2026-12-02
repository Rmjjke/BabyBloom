import SwiftData
import XCTest
@testable import BabyBloom

/// Starting, stopping and correcting the sleep timer from the logging block
/// and its sheets.
@MainActor
final class SleepLogTests: XCTestCase {

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    private static let today = calendar.date(from: DateComponents(year: 2026, month: 6, day: 15))!

    private var afterChangeCalls = 0
    private var savedAfterChange: (@MainActor () -> Void)!
    private var context: ModelContext!
    /// 14:00 and 40 seconds: the timer keeps seconds no screen shows.
    private let now = SleepLogTests.today.addingTimeInterval(14 * 3600 + 40)

    override func setUp() async throws {
        afterChangeCalls = 0
        savedAfterChange = TimerActions.afterChange
        // Never reconcile real activities against the real store from a test.
        TimerActions.afterChange = { [unowned self] in self.afterChangeCalls += 1 }
        let container = try ModelContainer(
            for: AppSchema.schema,
            configurations: [ModelConfiguration(schema: AppSchema.schema, isStoredInMemoryOnly: true,
                                                cloudKitDatabase: .none)])
        context = ModelContext(container)
    }

    override func tearDown() async throws {
        TimerActions.afterChange = savedAfterChange
        context = nil
    }

    // MARK: Helpers

    private func ago(_ minutes: Double) -> Date { now.addingTimeInterval(-minutes * 60) }

    private func moment(_ day: Int, _ minutes: Int) -> Date {
        Self.calendar.date(byAdding: .minute, value: day * 1440 + minutes, to: Self.today)!
    }

    /// About six months old, on a 07:00 to 20:15 schedule.
    private func addBaby() throws {
        let baby = Baby(name: "Mia", birthDate: moment(-190, 0), gender: .female, feedingType: .breast)
        baby.sleepWakeMinutes = 420
        baby.sleepBedtimeMinutes = 1215
        context.insert(baby)
        try context.save()
    }

    @discardableResult
    private func log(_ type: SleepEntry.SleepType, from start: Date, to end: Date?) throws -> SleepEntry {
        let entry = SleepEntry(startTime: start, type: type)
        entry.endTime = end
        context.insert(entry)
        try context.save()
        return entry
    }

    private func sleeps() throws -> [SleepEntry] {
        try context.fetch(FetchDescriptor<SleepEntry>(sortBy: [SortDescriptor(\.startTime)]))
    }

    private func start(at time: Date?, confirmed: Bool = false) -> TimerActions.SleepLogResult {
        TimerActions.startSleep(at: time, lengthConfirmed: confirmed, now: now, calendar: Self.calendar, in: context)
    }

    private func stop(_ entry: SleepEntry, at time: Date?, confirmed: Bool = false) -> TimerActions.SleepLogResult {
        TimerActions.stopSleep(id: entry.id, at: time, lengthConfirmed: confirmed, now: now, in: context)
    }

    private func move(_ entry: SleepEntry, to time: Date?, confirmed: Bool = false) -> TimerActions.SleepLogResult {
        TimerActions.setStart(time, ofRunning: entry.id, lengthConfirmed: confirmed, now: now, in: context)
    }

    // MARK: Start and stop

    func testAStartIsNowOrTheChosenPastTime() throws {
        try addBaby()
        XCTAssertEqual(start(at: now), .saved)
        let first = try XCTUnwrap(sleeps().first)
        XCTAssertTrue(first.isActive)
        XCTAssertEqual(first.startTime, now)
        XCTAssertNotNil(first.baby)
        XCTAssertNil(first.location)
        XCTAssertEqual(afterChangeCalls, 1)

        TimerActions.delete(sleeps: [first], in: context)
        XCTAssertEqual(start(at: SleepEarlier.time(10, before: now)), .saved)
        XCTAssertEqual(try sleeps().map(\.startTime), [now.addingTimeInterval(-600)])
    }

    func testAStopIsNowOrTheChosenPastTime() throws {
        let first = try log(.nap, from: ago(200), to: nil)
        XCTAssertEqual(stop(first, at: SleepEarlier.time(10, before: now)), .saved)
        XCTAssertEqual(first.endTime, now.addingTimeInterval(-600))
        XCTAssertEqual(first.startTime, ago(200))
        let second = try log(.night, from: ago(5), to: nil)
        afterChangeCalls = 0
        XCTAssertEqual(stop(second, at: now), .saved)
        XCTAssertEqual(second.endTime, now)
        XCTAssertEqual(second.type, .night)
        XCTAssertEqual(afterChangeCalls, 1)
    }

    /// The other record is named and nothing is written, with the length
    /// confirmed too: an overlap has no "save anyway".
    func testAStartOrAChangedStartInsideAnotherSleepIsRefused() throws {
        try addBaby()
        let other = try log(.nap, from: ago(90), to: ago(30))
        let refused = TimerActions.SleepLogResult.refused(.overlap(SleepPiece(other), .start))
        for confirmed in [false, true] {
            XCTAssertEqual(start(at: ago(60), confirmed: confirmed), refused)
            XCTAssertEqual(start(at: ago(120), confirmed: confirmed), refused, "a timer begun before it runs over it")
        }
        XCTAssertEqual(try sleeps().count, 1)

        let running = try log(.nap, from: ago(20), to: nil)
        afterChangeCalls = 0
        for confirmed in [false, true] {
            XCTAssertEqual(move(running, to: ago(60), confirmed: confirmed), refused)
        }
        XCTAssertEqual(running.startTime, ago(20))
        XCTAssertEqual(start(at: ago(5)), .refused(.overlap(SleepPiece(running), .start)), "one timer at a time")
        XCTAssertEqual(try sleeps().count, 2)
        XCTAssertEqual(afterChangeCalls, 0)
    }

    func testAStopOverAFinishedRecordIsRefused() throws {
        let running = try log(.nap, from: ago(90), to: nil)
        let inside = try log(.nap, from: ago(60), to: ago(30))
        for confirmed in [false, true] {
            XCTAssertEqual(stop(running, at: now, confirmed: confirmed), .refused(.overlap(SleepPiece(inside), .end)))
        }
        XCTAssertTrue(running.isActive)
        XCTAssertEqual(afterChangeCalls, 0)
        XCTAssertEqual(stop(running, at: ago(70)), .saved, "a wake before that record")

        // Begun inside a record, no wake time can help it.
        let second = try log(.nap, from: ago(40), to: nil)
        XCTAssertEqual(stop(second, at: now), .refused(.overlap(SleepPiece(inside), .start)))
        XCTAssertTrue(second.isActive)
    }

    // MARK: Two timers an earlier version left running

    func testOneOfTwoRunningSleepsStopsAndTheOtherNotOverIt() throws {
        let older = try log(.nap, from: ago(120), to: nil)
        let newer = try log(.nap, from: ago(60), to: nil)
        XCTAssertEqual(stop(newer, at: now), .saved)
        XCTAssertEqual(newer.endTime, now)
        XCTAssertTrue(older.isActive)

        for confirmed in [false, true] {
            XCTAssertEqual(stop(older, at: now, confirmed: confirmed),
                           .refused(.overlap(SleepPiece(newer), .end)))
        }
        XCTAssertTrue(older.isActive)
        XCTAssertEqual(stop(older, at: ago(70)), .saved, "a wake before the saved sleep")
    }

    func testAFinishedRecordStillRefusesAStopOfEither() throws {
        let older = try log(.nap, from: ago(120), to: nil)
        let newer = try log(.nap, from: ago(60), to: nil)
        let finished = try log(.nap, from: ago(40), to: ago(30))
        for running in [older, newer] {
            XCTAssertEqual(stop(running, at: now), .refused(.overlap(SleepPiece(finished), .end)))
            XCTAssertTrue(running.isActive)
        }
        XCTAssertEqual(stop(older, at: ago(50)), .saved, "the older first, over the newer's start")
    }

    /// Only the stop leaves the other timer out.
    func testStartsFormsAndChangedStartsStillSeeTheOtherTimer() throws {
        let finished = try log(.nap, from: ago(200), to: ago(150))
        let older = try log(.nap, from: ago(120), to: nil)
        let newer = try log(.nap, from: ago(60), to: nil)
        afterChangeCalls = 0
        let refused = TimerActions.SleepLogResult.refused(.overlap(SleepPiece(older), .start))
        XCTAssertEqual(move(newer, to: ago(50), confirmed: true), refused)
        guard case .refused(.overlap(let named, .start)) = start(at: ago(5), confirmed: true) else {
            return XCTFail("a start over a running sleep")
        }
        XCTAssertTrue(named.isRunning)
        let record = SleepRecordDraft(id: nil, start: ago(100), end: .at(ago(90)), type: .nap)
        XCTAssertEqual(TimerActions.save(record, location: nil, lengthConfirmed: true, now: now, in: context),
                       .overlap(SleepPiece(older), .start))
        let edited = SleepRecordDraft(id: finished.id, start: ago(200), end: .at(ago(90)), type: .nap)
        XCTAssertEqual(TimerActions.save(edited, location: nil, lengthConfirmed: true, now: now, in: context),
                       .overlap(SleepPiece(older), .end))
        XCTAssertEqual(finished.endTime, ago(150))
        XCTAssertEqual(newer.startTime, ago(60))
        XCTAssertEqual(try sleeps().count, 3)
        XCTAssertEqual(afterChangeCalls, 0)
    }

    // MARK: What is stored

    func testAStartInTheMinuteAnotherSleepEndedJoinsItsSeconds() throws {
        try addBaby()
        try log(.nap, from: ago(90), to: ago(30).addingTimeInterval(15))
        XCTAssertEqual(start(at: ago(30)), .saved)
        XCTAssertEqual(try sleeps().last?.startTime, ago(30).addingTimeInterval(15))
    }

    func testAStopStoresTheJoinedStartToo() throws {
        try log(.nap, from: ago(90), to: ago(30).addingTimeInterval(15))
        let running = try log(.nap, from: ago(30), to: nil)
        XCTAssertEqual(stop(running, at: now), .saved)
        XCTAssertEqual(running.startTime, ago(30).addingTimeInterval(15))
        XCTAssertEqual(running.endTime, now)
        XCTAssertFalse(context.hasChanges)
    }

    /// A past start and a changed one ask about the length over their start.
    func testALongRunningSleepIsSavedOnceItsLengthIsConfirmed() throws {
        try addBaby()
        let refused = TimerActions.SleepLogResult.refused(.length(minutes: 23 * 60, .start))
        XCTAssertEqual(start(at: ago(23 * 60)), refused)
        XCTAssertEqual(try sleeps().count, 0)
        XCTAssertEqual(start(at: ago(23 * 60), confirmed: true), .saved)
        let running = try XCTUnwrap(sleeps().first)
        XCTAssertEqual(running.startTime, ago(23 * 60))

        XCTAssertEqual(move(running, to: ago(20)), .saved)
        XCTAssertEqual(move(running, to: ago(23 * 60)), refused)
        XCTAssertEqual(running.startTime, ago(20))
        XCTAssertEqual(move(running, to: ago(23 * 60), confirmed: true), .saved)
        XCTAssertEqual(running.startTime, ago(23 * 60))
    }

    func testFutureAndSkippedTimesAreRefused() throws {
        XCTAssertEqual(start(at: now.addingTimeInterval(60)), .refused(.futureTime(.start)))
        XCTAssertEqual(start(at: nil), .refused(.skippedTime(.start)))
        let running = try log(.nap, from: ago(20), to: nil)
        XCTAssertEqual(stop(running, at: now.addingTimeInterval(60)), .refused(.futureTime(.end)))
        XCTAssertEqual(stop(running, at: nil), .refused(.skippedTime(.end)))
        XCTAssertEqual(move(running, to: now.addingTimeInterval(60)), .refused(.futureTime(.start)))
        XCTAssertEqual(move(running, to: nil), .refused(.skippedTime(.start)))
        XCTAssertNil(running.endTime)
        XCTAssertEqual(running.startTime, ago(20))
        XCTAssertEqual(afterChangeCalls, 0)
    }

    // MARK: A running sleep

    func testAChangedStartKeepsTheTypeAndThePlace() throws {
        try addBaby()
        let running = try log(.night, from: ago(20), to: nil)
        running.location = .stroller
        for minutes in [45.0, 10] {
            afterChangeCalls = 0
            XCTAssertEqual(move(running, to: ago(minutes)), .saved, "it never overlaps itself")
            XCTAssertEqual(running.startTime, ago(minutes))
            XCTAssertEqual(afterChangeCalls, 1, "the Live Activity is read again")
        }
        XCTAssertEqual(running.type, .night)
        XCTAssertEqual(running.location, .stroller)
        XCTAssertTrue(running.isActive)
        XCTAssertFalse(context.hasChanges)
    }

    func testTheTypeChangesOnlyWhileTheSleepRuns() throws {
        let entry = try log(.nap, from: ago(20), to: nil)
        TimerActions.setType(.nap, ofRunning: entry.id, in: context)
        XCTAssertEqual(afterChangeCalls, 0, "already this type")
        TimerActions.setType(.night, ofRunning: entry.id, in: context)
        XCTAssertEqual(entry.type, .night)
        XCTAssertEqual(afterChangeCalls, 1)
        XCTAssertFalse(context.hasChanges)
        entry.endTime = now
        TimerActions.setType(.nap, ofRunning: entry.id, in: context)
        XCTAssertEqual(entry.type, .night)
        XCTAssertEqual(afterChangeCalls, 1)
    }

    /// Stopped from the Lock Screen, or deleted, while a sheet was open.
    func testASleepNoLongerRunningIsLeftAsItIs() throws {
        let stopped = try log(.nap, from: ago(60), to: ago(30))
        XCTAssertEqual(stop(stopped, at: now), .gone)
        XCTAssertEqual(move(stopped, to: ago(50)), .gone)
        XCTAssertEqual(stopped.startTime, ago(60))
        XCTAssertEqual(stopped.endTime, ago(30))
        TimerActions.delete(sleeps: [stopped], in: context)
        afterChangeCalls = 0
        let gone = SleepPiece(start: ago(60), end: nil, type: .nap)
        for action in [SleepLogAction.wokeUp(gone), .changeStart(gone)] {
            let attempt = SleepLogAttempt(action: action, time: ago(40))
            XCTAssertEqual(attempt.run(lengthConfirmed: false, now: now, in: context), .gone)
            XCTAssertNil(attempt.sheetToFix(.start, in: context))
        }
        XCTAssertEqual(try sleeps().count, 0)
        XCTAssertEqual(afterChangeCalls, 0)
    }

    // MARK: The type of a start

    private func addUsualDays() throws {
        try addBaby()
        for day in -4 ... -1 {
            try log(.night, from: moment(day - 1, 1215), to: moment(day, 420))
            try log(.nap, from: moment(day, 570), to: moment(day, 645))
            try log(.nap, from: moment(day, 780), to: moment(day, 870))
            try log(.nap, from: moment(day, 1005), to: moment(day, 1035))
        }
    }

    private func type(at time: Date) -> SleepEntry.SleepType {
        SleepPlanReading.startType(at: time, in: context, calendar: Self.calendar)
    }

    func testAStartGetsTheTypeThePlanHadForItsTime() throws {
        XCTAssertEqual(type(at: moment(0, 180)), .nap, "no baby yet, so no plan")
        try addUsualDays()
        // This morning is not logged yet, so last evening is open as well.
        XCTAssertEqual(type(at: moment(-1, 1215)), .night)
        XCTAssertEqual(type(at: moment(0, 180)), .night, "before the morning edge")
        try log(.night, from: moment(-1, 1215), to: moment(0, 420))
        XCTAssertEqual(type(at: moment(0, 570)), .nap)
        XCTAssertEqual(type(at: moment(0, 1200)), .night)
    }

    /// Confirmed: it began long enough ago to be asked about.
    func testTheTypeIsStoredWithTheStart() throws {
        try addUsualDays()
        XCTAssertEqual(start(at: moment(0, 180), confirmed: true), .saved)
        XCTAssertEqual(try sleeps().last?.startTime, moment(0, 180))
        XCTAssertEqual(try sleeps().last?.type, .night)
        TimerActions.delete(sleeps: [try XCTUnwrap(sleeps().last)], in: context)
        try log(.night, from: moment(-1, 1215), to: moment(0, 420))
        XCTAssertEqual(start(at: moment(0, 570), confirmed: true), .saved)
        XCTAssertEqual(try sleeps().last?.type, .nap)
    }

    /// By today's plan any time before this morning's edge is the night.
    func testAStartYesterdayIsReadByYesterdaysPlan() throws {
        try addBaby()
        try log(.night, from: moment(-2, 1215), to: moment(-1, 420))
        let yesterday = moment(-1, 780)
        let reading = try XCTUnwrap(SleepPlanReading(in: context, now: moment(0, 60), calendar: Self.calendar))
        XCTAssertEqual(SleepQuestions.kind(startMinutes: 780 - 1440, today: reading.today, plan: reading.plan), .night)
        XCTAssertEqual(type(at: yesterday), .nap)
    }

    /// After the last nap and before the hour before bedtime the plan cannot
    /// tell the two apart.
    func testAStartInTheEveningGapIsANap() throws {
        try addUsualDays()
        try log(.night, from: moment(-1, 1215), to: moment(0, 420))
        try log(.nap, from: moment(0, 570), to: moment(0, 645))
        try log(.nap, from: moment(0, 780), to: moment(0, 870))
        try log(.nap, from: moment(0, 1005), to: moment(0, 1035))
        let reading = try XCTUnwrap(SleepPlanReading(in: context, now: moment(0, 1110), calendar: Self.calendar))
        guard case .ask = SleepQuestions.kind(startMinutes: 1110, today: reading.today, plan: reading.plan) else {
            return XCTFail("18:30 is in the evening gap")
        }
        XCTAssertEqual(type(at: moment(0, 1110)), .nap)
    }

    func testOnlyAPieceJoinedAfterTheMorningEdgeContinuesTheNight() throws {
        try addBaby()
        func isContinuing(at minutes: Int) throws -> Bool {
            try XCTUnwrap(SleepPlanReading(in: context, now: moment(0, minutes), calendar: Self.calendar))
                .isNightContinuing
        }
        let night = try log(.night, from: moment(-1, 1215), to: nil)
        XCTAssertFalse(try isContinuing(at: 180), "the night itself")
        night.endTime = moment(0, 390)
        XCTAssertFalse(try isContinuing(at: 400), "awake")
        try log(.night, from: moment(0, 405), to: nil)
        XCTAssertTrue(try isContinuing(at: 420))
    }

    // MARK: "Earlier…"

    func testAWakeOffersOnlyTimesAfterTheSleepsStart() {
        XCTAssertEqual(SleepEarlier.rows([30, 5, 10], after: nil, now: now), [5, 10, 30])
        XCTAssertEqual(SleepEarlier.rows([5, 10, 30], after: ago(12), now: now), [5, 10])
        // Begun at 13:50:00, ten minutes and forty seconds ago: the row would
        // read 13:50, the minute the sleep began.
        XCTAssertEqual(SleepEarlier.rows([5, 10], after: ago(10).addingTimeInterval(-40), now: now), [5])
        XCTAssertEqual(SleepEarlier.rows([5, 10], after: ago(3), now: now), [])
        XCTAssertEqual(SleepEarlier.rows([], after: nil, now: now), [])
    }

    func testTheEarlierTimesAreThisPhonesSetting() throws {
        let name = "SleepLogTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = SleepPlanDeviceSettings(defaults: defaults)
        XCTAssertEqual(settings.earlierMinutes, [5, 10])
        settings.setEarlierMinutes([45, 7, 15])
        XCTAssertEqual(SleepPlanDeviceSettings(defaults: defaults).earlierMinutes, [15, 45], "a known time, shortest first")
        settings.setEarlierMinutes([])
        XCTAssertEqual(settings.earlierMinutes, [], "none is a choice, not the default")
        let keys = try XCTUnwrap(defaults.persistentDomain(forName: name)).keys
        XCTAssertTrue(keys.allSatisfy { $0.hasPrefix(SleepPlanDeviceSettings.keyPrefix) }, "\(keys)")
    }

    // MARK: The saver

    func testASecondTapAfterASaveDoesNothing() throws {
        let saver = SleepLogSaver()
        XCTAssertEqual(saver.save(SleepLogAttempt(action: .fellAsleep, time: ago(1)), now: now, in: context), .saved)
        let running = try XCTUnwrap(sleeps().first)
        let wake = SleepLogAttempt(action: .wokeUp(SleepPiece(running)), time: now)
        XCTAssertTrue(saver.isHeld)
        XCTAssertNil(saver.save(wake, now: now, in: context))
        XCTAssertTrue(running.isActive)

        saver.release()
        XCTAssertEqual(saver.save(wake, now: now, in: context), .saved)
        XCTAssertEqual(running.endTime, now)
        saver.release()
        XCTAssertEqual(saver.save(wake, now: now, in: context), .gone)
        XCTAssertTrue(saver.isHeld)
        XCTAssertFalse(saver.showsProblem)
    }

    /// Answered a minute later, "Save" on the length alert still saves the
    /// time of the tap.
    func testAConfirmedLengthSavesTheRefusedTime() throws {
        try addBaby()
        let running = try log(.nap, from: ago(23 * 60), to: nil)
        let saver = SleepLogSaver()
        let attempt = SleepLogAttempt(action: .wokeUp(SleepPiece(running)), time: now)
        let problem = SleepRecordProblem.length(minutes: 23 * 60, .end)
        XCTAssertEqual(saver.save(attempt, now: now, in: context), .refused(problem))
        XCTAssertEqual(saver.problem, problem)
        XCTAssertTrue(saver.showsProblem)
        XCTAssertFalse(saver.isHeld)
        XCTAssertTrue(running.isActive)

        let refused = try XCTUnwrap(saver.refused)
        XCTAssertEqual(saver.save(refused, lengthConfirmed: true, now: now.addingTimeInterval(60), in: context), .saved)
        XCTAssertEqual(running.endTime, now)
    }

    func testChangeTheTimeGoesToTheTimeThatIsWrong() throws {
        XCTAssertEqual(SleepLogAttempt(action: .fellAsleep, time: ago(5)).sheetToFix(.start, in: context),
                       SleepLogSheet(action: .fellAsleep, fixing: ago(5)))
        let running = try log(.nap, from: ago(20), to: nil)
        let piece = SleepPiece(running)
        let wake = SleepLogAttempt(action: .wokeUp(piece), time: ago(5))
        XCTAssertEqual(wake.sheetToFix(.end, in: context), SleepLogSheet(action: .wokeUp(piece), fixing: ago(5)))
        XCTAssertEqual(wake.sheetToFix(.start, in: context), SleepLogSheet(action: .changeStart(piece), fixing: ago(20)))
        XCTAssertEqual(SleepLogAttempt(action: .wokeUp(piece), time: ago(30)).sheetToFix(.end, in: context)?.fixing,
                       ago(20), "the nearest time the picker allows")
        XCTAssertEqual(SleepLogAttempt(action: .changeStart(piece), time: nil).sheetToFix(.start, in: context),
                       SleepLogSheet(action: .changeStart(piece), fixing: nil), "a skipped time has no date")
    }

    private func logged(_ model: SleepLogModel, _ attempt: SleepLogAttempt,
                        _ result: TimerActions.SleepLogResult?, inSheet: Bool,
                        review: ReviewPromptTrigger = .inert) throws {
        let name = "SleepLogTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        model.logged(attempt, result, inSheet: inSheet, review: review,
                     settings: SleepPlanDeviceSettings(defaults: defaults), now: now,
                     calendar: Self.calendar, in: context)
    }

    /// Once for each start, and later from a sheet, which has to close.
    func testOnlyASavedStartMovesTheFocusToTheTitle() throws {
        let model = SleepLogModel()
        let piece = SleepPiece(start: ago(20), end: nil, type: .nap)
        let start = SleepLogAttempt(action: .fellAsleep, time: now)
        for action in [SleepLogAction.wokeUp(piece), .changeStart(piece)] {
            try logged(model, SleepLogAttempt(action: action, time: now), .saved, inSheet: false)
        }
        for result in [TimerActions.SleepLogResult.gone, .refused(.futureTime(.start)), nil] {
            try logged(model, start, result, inSheet: true)
        }
        XCTAssertNil(model.titleFocusDelay)

        try logged(model, start, .saved, inSheet: false)
        let afterTap = try XCTUnwrap(model.titleFocusDelay)
        model.forgetTitleFocus()
        XCTAssertNil(model.titleFocusDelay)
        try logged(model, start, .saved, inSheet: true)
        XCTAssertGreaterThan(try XCTUnwrap(model.titleFocusDelay), afterTap)
    }

    /// Home's card has a title while the baby is awake; the Sleep screen's
    /// has none.
    func testWithATitleForTheBabyAwakeAStopMovesTheFocusToo() throws {
        let piece = SleepPiece(start: ago(20), end: nil, type: .nap)
        let stop = SleepLogAttempt(action: .wokeUp(piece), time: now)
        let model = SleepLogModel(hasAwakeTitle: true)
        try logged(model, SleepLogAttempt(action: .changeStart(piece), time: now), .saved, inSheet: false)
        try logged(model, stop, .refused(.futureTime(.end)), inSheet: false)
        XCTAssertNil(model.titleFocusDelay)
        try logged(model, stop, .saved, inSheet: false)
        XCTAssertNotNil(model.titleFocusDelay)
    }

    /// Home's block keeps a saved start or stop for the day's report; the
    /// Sleep screen's, a changed start and a save that did not happen keep
    /// nothing.
    func testOnlyHomesSavedStartsAndStopsAreKept() throws {
        let savedRecord = DayPlanUsage.record
        defer { DayPlanUsage.record = savedRecord }
        var uses: [AnalyticsEvent.DayPlanUse] = []
        DayPlanUsage.record = { uses.append($0) }
        let piece = SleepPiece(start: ago(20), end: nil, type: .nap)
        let start = SleepLogAttempt(action: .fellAsleep, time: now)
        let stop = SleepLogAttempt(action: .wokeUp(piece), time: now)

        try logged(SleepLogModel(), start, .saved, inSheet: false)
        try logged(SleepLogModel(), stop, .saved, inSheet: false)
        XCTAssertEqual(uses, [], "the Sleep screen")

        let home = SleepLogModel(hasAwakeTitle: true, isOnHome: true)
        try logged(home, SleepLogAttempt(action: .changeStart(piece), time: now), .saved, inSheet: false)
        try logged(home, stop, .refused(.futureTime(.end)), inSheet: false)
        try logged(home, start, .gone, inSheet: true)
        XCTAssertEqual(uses, [])
        try logged(home, start, .saved, inSheet: true)
        try logged(home, stop, .saved, inSheet: false)
        XCTAssertEqual(uses, [.homeSleepLogged(.fellAsleep), .homeSleepLogged(.wokeUp)])
    }

    func testOnlyAFinishedSleepCountsForTheReviewPrompt() throws {
        let model = SleepLogModel()
        var notes = 0
        let trigger = ReviewPromptTrigger(note: { notes += 1 }, flush: {}, isDeferred: true)
        let piece = SleepPiece(start: ago(20), end: nil, type: .nap)
        let problem = SleepRecordProblem.futureTime(.end)
        for action in [SleepLogAction.fellAsleep, .changeStart(piece)] {
            try logged(model, SleepLogAttempt(action: action, time: now), .saved, inSheet: false, review: trigger)
        }
        for result in [TimerActions.SleepLogResult.gone, .refused(problem), nil] {
            try logged(model, SleepLogAttempt(action: .wokeUp(piece), time: now), result, inSheet: false,
                       review: trigger)
        }
        XCTAssertEqual(notes, 0)
        try logged(model, SleepLogAttempt(action: .wokeUp(piece), time: now), .saved, inSheet: false,
                   review: trigger)
        XCTAssertEqual(notes, 1)
    }
}
