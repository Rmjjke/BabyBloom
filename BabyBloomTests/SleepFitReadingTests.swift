import XCTest
import SwiftData
@testable import BabyBloom

#if targetEnvironment(simulator)
/// The fit as the readers take it: one reading of the store, its strip and
/// mark, the cache that keeps it for the day, and the time one reading costs.
@MainActor
final class SleepFitReadingTests: XCTestCase {

    private let calendar = Calendar.current
    private let noon = "2026-11-30T12:35:00"
    private var stores: [SeededStore] = []
    private var settings: SleepPlanDeviceSettings!
    private var suiteName = ""

    override func setUp() {
        super.setUp()
        SleepFitCache.shared.reset()
        suiteName = "SleepFitReadingTests.\(UUID().uuidString)"
        settings = SleepPlanDeviceSettings(defaults: UserDefaults(suiteName: suiteName)!)
    }

    override func tearDown() {
        UserDefaults().removePersistentDomain(forName: suiteName)
        stores.removeAll()
        SleepFitCache.shared.reset()
        super.tearDown()
    }

    private func store(_ scenario: SeedScenario, at time: String? = nil) throws -> SeededStore {
        let store = try SeededStore(scenario, at: time ?? noon)
        stores.append(store)
        return store
    }

    private func reading(_ store: SeededStore, mode: SleepPlanMode, at now: Date? = nil) throws -> SleepPlanReading {
        try XCTUnwrap(SleepPlanReading(in: store.context, settings: settings, mode: mode, now: now ?? store.now,
                                       calendar: calendar))
    }

    // MARK: The reading

    func testTheTablesModeReadsNoFit() throws {
        let reading = try reading(store(.rhythmDays7), mode: .table)
        XCTAssertNil(reading.fit)
        XCTAssertNil(reading.fitStatus)
        XCTAssertEqual(reading.plan.base, SleepDayPlan.morningPlan(row: reading.row, schedule: reading.schedule,
                                                                   fit: nil, wakeMinutes: reading.plan.wakeMinutes))
    }

    func testTheStripAndTheMarkComeFromTheReading() throws {
        let expected: [(SeedScenario, SleepFitStatus.Strip?, Int)] = [
            (.rhythmDays0, .logSleeps, 0), (.rhythmDays1, .counted(1), 1), (.rhythmDays2, .counted(2), 2),
            (.rhythmDays3, nil, 3), (.rhythmDays7, nil, 7),
        ]
        for (scenario, strip, days) in expected {
            let reading = try reading(store(scenario), mode: .fitted)
            let status = try XCTUnwrap(reading.fitStatus, "\(scenario)")
            XCTAssertEqual(status.strip, strip, "\(scenario)")
            XCTAssertEqual(reading.fit?.fullDays ?? 0, days, "\(scenario)")
        }
        XCTAssertNil(try reading(store(.rhythmDays0), mode: .fitted).fit, "no full day: the table's plan")
        // A week unlike the table's is marked; a week like it is not.
        XCTAssertTrue(try XCTUnwrap(reading(store(.rhythmDays7), mode: .fitted).fitStatus).showsMark)
        XCTAssertFalse(try XCTUnwrap(reading(store(.rhythmDays7Same), mode: .fitted).fitStatus).showsMark)
    }

    /// Nothing says the plan is ready: the card's planned time keeps its
    /// "≈" at every step of the strip and after it.
    func testEveryPlannedTimeKeepsItsApproximateSign() throws {
        for scenario in [SeedScenario.rhythmDays0, .rhythmDays1, .rhythmDays2, .rhythmDays3, .rhythmDays7] {
            var heroes = 0
            for time in ["2026-11-30T08:05:00", "2026-11-30T12:35:00", "2026-11-30T17:35:00"] {
                let store = try store(scenario, at: time)
                let reading = try reading(store, mode: .fitted)
                let now = settings.readNow(today: reading.today, babyID: store.baby.id, correctedMonth: reading.month,
                                           schedule: { store.baby.sleepSchedule(correctedAgeMonths: $0) },
                                           fit: reading.fit)
                guard let hero = SleepCardContent(now, schedule: reading.schedule).hero else { continue }
                heroes += 1
                XCTAssertTrue(hero.value.shown.contains("≈"), "\(scenario) @ \(time): \(hero.value.shown)")
            }
            XCTAssertGreaterThan(heroes, 0, "\(scenario)")
        }
    }

    // MARK: The cache

    func testAKeyIsReadOnceAndAFewKeysAreKept() {
        let cache = SleepFitCache()
        var reads = 0
        func key(_ fingerprint: Int) -> SleepFitCache.Key {
            SleepFitCache.Key(baby: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
                              day: Date(timeIntervalSince1970: 0),
                              terms: SleepBabyTerms(birthDate: Date(timeIntervalSince1970: 0)),
                              fingerprint: fingerprint)
        }
        func read(_ fingerprint: Int) { _ = cache.fit(for: key(fingerprint)) { reads += 1; return nil } }
        read(1); read(1)
        XCTAssertEqual(reads, 1, "the same key")
        read(2)
        XCTAssertEqual(reads, 2, "another key")
        for fingerprint in 2...SleepFitCache.capacity + 1 { read(fingerprint) }
        read(2)
        XCTAssertEqual(reads, SleepFitCache.capacity + 1, "the newest are kept")
        read(1)
        XCTAssertEqual(reads, SleepFitCache.capacity + 2, "the oldest gave way")
    }

