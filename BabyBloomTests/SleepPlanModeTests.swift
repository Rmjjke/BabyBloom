import SwiftData
import XCTest
@testable import BabyBloom

final class SleepPlanModeTests: XCTestCase {

    private var suite: UserDefaults!
    private var suiteName = ""

    override func setUp() {
        super.setUp()
        suiteName = "SleepPlanModeTests.\(UUID().uuidString)"
        suite = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        suite.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    private func source(releaseOn: Bool = true) -> SleepPlanModeSource {
        SleepPlanModeSource(defaults: suite, releaseOn: { releaseOn })
    }

    // MARK: The rule

    /// Every row: release × the store's answer × the switch × the last mode.
    func testTheTruthTable() {
        let answers: [Bool?] = [nil, false, true]
        let lasts: [SleepPlanMode?] = [nil, .table, .fitted]
        var rows = 0
        for releaseOn in [false, true] {
            for entitled in answers {
                for fitSwitch in [false, true] {
                    for last in lasts {
                        let expected: SleepPlanMode
                        if !releaseOn || !fitSwitch {
                            expected = .table
                        } else if let entitled {
                            expected = entitled ? .fitted : .table
                        } else {
                            expected = last == .fitted ? .fitted : .table
                        }
                        XCTAssertEqual(
                            SleepPlanMode.resolve(releaseOn: releaseOn, entitled: entitled, fitSwitch: fitSwitch,
                                                  lastResolved: last),
                            expected, "release \(releaseOn), answer \(String(describing: entitled)), "
                                + "switch \(fitSwitch), last \(String(describing: last))")
                        rows += 1
                    }
                }
            }
        }
        XCTAssertEqual(rows, 36)
    }

    // MARK: The source

    func testAFirstLaunchIsTheTables() {
        XCTAssertEqual(source().mode, .table)
        XCTAssertNil(source().lastResolved)
    }

    /// A launch in the background, before the store answers, keeps the mode
    /// the app last resolved; a fresh process stands for that launch.
    func testABackgroundLaunchBeforeTheStoreAnswersKeepsTheLastMode() {
        XCTAssertEqual(source().noteEntitlement(true), .gained)
        XCTAssertEqual(source().mode, .fitted)

        XCTAssertEqual(source().noteEntitlement(false), .lapsed)
        XCTAssertEqual(source().mode, .table)
    }

    func testEveryAnswerIsMirroredAndTheSameAnswerIsNoChange() {
        let source = source()
        XCTAssertNil(source.noteEntitlement(false))
        XCTAssertEqual(suite.string(forKey: SleepPlanModeSource.mirrorKey), "table")
        XCTAssertEqual(source.noteEntitlement(true), .gained)
        XCTAssertNil(source.noteEntitlement(true))
        XCTAssertEqual(suite.string(forKey: SleepPlanModeSource.mirrorKey), "fitted")
    }

    /// A subscription that ended while the app was closed shows at the first
    /// answer of the next launch.
    func testALapseWhileClosedIsReportedAtTheFirstAnswer() {
        source().noteEntitlement(true)
        let next = source()
        XCTAssertEqual(next.mode, .fitted)
        XCTAssertEqual(next.noteEntitlement(false), .lapsed)
        XCTAssertNil(next.noteEntitlement(false))
    }

    /// A lapse is reported once, so its notice is kept for Home past the
    /// process; Premium back before Home showed it takes it back.
    func testALapseKeepsItsNoticeUntilPremiumIsBack() {
        let settings = SleepPlanDeviceSettings(defaults: suite)
        source().noteEntitlement(true)
        XCTAssertFalse(settings.isLapseNoticeDue, "a gain tells nothing")
        XCTAssertEqual(source().noteEntitlement(false), .lapsed)
        XCTAssertTrue(settings.isLapseNoticeDue)
        let next = source()
        XCTAssertNil(next.noteEntitlement(false))
        XCTAssertTrue(settings.isLapseNoticeDue, "the next launch still has it to tell")
        XCTAssertEqual(next.noteEntitlement(true), .gained)
        XCTAssertFalse(settings.isLapseNoticeDue)
    }

    /// The parent's own switch is no lapse; with the release off nothing lapses.
    func testOnlyTheStoreMakesALapse() {
        let settings = SleepPlanDeviceSettings(defaults: suite)
        source().noteEntitlement(true)
        XCTAssertEqual(source().lastResolved, .fitted)
        XCTAssertNil(source(releaseOn: false).noteEntitlement(false))
        XCTAssertFalse(settings.isLapseNoticeDue, "the release off")

        let source = source()
        source.noteEntitlement(true)
        XCTAssertEqual(source.setFitSwitch(false), .switched)
        XCTAssertFalse(settings.isLapseNoticeDue, "the switch")
    }

    func testTheSwitchMovesTheModeOnlyForAnEntitledParent() {
        let source = source()
        source.noteEntitlement(false)
        XCTAssertNil(source.setFitSwitch(false))
        XCTAssertNil(source.setFitSwitch(true))

        source.noteEntitlement(true)
        XCTAssertEqual(source.setFitSwitch(false), .switched)
        XCTAssertEqual(source.mode, .table)
        XCTAssertEqual(suite.string(forKey: SleepPlanModeSource.mirrorKey), "table")
        XCTAssertEqual(source.setFitSwitch(true), .switched)
        XCTAssertEqual(source.mode, .fitted)
        XCTAssertTrue(SleepPlanDeviceSettings(defaults: suite).fitsPlan)
    }

    /// Before the store's first answer the switch writes no mirror: the
    /// mirror stays the mode of the last answer.
    func testTheSwitchBeforeTheFirstAnswerLeavesTheMirror() {
        source().noteEntitlement(true)
        let next = source()
        XCTAssertEqual(next.setFitSwitch(false), .switched)
        XCTAssertEqual(next.mode, .table)
        XCTAssertEqual(suite.string(forKey: SleepPlanModeSource.mirrorKey), "fitted")
        XCTAssertEqual(next.setFitSwitch(true), .switched)
        XCTAssertEqual(next.mode, .fitted)
    }

    func testTheSwitchIsOnByDefault() {
        XCTAssertTrue(SleepPlanDeviceSettings(defaults: suite).fitsPlan)
    }

    func testWithTheReleaseOffEveryAnswerIsTheTables() {
        let source = source(releaseOn: false)
        XCTAssertNil(source.noteEntitlement(true))
        XCTAssertEqual(source.mode, .table)
        XCTAssertEqual(suite.string(forKey: SleepPlanModeSource.mirrorKey), "table")
    }

    /// The widget never asks the store: a source with no answer reads the
    /// mode the app mirrored, and follows the next mirror.
    func testTheWidgetReadsTheMirror() {
        let app = source()
        let widget = source()
        app.noteEntitlement(true)
        XCTAssertEqual(widget.mode, .fitted)
        app.noteEntitlement(false)
        XCTAssertEqual(widget.mode, .table)
    }

    // MARK: The one reading

    /// The reading carries the mode it was read in. The table's mode reads no
    /// fit; the fitted mode reads the seed's four usual days and lays its
    /// plan over the table's, so the two plans differ and the status says so.
    @MainActor
    func testTheReadingCarriesItsModeAndOnlyTheFittedOneReadsTheFit() throws {
        let container = try ModelContainer(
            for: AppSchema.schema,
            configurations: [ModelConfiguration(schema: AppSchema.schema, isStoredInMemoryOnly: true,
                                                cloudKitDatabase: .none)])
        let context = container.mainContext
        let now = try XCTUnwrap(AppClock.parse("2026-11-30T09:00:00"))
        SeedScenario.dayOnPlan.seedDayPlan(into: context, now: now)
        let settings = SleepPlanDeviceSettings(defaults: suite)

        let table = try XCTUnwrap(SleepPlanReading(in: context, settings: settings, mode: .table, now: now))
        let fitted = try XCTUnwrap(SleepPlanReading(in: context, settings: settings, mode: .fitted, now: now))
        XCTAssertEqual(table.mode, .table)
        XCTAssertEqual(fitted.mode, .fitted)
        XCTAssertNil(table.fit)
        XCTAssertNil(table.fitStatus)
        XCTAssertEqual(fitted.fitStatus, SleepFitStatus(fullDays: 4, differsFromTable: true))
        XCTAssertNotEqual(fitted.plan, table.plan)
        // Morning wake and bedtime are the schedule's in both modes.
        XCTAssertEqual(fitted.plan.wakeMinutes, table.plan.wakeMinutes)
        XCTAssertEqual(fitted.plan.bedtimeMinutes, table.plan.bedtimeMinutes)
    }
}
