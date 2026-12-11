import SwiftData
import UserNotifications
import XCTest
@testable import BabyBloom

#if targetEnvironment(simulator)
/// "Tomorrow" on the plan screen and tomorrow's reminder chain read one plan:
/// in both modes, from noon, at tomorrow's age, with nothing of today in it.
@MainActor
final class SleepTomorrowTests: XCTestCase {

    /// Holds requests as the system centre would.
    private final class FakeCenter: NotificationCenterSeam, @unchecked Sendable {
        private let lock = NSLock()
        private var store: [String: UNNotificationRequest] = [:]

        var requests: [String: UNNotificationRequest] { lock.withLock { store } }

        func pending() async -> [UNNotificationRequest] { lock.withLock { Array(store.values) } }

        func add(_ request: UNNotificationRequest, then: (@Sendable () -> Void)?) {
            lock.withLock { store[request.identifier] = request }
            then?()
        }

        func remove(_ identifiers: [String]) {
            lock.withLock { identifiers.forEach { store[$0] = nil } }
        }
    }

    private let calendar = Calendar.current
    private var stores: [SeededStore] = []
    private var suite: UserDefaults!
    private var suiteName = ""
    private var settings: SleepPlanDeviceSettings!

    override func setUp() {
        super.setUp()
        SleepFitCache.shared.reset()
        suiteName = "SleepTomorrowTests.\(UUID().uuidString)"
        suite = UserDefaults(suiteName: suiteName)
        settings = SleepPlanDeviceSettings(defaults: suite)
    }

    override func tearDown() {
        suite.removePersistentDomain(forName: suiteName)
        stores.removeAll()
        SleepFitCache.shared.reset()
        super.tearDown()
    }

    private func store(_ scenario: SeedScenario, at time: String) throws -> SeededStore {
        let store = try SeededStore(scenario, at: time)
        stores.append(store)
        return store
    }

    private func home(_ context: ModelContext, mode: SleepPlanMode, now: Date) -> HomeSleepModel {
        let home = HomeSleepModel(settings: settings, context: { context }, storePutDown: { _ in },
                                  mode: { mode })
        home.refresh(now: now)
        return home
    }

    /// The moments tomorrow's pending requests name: each fire plus its lead.
    private func pendingTomorrow(_ context: ModelContext, mode: SleepPlanMode,
                                 now: Date) async throws -> [String: Date] {
        let center = FakeCenter()
        let sync = SleepReminderSync(center: center, context: { context }, settings: settings,
                                     medicationDefaults: suite, calendar: { [calendar] in calendar },
                                     mode: { mode }, permission: { .allowed })
        await sync.rebuild(now: now).value
        var out: [String: Date] = [:]
        for (id, request) in center.requests where id.hasPrefix(SleepReminderPlan.planPrefix + "tomorrow.") {
            let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
            let fire = try XCTUnwrap(calendar.date(from: trigger.dateComponents))
            let lead = settings.reminder(id.hasSuffix("bedtime") ? .beforeBedtime : .beforeNap).leadMinutes
            out[String(id.dropFirst(SleepReminderPlan.planPrefix.count))] = fire.addingTimeInterval(TimeInterval(lead * 60))
        }
        return out
    }

    // MARK: One plan

