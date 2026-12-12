import XCTest
import SwiftData
import SwiftUI
@testable import BabyBloom

#if targetEnvironment(simulator)
/// The plan screen's parts of the fit: the strip, the mark and Tomorrow come
/// from the one reading the screen draws, so they agree with what the fit
/// says at each step and with each other.
@MainActor
final class DayPlanFitTests: XCTestCase {

    private let calendar = Calendar.current
    private var stores: [SeededStore] = []
    private var suiteName = ""
    private var suite: UserDefaults!
    private var settings: SleepPlanDeviceSettings!
    private let accessibility = HostedAccessibility()

    override func setUp() {
        super.setUp()
        SleepFitCache.shared.reset()
        SleepWeekCache.shared.reset()
        suiteName = "DayPlanFitTests.\(UUID().uuidString)"
        suite = UserDefaults(suiteName: suiteName)
        settings = SleepPlanDeviceSettings(defaults: suite)
        settings.markScheduleCheckDone()
    }

    override func tearDown() {
        accessibility.close()
        suite.removePersistentDomain(forName: suiteName)
        stores.removeAll()
        super.tearDown()
    }

    private func reading(_ scenario: SeedScenario, at time: String = "2026-11-30T12:35:00",
                         mode: SleepPlanMode = .fitted) throws -> HomeSleepModel.Reading {
        let store = try SeededStore(scenario, at: time)
        stores.append(store)
        let model = HomeSleepModel(settings: settings, context: { store.context }, storePutDown: { _ in },
                                   mode: { mode })
        model.refresh(now: store.now)
        return try XCTUnwrap(model.reading, "\(scenario)")
    }

    private func content(_ reading: HomeSleepModel.Reading, premium: Bool? = true) -> DayPlanContent {
        DayPlanContent(reading, premium: premium)
    }

    private static func shown(_ row: DayPlanContent.Row) -> [String] {
        switch row {
        case .sleep(_, let time, let duration, _): [time.shown] + (duration.map { [$0.shown] } ?? [])
        case .awake(_, let value): [value.shown]
        }
    }

    // MARK: The strip and the mark

    func testTheStripAndTheMarkAgreeWithTheFitAtEachStep() throws {
        var marks: [SeedScenario: Bool] = [:]
        for scenario in [SeedScenario.rhythmDays0, .rhythmDays1, .rhythmDays2, .rhythmDays3, .rhythmDays7,
                         .rhythmDays7Same] {
            let reading = try reading(scenario)
            let status = try XCTUnwrap(reading.fitStatus, "\(scenario)")
            XCTAssertNotEqual(reading.now.card.state, .nightOnly, "\(scenario)")
            let content = content(reading)
            switch status.strip {
            case .logSleeps?:
                XCTAssertEqual(content.strip, .init(filled: 0, texts: ["dayplan.strip_start".l]), "\(scenario)")
            case .counted(let days)?:
                let counted = PluralFamily.dayPlanStripCounted.text(days)
                XCTAssertEqual(content.strip, .init(filled: days, texts: days == 2
                                                    ? [counted, "dayplan.strip_approx".l] : [counted]),
                               "\(scenario)")
            case nil:
                XCTAssertNil(content.strip, "\(scenario)")
            }
            XCTAssertEqual(content.showsMark, status.showsMark, "\(scenario)")
            XCTAssertFalse(content.strip != nil && content.showsMark, "\(scenario): never both")
            // Every time and amount the plan forecasts keeps "≈" at every step.
            for row in content.next {
                if case .sleep(_, let time, _, _) = row {
                    XCTAssertTrue(time.shown.contains("≈"), "\(scenario): \(time.shown)")
                }
            }
            marks[scenario] = content.showsMark
        }
        XCTAssertEqual(marks[.rhythmDays7], true, "7 days that differ from the table carry the mark")
        XCTAssertEqual(marks[.rhythmDays7Same], false, "7 days like the table carry none")
    }

    func testTheTablesPlanHasNeitherStripNorMark() throws {
        for scenario in [SeedScenario.rhythmDays0, .rhythmDays7] {
            let content = content(try reading(scenario, mode: .table))
            XCTAssertNil(content.strip)
            XCTAssertFalse(content.showsMark)
        }
    }

    // MARK: Tomorrow

    func testTomorrowShowsFromNoonWithEveryValuePlanned() throws {
        XCTAssertNil(content(try reading(.rhythmDays7, at: "2026-11-30T11:59:00")).tomorrow)
        XCTAssertNotNil(content(try reading(.rhythmDays7, at: "2026-11-30T12:00:00")).tomorrow, "noon itself")
        let reading = try reading(.rhythmDays7, at: "2026-11-30T18:00:00")
        let plan = try XCTUnwrap(reading.tomorrow)
        let rows = try XCTUnwrap(content(reading).tomorrow)
        XCTAssertEqual(rows.count, 1 + plan.windows.count + plan.naps.count + 1)
        guard case .awake(let wake, _) = rows.first, case .sleep(let night, _, nil, nil) = rows.last else {
            return XCTFail("wake first, night last: \(rows)")
        }
        XCTAssertEqual(wake, "schedule.wake".l)
        XCTAssertEqual(night, "sleep.type.night".l)
        for row in rows {
            for value in Self.shown(row) { XCTAssertTrue(value.contains("≈"), value) }
        }
        XCTAssertNil(content(reading, premium: false).tomorrow, "not drawn without Premium")
    }

