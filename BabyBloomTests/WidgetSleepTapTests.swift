import SwiftData
import UserNotifications
import XCTest
@testable import BabyBloom

/// The widget's "Fell Asleep" and "Woke Up" as their intents run them: the
/// save, the refusal the widget shows, the questions left for the next
/// opening and the reminders. About six months old, on a 07:00 to 20:15
/// schedule: the naps are planned at 09:00, then 12:22 to 13:55, and about 17:00.
@MainActor
final class WidgetSleepTapTests: XCTestCase {

    private typealias Outcome = WidgetSleepTap.Outcome

    /// Holds requests as the system centre would: an add under a pending id
    /// replaces it.
    private final class FakeCenter: NotificationCenterSeam, @unchecked Sendable {
        private let lock = NSLock()
        private var store: [String: UNNotificationRequest] = [:]

        var ids: Set<String> { lock.withLock { Set(store.keys) } }

        func pending() async -> [UNNotificationRequest] { lock.withLock { Array(store.values) } }

        func add(_ request: UNNotificationRequest, then: (@Sendable () -> Void)?) {
            lock.withLock { store[request.identifier] = request }
            then?()
        }

        func remove(_ identifiers: [String]) {
            lock.withLock { identifiers.forEach { store[$0] = nil } }
        }
    }

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    private static let today = calendar.date(from: DateComponents(year: 2026, month: 6, day: 15))!

    private var suite: UserDefaults!
    private var suiteName = ""
    private var settings: SleepPlanDeviceSettings!
    private var center: FakeCenter!
    private var sync: SleepReminderSync!
    private var afterChangeCalls = 0
    private var savedAfterChange: (@MainActor () -> Void)!
    private var context: ModelContext!

    override func setUp() async throws {
        forceRhythm(true)
        suiteName = "WidgetSleepTapTests.\(UUID().uuidString)"
        suite = UserDefaults(suiteName: suiteName)
        settings = SleepPlanDeviceSettings(defaults: suite)
        afterChangeCalls = 0
        savedAfterChange = TimerActions.afterChange
        // Never reconcile real activities against the real store from a test.
        TimerActions.afterChange = { [unowned self] in self.afterChangeCalls += 1 }
        let container = try ModelContainer(
            for: AppSchema.schema,
            configurations: [ModelConfiguration(schema: AppSchema.schema, isStoredInMemoryOnly: true,
                                                cloudKitDatabase: .none)])
        let context = ModelContext(container)
        self.context = context
        center = FakeCenter()
        // Never the shared sync: it plans from the real store.
        sync = SleepReminderSync(center: center, context: { context }, settings: settings,
                                 medicationDefaults: suite, calendar: { Self.calendar },
                                 permission: { .allowed })
    }

    override func tearDown() async throws {
        TimerActions.afterChange = savedAfterChange
        suite.removePersistentDomain(forName: suiteName)
        context = nil
        sync = nil
    }

    // MARK: Helpers

    /// Today's, from its midnight.
    private func at(_ minutes: Int, seconds: Double = 0) -> Date { moment(0, minutes).addingTimeInterval(seconds) }

    private func moment(_ day: Int, _ minutes: Int) -> Date {
        Self.calendar.date(byAdding: .minute, value: day * 1440 + minutes, to: Self.today)!
    }

    @discardableResult
    private func addBaby() throws -> Baby {
        let baby = Baby(name: "Mia", birthDate: moment(-190, 0), gender: .female, feedingType: .breast)
        baby.sleepWakeMinutes = 420
        baby.sleepBedtimeMinutes = 1215
        context.insert(baby)
        try context.save()
        return baby
    }