    func testAnEditedSleepReadsTheFitAgain() throws {
        let store = try store(.rhythmDays3)
        XCTAssertEqual(try reading(store, mode: .fitted).fit?.fullDays, 3)
        // Yesterday's last nap removed: the day is no longer full.
        let yesterday = try XCTUnwrap(calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: store.now)))
        let nap = try XCTUnwrap(store.entries().last { $0.type == .nap && calendar.isDate($0.startTime, inSameDayAs: yesterday) })
        store.context.delete(nap)
        try store.context.save()
        XCTAssertEqual(try reading(store, mode: .fitted).fit?.fullDays, 2)
    }

    func testAnIgnoredSleepAndChangedTermsReadTheFitAgain() throws {
        let store = try store(.rhythmDays3)
        let yesterday = try XCTUnwrap(calendar.date(byAdding: .day, value: -1, to: calendar.startOfDay(for: store.now)))
        let nap = try XCTUnwrap(store.entries().last { $0.type == .nap && calendar.isDate($0.startTime, inSameDayAs: yesterday) })
        func fit(ignoring ignored: UUID? = nil) -> SleepFit? {
            SleepFitSource.fit(mode: .fitted, in: store.context, baby: store.baby, ignoring: ignored, now: store.now,
                               calendar: calendar)
        }
        XCTAssertEqual(fit()?.fullDays, 3)
        XCTAssertEqual(fit(ignoring: nap.id)?.fullDays, 2, "read as if not logged")
        XCTAssertEqual(fit()?.fullDays, 3, "the kept fit, not the one read without the nap")
        // A parent's count of six makes every day's plan want six naps, so no
        // day is full any more: the terms are part of the key.
        store.baby.sleepNapCountManual = 6
        XCTAssertNil(fit())
    }

    // MARK: The budget

    /// One reading in the fitted mode on 120 days of records, on the
    /// simulator: cold with the cache empty, warm with the day's fit kept.
    func testOneReadingStaysUnderItsBudget() throws {
        let coldBudget = 0.250, warmBudget = 0.050
        let store = try store(.history120)
        func median(_ cold: Bool) throws -> Double {
            var times: [Double] = []
            for _ in 0..<5 {
                if cold { SleepFitCache.shared.reset() }
                let start = Date()
                let reading = try reading(store, mode: .fitted)
                times.append(Date().timeIntervalSince(start))
                XCTAssertNotNil(reading.fit)
            }
            return times.sorted()[2]
        }
        let cold = try median(true)
        _ = try reading(store, mode: .fitted)
        let warm = try median(false)
        print("SleepFitReading budget: cold \(Int(cold * 1000)) ms, warm \(Int(warm * 1000)) ms")
        XCTAssertLessThanOrEqual(cold, coldBudget)
        XCTAssertLessThanOrEqual(warm, warmBudget)
    }

    // MARK: The reminders

    /// The chain waits for the fitted plan's moments, not the table's.
    func testTheRemindersFollowTheFittedPlan() throws {
        let store = try store(.rhythmDays7, at: "2026-11-30T10:05:00")
        let reading = try reading(store, mode: .fitted)
        let fit = try XCTUnwrap(reading.fit)
        let facts = reading.today.facts, now = reading.today.nowMinutes
        let fitted = SleepReminderPlan.nextChangeMinute(row: reading.row, schedule: reading.schedule, fit: fit,
                                                        facts: facts, now: now)
        let table = SleepReminderPlan.nextChangeMinute(row: reading.row, schedule: reading.schedule, fit: nil,
                                                       facts: facts, now: now)
        XCTAssertNotNil(fitted)
        XCTAssertNotEqual(fitted, table)

        let input = try XCTUnwrap(SleepReminderSync.input(in: store.context, settings: settings, mode: .fitted,
                                                          now: store.now, calendar: calendar))
        XCTAssertEqual(input.fit, fit)
        XCTAssertEqual(input.plan, reading.plan)
        // Tomorrow takes the fit as it stands today.
        let tomorrowNoon = try XCTUnwrap(calendar.date(byAdding: .hour, value: 36,
                                                       to: calendar.startOfDay(for: store.now)))
        let month = store.terms.month(on: tomorrowNoon)
        let schedule = store.baby.sleepSchedule(correctedAgeMonths: month)
        XCTAssertEqual(input.tomorrow, SleepBasePlan.make(row: SleepUsualTable.row(month: month), schedule: schedule,
                                                          fit: fit))
        XCTAssertNotEqual(input.tomorrow, SleepBasePlan.make(row: SleepUsualTable.row(month: month),
                                                             schedule: schedule))
        // The reminders screen reads the same fit.
        XCTAssertEqual(SleepFitSource.fit(mode: .fitted, in: store.context, baby: store.baby, now: store.now,
                                          calendar: calendar), fit)
        XCTAssertNil(SleepFitSource.fit(mode: .table, in: store.context, baby: store.baby, now: store.now,
                                        calendar: calendar))
    }
}
#endif