    /// The screen's times are the pending requests' times, in the table's
    /// mode and in the fitted one, and the two modes give different plans.
    func testTheScreensTomorrowIsTheTimesOfTomorrowsPendingRemindersInBothModes() async throws {
        // After the day's last nap: while a sleep runs there is no chain for tomorrow.
        let store = try store(.rhythmDays7, at: "2026-11-30T18:00:00")
        XCTAssertNil(SleepPlanReading(in: store.context, settings: settings, mode: .table, now: store.now,
                                      calendar: calendar)?.today.running)
        let next = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: store.now)))
        var plans: [SleepPlanMode: SleepBasePlan] = [:]
        for mode in SleepPlanMode.allCases {
            let tomorrow = try XCTUnwrap(home(store.context, mode: mode, now: store.now).reading?.tomorrow)
            var shown: [String: Date] = [:]
            for (index, nap) in tomorrow.naps.enumerated() {
                shown["tomorrow.nap.\(index)"] = SleepBasePlan.Slot.date(nap.start, on: next, calendar: calendar)
            }
            shown["tomorrow.bedtime"] = SleepBasePlan.Slot.date(tomorrow.bedtimeMinutes, on: next, calendar: calendar)
            XCTAssertFalse(tomorrow.naps.isEmpty, "\(mode)")
            let pending = try await pendingTomorrow(store.context, mode: mode, now: store.now)
            XCTAssertEqual(pending, shown, "\(mode)")
            plans[mode] = tomorrow
        }
        XCTAssertNotNil(SleepPlanReading(in: store.context, settings: settings, mode: .fitted, now: store.now,
                                         calendar: calendar)?.fit)
        XCTAssertNotEqual(plans[.table], plans[.fitted], "the fitted mode lays its own times")
    }

    func testTomorrowShowsFromNoonNotAtElevenFiftyNine() throws {
        let store = try store(.rhythmDays7, at: "2026-11-30T11:59:00")
        for mode in SleepPlanMode.allCases {
            XCTAssertNil(home(store.context, mode: mode, now: store.now).reading?.tomorrow, "\(mode)")
            let noon = store.now.addingTimeInterval(60)
            let reading = try XCTUnwrap(SleepPlanReading(in: store.context, settings: settings, mode: mode,
                                                         now: noon, calendar: calendar))
            XCTAssertEqual(home(store.context, mode: mode, now: noon).reading?.tomorrow, reading.tomorrow, "\(mode)")
        }
    }

    /// Tomorrow is the base plan at tomorrow's age, and a sleep logged
    /// today leaves it as it was.
    func testNothingLoggedTodayCarriesOverIntoTomorrow() throws {
        let store = try store(.rhythmDays7, at: "2026-11-30T15:00:00")
        func reading(_ mode: SleepPlanMode) throws -> SleepPlanReading {
            try XCTUnwrap(SleepPlanReading(in: store.context, settings: settings, mode: mode, now: store.now,
                                           calendar: calendar))
        }
        let month = SleepUsualTable.correctedAgeMonths(birthDate: store.baby.birthDate,
                                                       gestationalWeeks: store.baby.gestationalWeeks,
                                                       now: store.now.addingTimeInterval(86_400))
        var before: [SleepPlanMode: SleepBasePlan] = [:]
        for mode in SleepPlanMode.allCases {
            let read = try reading(mode)
            XCTAssertEqual(read.tomorrow, SleepBasePlan.make(row: SleepUsualTable.row(month: month),
                                                             schedule: store.baby.sleepSchedule(correctedAgeMonths: month),
                                                             fit: read.fit), "\(mode)")
            before[mode] = read.tomorrow
        }
        let dayBefore = try reading(.table).plan

        let nap = SleepEntry(startTime: store.now.addingTimeInterval(-50 * 60), type: .nap)
        nap.endTime = store.now.addingTimeInterval(-5 * 60)
        nap.baby = store.baby
        store.context.insert(nap)
        try store.context.save()
        SleepFitCache.shared.reset()

        XCTAssertNotEqual(try reading(.table).plan, dayBefore, "today's plan takes the nap")
        for mode in SleepPlanMode.allCases {
            XCTAssertEqual(try reading(mode).tomorrow, before[mode], "\(mode)")
        }
    }

    /// Noon by the clock on the day the clocks go forward, and the day's
    /// last minute against the next day's first.
    func testTheNoonEdgeHoldsOnAClockChangeAndTomorrowGoesAtMidnight() throws {
        var berlin = Calendar(identifier: .gregorian)
        berlin.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Berlin"))
        let container = try ModelContainer(
            for: AppSchema.schema,
            configurations: [ModelConfiguration(schema: AppSchema.schema, isStoredInMemoryOnly: true,
                                                cloudKitDatabase: .none)])
        let context = container.mainContext
        let birth = try XCTUnwrap(berlin.date(from: DateComponents(year: 2025, month: 9, day: 10, hour: 8)))
        context.insert(Baby(name: "Mia", birthDate: birth, gender: .female, feedingType: .breast))
        try context.save()
        func shows(_ day: Int, _ hour: Int, _ minute: Int) throws -> Bool {
            let now = try XCTUnwrap(berlin.date(from: DateComponents(year: 2026, month: 3, day: day, hour: hour,
                                                                     minute: minute)))
            return try XCTUnwrap(SleepPlanReading(in: context, settings: settings, mode: .table, now: now,
                                                  calendar: berlin)).showsTomorrow
        }
        // 2026-03-29 is 23 hours long in Berlin: 12:00 is 11 hours after midnight.
        XCTAssertFalse(try shows(29, 11, 59))
        XCTAssertTrue(try shows(29, 12, 0))
        XCTAssertTrue(try shows(29, 23, 59))
        XCTAssertFalse(try shows(30, 0, 0))
    }

    // MARK: Tomorrow's age

    /// On the eve of a month's birthday the screen's "Tomorrow" takes the new
    /// age's row and default times, as the chain does.
    func testAMonthBirthdayTomorrowTakesTomorrowsRow() async throws {
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2024, month: 3, day: 14, hour: 12)))
        let morning = try XCTUnwrap(calendar.date(from: DateComponents(year: 2024, month: 3, day: 15, hour: 6)))
        let container = try ModelContainer(
            for: AppSchema.schema,
            configurations: [ModelConfiguration(schema: AppSchema.schema, isStoredInMemoryOnly: true,
                                                cloudKitDatabase: .none)])
        let context = container.mainContext
        let birth = try XCTUnwrap(calendar.date(byAdding: .month, value: -2, to: morning))
        context.insert(Baby(name: "Mia", birthDate: birth, gender: .female, feedingType: .breast))
        try context.save()

        let reading = try XCTUnwrap(SleepPlanReading(in: context, settings: settings, mode: .table, now: now,
                                                     calendar: calendar))
        XCTAssertEqual(reading.month, 1)
        XCTAssertEqual(reading.schedule.bedtimeMinutes, 1350)
        let tomorrow = try XCTUnwrap(home(context, mode: .table, now: now).reading?.tomorrow)
        XCTAssertEqual(tomorrow, SleepBasePlan.make(row: SleepUsualTable.row(month: 2), wakeMinutes: 420,
                                                    bedtimeMinutes: 1305, napCount: nil))
        let pending = try await pendingTomorrow(context, mode: .table, now: now)
        let next = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)))
        XCTAssertEqual(pending["tomorrow.bedtime"], SleepBasePlan.Slot.date(1305, on: next, calendar: calendar))
    }
}
#endif