    /// Four usual days, last night unless not, and today's first naps.
    private func addDays(naps: Int, lastNight: Bool = true) throws {
        try addBaby()
        let usual = [(570, 645), (780, 870), (1005, 1035)]
        for day in -4 ... -1 {
            try log(.night, from: moment(day - 1, 1215), to: moment(day, 420))
            for (start, end) in usual { try log(.nap, from: moment(day, start), to: moment(day, end)) }
        }
        if lastNight { try log(.night, from: moment(-1, 1215), to: at(420)) }
        for (start, end) in usual.prefix(naps) { try log(.nap, from: at(start), to: at(end)) }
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

    /// The whole tap, the reminder pass awaited, as the intent runs it.
    private func tap(_ action: WidgetSleepTap.Action, at now: Date) async -> Outcome {
        let (outcome, pass) = WidgetSleepTap.perform(action, now: now, settings: settings,
                                                     calendar: Self.calendar, refusals: suite,
                                                     reminders: sync, in: context)
        await pass.value
        return outcome
    }

    private func refusal(at now: Date) -> WidgetRefusal? {
        WidgetRefusal.read(now: now, from: suite)
    }

    private func laterStart(_ now: Date) -> SleepQuestionSession? {
        .afterWidgetStart(settings: settings, now: now, calendar: Self.calendar, in: context)
    }

    private func laterStop(_ now: Date) -> SleepQuestionSession? {
        .afterLiveActivityStop(settings: settings, now: now, calendar: Self.calendar, in: context)
    }

    private func sleepIDs() -> Set<String> { center.ids.filter(SleepReminderPlan.owns) }

    // MARK: Fell Asleep

    func testFellAsleepStartsASleepOfThePlansType() async throws {
        try addDays(naps: 0)
        let outcome = await tap(.fellAsleep, at: at(570))
        let running = try XCTUnwrap(sleeps().last)
        XCTAssertEqual(outcome, .started(running.id))
        XCTAssertTrue(running.isActive)
        XCTAssertEqual(running.startTime, at(570))
        XCTAssertEqual(running.type, .nap, "the first nap's slot")
        XCTAssertNotNil(running.baby)
        XCTAssertNil(refusal(at: at(570)))
    }

    func testFellAsleepBeforeTheMorningEdgeIsTheNight() async throws {
        try addDays(naps: 0, lastNight: false)
        let outcome = await tap(.fellAsleep, at: at(180))
        let running = try XCTUnwrap(sleeps().last)
        XCTAssertEqual(outcome, .started(running.id))
        XCTAssertEqual(running.type, .night)
        XCTAssertNil(settings.startToCheck, "a night raises no question")
    }

    /// "Another nap or the night already?" is one of the start's questions.
    func testAStartInTheAskWindowIsANapKeptForTheNextOpening() async throws {
        try addDays(naps: 3)
        let outcome = await tap(.fellAsleep, at: at(1045))
        let running = try XCTUnwrap(sleeps().last)
        XCTAssertEqual(outcome, .started(running.id))
        XCTAssertEqual(running.type, .nap)
        XCTAssertEqual(settings.startToCheck, SleepStartToCheck(SleepPiece(running)))

        let asked = try XCTUnwrap(laterStart(at(1046)))
        XCTAssertEqual(asked.items.map(\.question), [.napOrNight(napBedtimeMinutes: 1215)])
        XCTAssertTrue(asked.namesRecord)
        XCTAssertFalse(asked.isAboutStop)
    }

    func testAStartWithNoQuestionKeepsNothing() async throws {
        try addDays(naps: 0)
        settings.setStartToCheck(SleepStartToCheck(SleepPiece(start: at(300), end: nil, type: .nap)))
        _ = await tap(.fellAsleep, at: at(560))
        XCTAssertNil(settings.startToCheck)
    }

    func testFellAsleepWhileASleepRunsIsRefused() async throws {
        try addDays(naps: 0)
        let running = try log(.nap, from: at(570), to: nil)
        afterChangeCalls = 0
        let outcome = await tap(.fellAsleep, at: at(600))
        XCTAssertEqual(outcome, .refused(.running))
        XCTAssertEqual(try sleeps().filter { $0.endTime == nil }.map(\.id), [running.id])
        XCTAssertEqual(try sleeps().count, 18)
        XCTAssertEqual(refusal(at: at(600)), WidgetRefusal(reason: .running, at: at(600)))
        XCTAssertEqual(afterChangeCalls, 1, "the activity reconciles on a refusal too")
    }

    func testFellAsleepWithNoBabyWritesNothing() async throws {
        let outcome = await tap(.fellAsleep, at: at(600))
        XCTAssertEqual(outcome, .refusedNoBaby)
        XCTAssertEqual(try sleeps().count, 0)
        XCTAssertNil(suite.data(forKey: WidgetRefusal.key))
    }

    func testWithTheReleaseOffNeitherButtonWritesAnything() async throws {
        forceRhythm(false)
        try addBaby()
        let start = await tap(.fellAsleep, at: at(600))
        XCTAssertEqual(start, .refusedSilently)
        XCTAssertEqual(try sleeps().count, 0)
        let running = try log(.nap, from: at(570), to: nil)
        let stop = await tap(.wokeUp(running.id), at: at(600))
        XCTAssertEqual(stop, .refusedSilently)
        XCTAssertTrue(running.isActive)
        XCTAssertNil(suite.data(forKey: WidgetRefusal.key))
        XCTAssertNil(settings.stopToCheck)
    }

    // MARK: Woke Up

    /// The first nap's plan is 62 minutes: past it, the wake is asked about.
    func testWokeUpStopsTheSleepAndLeavesItsQuestionForTheNextOpening() async throws {
        try addDays(naps: 0)
        let running = try log(.nap, from: at(570), to: nil)
        let outcome = await tap(.wokeUp(running.id), at: at(647))
        XCTAssertEqual(outcome, .stopped)
        XCTAssertEqual(running.endTime, at(647))
        XCTAssertEqual(settings.stopToCheck, SleepStopToCheck(SleepPiece(running)))

        let asked = try XCTUnwrap(laterStop(at(650)))
        XCTAssertEqual(asked.items.map(\.question), [.confirmWake(.overPlan)])
        XCTAssertTrue(asked.namesRecord)
    }

    func testWokeUpSavesALengthTheAppWouldAskAbout() async throws {
        try addBaby()
        let running = try log(.nap, from: moment(-1, 570), to: nil)
        guard case .refused(.length) = TimerActions.stopSleep(id: running.id, at: at(570), now: at(570),
                                                               in: context) else {
            return XCTFail("the app's own stop asks about this length")
        }
        let outcome = await tap(.wokeUp(running.id), at: at(570))
        XCTAssertEqual(outcome, .stopped)
        XCTAssertEqual(running.endTime, at(570))
    }

    func testWokeUpOverAFinishedSleepIsRefusedAndTheSleepRuns() async throws {
        try addDays(naps: 0)
        let running = try log(.nap, from: at(570), to: nil)
        try log(.nap, from: at(600), to: at(620))
        let outcome = await tap(.wokeUp(running.id), at: at(650))
        XCTAssertEqual(outcome, .refused(.overlap))
        XCTAssertTrue(running.isActive)
        XCTAssertEqual(refusal(at: at(650))?.reason, .overlap)
        XCTAssertNil(settings.stopToCheck)
    }

    func testWokeUpForASleepEndedElsewhereIsRefused() async throws {
        try addDays(naps: 0)
        let stopped = try log(.nap, from: at(570), to: at(600))
        let outcome = await tap(.wokeUp(stopped.id), at: at(610))
        XCTAssertEqual(outcome, .refused(.ended))
        XCTAssertEqual(stopped.endTime, at(600))
        XCTAssertEqual(refusal(at: at(610))?.reason, .ended)

        let deleted = try log(.nap, from: at(620), to: nil)
        let id = deleted.id
        TimerActions.delete(sleeps: [deleted], in: context)
        let again = await tap(.wokeUp(id), at: at(630))
        XCTAssertEqual(again, .refused(.ended))
        XCTAssertEqual(try sleeps().count, 18)
    }

    /// An earlier version could leave two timers running: the stop's
    /// exception holds for the widget's stop too.
    func testWokeUpStopsOneOfTwoRunningSleeps() async throws {
        try addDays(naps: 0)
        let older = try log(.nap, from: at(540), to: nil)
        let newer = try log(.nap, from: at(570), to: nil)
        let outcome = await tap(.wokeUp(newer.id), at: at(600))
        XCTAssertEqual(outcome, .stopped)
        XCTAssertEqual(newer.endTime, at(600))
        XCTAssertTrue(older.isActive)
    }

    // MARK: The reminders

    func testAStartCancelsTheChainAndAStopRebuildsIt() async throws {
        try addDays(naps: 0)
        await sync.rebuild(now: at(480)).value
        XCTAssertTrue(sleepIDs().contains { $0.hasPrefix(SleepReminderPlan.planPrefix) })

        guard case .started(let id) = await tap(.fellAsleep, at: at(570)) else {
            return XCTFail("the start")
        }
        XCTAssertEqual(sleepIDs(), [SleepReminderPlan.stillSleepingID],
                       "with the wake switch off, no plan reminder runs a nap")

        let stop = await tap(.wokeUp(id), at: at(640))
        XCTAssertEqual(stop, .stopped)
        XCTAssertTrue(center.ids.contains("bb.sleep.plan.today.bedtime"))
        XCTAssertFalse(center.ids.contains(SleepReminderPlan.stillSleepingID))
    }

    // MARK: The refusal store

    func testARefusalIsShownForTwoMinutesThenDropped() {
        let refused = WidgetRefusal(reason: .overlap, at: at(600))
        WidgetRefusal.store(refused, in: suite)
        XCTAssertEqual(refused.until, at(602))
        XCTAssertEqual(refusal(at: at(601, seconds: 59)), refused)
        XCTAssertNotNil(suite.data(forKey: WidgetRefusal.key))
        XCTAssertNil(refusal(at: at(602)))
        XCTAssertNotNil(suite.data(forKey: WidgetRefusal.key), "the reader never removes")
    }

    /// The provider reads the refusal once per fetch; its entries drop the
    /// line at its own time, one entry placed there.
    func testTheTimelineDropsTheRefusalFromItsTime() {
        let fetch = at(600)
        let refused = WidgetRefusal(reason: .running, at: at(599, seconds: 30))
        let entry = BabyBloomEntry(date: fetch, babyName: "Mia", lastFeedingTime: nil, sleepStartTime: nil,
                                   lastSleepDuration: nil, todayFeedingCount: 0, isAsleep: false,
                                   nextFeedingTime: nil, refusal: refused.reason, refusalUntil: refused.until,
                                   rhythmOn: true)
        let entries = entry.timeline().entries
        XCTAssertEqual(entries.count, 16)
        for minute in entries {
            let shown = minute.date < refused.until
            XCTAssertEqual(minute.refusal, shown ? .running : nil, "\(minute.date)")
            XCTAssertEqual(minute.refusalUntil, shown ? refused.until : nil, "\(minute.date)")
        }
        // 600:00 and 601:00 before 601:30, and an entry at 601:30 without it.
        XCTAssertEqual(entries.filter { $0.refusal != nil }.map(\.date), [at(600), at(601)])
        XCTAssertTrue(entries.contains { $0.date == refused.until && $0.refusal == nil })
    }

    // MARK: A double tap

    /// The second tap of a double tap lands on whichever capsule the reload
    /// left: it writes nothing and shows nothing, whichever button it hits.
    func testATapWithinThreeSecondsOfASavedOneIsTheSameTap() async throws {
        try addDays(naps: 0)
        let started = await tap(.fellAsleep, at: at(600))
        guard case .started(let id) = started else { return XCTFail("\(started)") }
        let again = await tap(.fellAsleep, at: at(600, seconds: 1))
        let stopTooSoon = await tap(.wokeUp(id), at: at(600, seconds: 2.9))
        XCTAssertEqual(again, .refusedSilently)
        XCTAssertEqual(stopTooSoon, .refusedSilently)
        XCTAssertNil(refusal(at: at(600, seconds: 3)), "no line about the widget's own tap")
        XCTAssertEqual(try sleeps().filter { $0.endTime == nil }.map(\.id), [id])

        let stopped = await tap(.wokeUp(id), at: at(600, seconds: 3))
        let startTooSoon = await tap(.fellAsleep, at: at(600, seconds: 4))
        let stopAgain = await tap(.wokeUp(id), at: at(600, seconds: 5))
        XCTAssertEqual(stopped, .stopped)
        XCTAssertEqual(startTooSoon, .refusedSilently)
        XCTAssertEqual(stopAgain, .refusedSilently)
        XCTAssertTrue(try sleeps().allSatisfy { $0.endTime != nil }, "no sleep started again")
        XCTAssertNil(refusal(at: at(600, seconds: 5)))
    }

    func testASavedTapClearsTheRefusal() async throws {
        try addDays(naps: 0)
        let running = try log(.nap, from: at(570), to: nil)
        let refused = await tap(.fellAsleep, at: at(600))
        XCTAssertEqual(refused, .refused(.running))
        XCTAssertNotNil(refusal(at: at(600)))
        let stopped = await tap(.wokeUp(running.id), at: at(601))
        XCTAssertEqual(stopped, .stopped)
        XCTAssertNil(refusal(at: at(601)))
    }

    // MARK: The start's question at the next opening

    func testAWidgetStartIsAskedAboutOnce() async throws {
        try addDays(naps: 3)
        _ = await tap(.fellAsleep, at: at(1045))
        XCTAssertNotNil(laterStart(at(1046)))
        XCTAssertNil(settings.startToCheck)
        XCTAssertNil(laterStart(at(1046)))
    }

    func testAWidgetStartTooOldOrAheadOfTheClockIsDropped() async throws {
        try addDays(naps: 3)
        _ = await tap(.fellAsleep, at: at(1045))
        let kept = settings.startToCheck
        XCTAssertNotNil(laterStart(at(1165)), "two hours")
        for now in [at(1166), at(1044)] {
            settings.setStartToCheck(kept)
            XCTAssertNil(laterStart(now))
            XCTAssertNil(settings.startToCheck)
        }
    }

    func testAWidgetStartWhoseSleepChangedIsDropped() async throws {
        try addDays(naps: 3)
        guard case .started(let id) = await tap(.fellAsleep, at: at(1045)) else { return XCTFail("the start") }
        let kept = settings.startToCheck
        let running = try XCTUnwrap(TimerActions.sleep(id: id, in: context))

        TimerActions.setType(.night, ofRunning: id, in: context)
        XCTAssertNil(laterStart(at(1050)), "another type")
        TimerActions.setType(.nap, ofRunning: id, in: context)
        settings.setStartToCheck(kept)
        XCTAssertNotNil(laterStart(at(1050)), "the type it began with")

        running.startTime = at(1040)
        try context.save()
        settings.setStartToCheck(kept)
        XCTAssertNil(laterStart(at(1050)), "another start")
        running.startTime = at(1045)
        try context.save()

        let stop = await tap(.wokeUp(id), at: at(1100))
        XCTAssertEqual(stop, .stopped)
        settings.setStartToCheck(kept)
        XCTAssertNil(laterStart(at(1101)), "stopped")
        XCTAssertNil(settings.startToCheck)
    }
}