    /// A free parent sees the lock in Tomorrow's place at any hour, and no
    /// figure of it; while Premium is not known, neither the lock nor Tomorrow.
    func testTheLockStandsInTomorrowsPlace() throws {
        for time in ["2026-11-30T09:00:00", "2026-11-30T18:00:00"] {
            let reading = try reading(.rhythmDays7, at: time)
            let free = content(reading, premium: false)
            XCTAssertTrue(free.locked, time)
            XCTAssertNil(free.tomorrow, time)
            XCTAssertFalse(content(reading, premium: true).locked, time)
            let unknown = content(reading, premium: nil)
            XCTAssertFalse(unknown.locked, time)
            XCTAssertNil(unknown.tomorrow, time)
        }
        XCTAssertNotNil(content(try reading(.rhythmDays7, at: "2026-11-30T18:00:00"), premium: true).tomorrow)
    }

    /// The fit off is the table's plan, Tomorrow included.
    func testTomorrowFollowsTheMode() throws {
        let fitted = try XCTUnwrap(try reading(.rhythmDays7, at: "2026-11-30T18:00:00").tomorrow)
        let table = try XCTUnwrap(try reading(.rhythmDays7, at: "2026-11-30T18:00:00", mode: .table).tomorrow)
        XCTAssertNotEqual(fitted, table, "the seed's days differ from the table")
    }

    /// With no naps, Tomorrow is the wake time and the night only.
    func testANightOnlyTomorrowHasTheWakeAndTheNight() throws {
        let plan = SleepBasePlan.make(row: nil, wakeMinutes: 7 * 60, bedtimeMinutes: 20 * 60, napCount: nil)
        let reading = try reading(.rhythmDays7, at: "2026-11-30T18:00:00")
        let rows = try XCTUnwrap(DayPlanContent(reading.list, card: reading.card, fit: reading.fitStatus,
                                                tomorrow: plan).tomorrow)
        XCTAssertEqual(rows.count, 2, "\(rows)")
        guard case .awake("schedule.wake".l, _) = rows.first, case .sleep("sleep.type.night".l, _, nil, nil) = rows.last
        else { return XCTFail("\(rows)") }
    }

    /// Read only: nothing in Tomorrow can be tapped.
    func testNothingInTomorrowIsAButton() throws {
        let rows = try XCTUnwrap(content(try reading(.rhythmDays7, at: "2026-11-30T18:00:00")).tomorrow)
        let root = try accessibility.host(DayPlanRows(rows: rows, prefix: "dayplan.tomorrow")
                                              .frame(width: 288),
                                          size: CGSize(width: 320, height: 1200))
        let elements = accessibility.elements(root, automation: true)
        XCTAssertFalse(elements.isEmpty)
        XCTAssertTrue(elements.contains { $0.identifier == "dayplan.tomorrow.0" }, "\(elements)")
        for element in elements {
            XCTAssertFalse(element.traits.contains(.button), "\(element)")
        }
    }

    // MARK: The schedule screen

    /// While fitted, the schedule's preview and Auto's count are the fitted
    /// plan's; with no fit they stay the table's.
    func testTheSchedulesPreviewFollowsTheFit() throws {
        let store = try SeededStore(.rhythmDays7, at: "2026-11-30T18:00:00")
        stores.append(store)
        let fit = try XCTUnwrap(SleepFitSource.fit(mode: .fitted, in: store.context, baby: store.baby,
                                                   now: store.now, calendar: calendar))
        XCTAssertNil(SleepFitSource.fit(mode: .table, in: store.context, baby: store.baby, now: store.now,
                                        calendar: calendar))
        let saved = SleepScheduleEdit.Saved(store.baby)
        let age = SleepUsualTable.correctedAgeMonths(birthDate: store.baby.birthDate,
                                                     gestationalWeeks: store.baby.gestationalWeeks, now: store.now)
        let table = SleepScheduleEdit(saved: saved, ageMonths: age)
        let fitted = SleepScheduleEdit(saved: saved, ageMonths: age, fit: fit)
        XCTAssertEqual(table.plan, SleepBasePlan.make(row: table.row, schedule: table.shown))
        XCTAssertEqual(fitted.plan, SleepBasePlan.make(row: fitted.row, schedule: fitted.shown, fit: fit))
        XCTAssertNotEqual(fitted.plan, table.plan, "the seed's days differ from the table")
    }

    // MARK: The release off

    /// Off, the mode is the table's whatever the store says, so the strip
    /// and the mark have nothing to say, and no Premium part is drawn.
    func testWithTheReleaseOffTheModeIsTheTables() {
        XCTAssertFalse(ReleaseFlag.rhythm.isOn)
        let source = SleepPlanModeSource(defaults: suite)
        source.noteEntitlement(true)
        XCTAssertEqual(source.mode, .table)
        XCTAssertNil(source.setFitSwitch(true))
    }
}
#endif
