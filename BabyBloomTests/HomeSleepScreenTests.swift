import SwiftData
import XCTest
@testable import BabyBloom

/// What Home's sleep card and notice open, and when a notice counts as seen.
@MainActor
final class HomeSleepScreenTests: XCTestCase {

    private var suite: UserDefaults!
    private var suiteName = ""
    private var container: ModelContainer!
    private var savedAfterChange: (@MainActor () -> Void)!

    override func setUp() async throws {
        suiteName = "HomeSleepScreenTests.\(UUID().uuidString)"
        suite = UserDefaults(suiteName: suiteName)
        savedAfterChange = TimerActions.afterChange
        // Never reconcile real activities against the real store from a test.
        TimerActions.afterChange = {}
        container = try ModelContainer(
            for: AppSchema.schema,
            configurations: [ModelConfiguration(schema: AppSchema.schema, isStoredInMemoryOnly: true,
                                                cloudKitDatabase: .none)])
    }

    override func tearDown() async throws {
        TimerActions.afterChange = savedAfterChange
        suite.removePersistentDomain(forName: suiteName)
        container = nil
    }

    private var context: ModelContext { container.mainContext }

    private func home(_ scenario: SeedScenario, at time: String) throws -> (home: HomeSleepModel, now: Date) {
        let now = try XCTUnwrap(AppClock.parse("2026-11-30T\(time):00"))
        scenario.seedDayPlan(into: context, now: now)
        let (context, settings) = (self.context, SleepPlanDeviceSettings(defaults: suite))
        let home = HomeSleepModel(settings: settings, context: { context },
                                  storePutDown: { settings.setPutDown($0) })
        home.refresh(now: now)
        return (home, now)
    }

    // MARK: In view

    func testACardIsSeenWholeOrWhenItFillsHalfTheScreen() {
        XCTAssertTrue(SeenOnScreen.isSeen(height: 200, visible: 200, viewport: 700))
        XCTAssertTrue(SeenOnScreen.isSeen(height: 200, visible: 199.6, viewport: 700), "rounding")
        XCTAssertFalse(SeenOnScreen.isSeen(height: 200, visible: 150, viewport: 700))
        XCTAssertTrue(SeenOnScreen.isSeen(height: 900, visible: 350, viewport: 700))
        XCTAssertFalse(SeenOnScreen.isSeen(height: 900, visible: 340, viewport: 700))
        XCTAssertFalse(SeenOnScreen.isSeen(height: 200, visible: 0, viewport: 700))
        XCTAssertFalse(SeenOnScreen.isSeen(height: 0, visible: 0, viewport: 700), "not laid out yet")
        XCTAssertFalse(SeenOnScreen.isSeen(height: 200, visible: 0, viewport: 0))
    }

    /// The old notice's last report can come after the new one's first.
    func testALateReportLeavesTheNextNoticeAlone() {
        let screen = HomeSleepScreen()
        screen.notice("fit", isInView: true)
        XCTAssertEqual(screen.seenNotice, "fit")
        screen.notice("schedule", isInView: true)
        screen.notice("fit", isInView: false)
        XCTAssertEqual(screen.seenNotice, "schedule")
        screen.notice("schedule", isInView: false)
        XCTAssertNil(screen.seenNotice)
    }

    // MARK: Announcements

    func testOnlyAChangedStateOfTheSameBabyIsAnnounced() throws {
        // The next nap is planned at 12:53; "soon" starts at 12:28.
        let (home, now) = try home(.dayOnPlan, at: "12:20")
        let before = try XCTUnwrap(home.reading?.now.card.state)
        let later = now.addingTimeInterval(30 * 60)
        let title = home.refreshByItself(now: later)
        XCTAssertNotEqual(home.reading?.now.card.state, before)
        XCTAssertEqual(title, home.reading?.card.title)
        XCTAssertNil(home.refreshByItself(now: later), "once")

        let baby = try XCTUnwrap(context.fetch(FetchDescriptor<Baby>()).first)
        baby.id = UUID()
        try context.save()
        XCTAssertNil(home.refreshByItself(now: now), "another baby's state is not a change")
        XCTAssertEqual(home.reading?.now.card.state, before)
    }

    func testTheFirstReadingIsNotAnnounced() throws {
        let (_, now) = try home(.dayOnPlan, at: "12:50")
        let (context, settings) = (self.context, SleepPlanDeviceSettings(defaults: suite))
        let fresh = HomeSleepModel(settings: settings, context: { context },
                                   storePutDown: { settings.setPutDown($0) })
        XCTAssertNil(fresh.refreshByItself(now: now))
        XCTAssertNotNil(fresh.reading)
    }

    // MARK: Change to Night Sleep

    func testAChangeToNightMovesTheFocusToTheTitle() throws {
        let (home, now) = try home(.dayNotStarted, at: "09:00")
        guard case .changeToNight(let id)? = home.reading?.card.action else { return XCTFail("no action") }
        let screen = HomeSleepScreen()
        screen.changeToNight(id, now: now, in: home)
        XCTAssertEqual(screen.focus, .title)
        XCTAssertFalse(screen.isPresenting)
        XCTAssertEqual(TimerActions.sleep(id: id, in: context)?.type, .night)
    }

    /// "Change the Time" opens the refused record, not the last one, and
    /// nothing once it has been deleted.
    func testARefusedChangeOpensThatRecordsTimes() throws {
        let (home, now) = try home(.dayNotStarted, at: "09:00")
        guard case .changeToNight(let id)? = home.reading?.card.action else { return XCTFail("no action") }
        let named = try XCTUnwrap(TimerActions.sleep(id: id, in: context))
        let other = SleepEntry(startTime: named.startTime.addingTimeInterval(3600), type: .nap)
        other.endTime = named.startTime.addingTimeInterval(7200)
        context.insert(other)
        try context.save()

        let screen = HomeSleepScreen()
        screen.changeToNight(id, now: now, in: home)
        XCTAssertTrue(screen.showsProblem)
        XCTAssertTrue(screen.isPresenting)
        XCTAssertNil(screen.focus)

        // What the alert does as it closes.
        screen.showsProblem = false
        XCTAssertNotNil(screen.problem, "the title stays while the alert closes")
        screen.changeTimes(in: context)
        let record = try XCTUnwrap(SleepRecordEdit(named))
        XCTAssertEqual(screen.sheet, .makeNight(record))
        XCTAssertTrue(screen.isPresenting)

        screen.sheet = nil
        context.delete(named)
        try context.save()
        screen.changeTimes(in: context)
        XCTAssertNil(screen.sheet)
    }
}
