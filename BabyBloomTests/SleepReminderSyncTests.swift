import SwiftData
import UIKit
import UserNotifications
import XCTest
@testable import BabyBloom

/// The notification centre holds exactly the sleep reminders the plan wants
/// after every pass, whatever started it, and leaves every other kind alone.
@MainActor
final class SleepReminderSyncTests: XCTestCase {

    /// Holds requests as the system centre would: an add under a pending id
    /// replaces it.
    private final class FakeCenter: NotificationCenterSeam, @unchecked Sendable {
        private let lock = NSLock()
        private var store: [String: UNNotificationRequest] = [:]

        var requests: [String: UNNotificationRequest] { lock.withLock { store } }
        var ids: Set<String> { Set(requests.keys) }

        func pending() async -> [UNNotificationRequest] { lock.withLock { Array(store.values) } }

        func add(_ request: UNNotificationRequest, then: (@Sendable () -> Void)?) {
            lock.withLock { store[request.identifier] = request }
            then?()
        }

        func remove(_ identifiers: [String]) {
            lock.withLock { identifiers.forEach { store[$0] = nil } }
        }

        func seed(_ identifiers: [String]) {
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 3600, repeats: false)
            lock.withLock {
                for id in identifiers {
                    store[id] = UNNotificationRequest(identifier: id, content: UNMutableNotificationContent(),
                                                      trigger: trigger)
                }
            }
        }
    }

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    /// Today on the real clock: a pass that `start` sets off plans from it.
    private static let today = calendar.startOfDay(for: Date())

    private var center: FakeCenter!
    private var container: ModelContainer!
    private var context: ModelContext!
    private var baby: Baby!
    private var suite: UserDefaults!
    private var suiteName = ""
    private var settings: SleepPlanDeviceSettings!

    override func setUp() async throws {
        try await super.setUp()
        center = FakeCenter()
        container = try ModelContainer(
            for: AppSchema.schema,
            configurations: [ModelConfiguration(schema: AppSchema.schema, isStoredInMemoryOnly: true,
                                                cloudKitDatabase: .none)])
        context = ModelContext(container)
        suiteName = "SleepReminderSyncTests.\(UUID().uuidString)"
        suite = UserDefaults(suiteName: suiteName)
        settings = SleepPlanDeviceSettings(defaults: suite)

        // About six and a half months old, on a 07:00 to 20:15 schedule.
        baby = Baby(name: "Mia", birthDate: moment(-200, 0), gender: .female, feedingType: .breast)
        baby.sleepWakeMinutes = 420
        baby.sleepBedtimeMinutes = 1215
        context.insert(baby)
        for day in -4 ... -1 {
            log(.night, from: moment(day - 1, 1215), to: moment(day, 420))
            log(.nap, from: moment(day, 570), to: moment(day, 645))
            log(.nap, from: moment(day, 780), to: moment(day, 870))
            log(.nap, from: moment(day, 1005), to: moment(day, 1035))
        }
        log(.night, from: moment(-1, 1215), to: moment(0, 420))
        try context.save()
    }

    override func tearDown() async throws {
        suite.removePersistentDomain(forName: suiteName)
        try await super.tearDown()
    }

    // MARK: Helpers

    private func moment(_ day: Int, _ minutes: Int) -> Date {
        Self.calendar.date(byAdding: .minute, value: day * 1440 + minutes, to: Self.today)!
    }

    @discardableResult
    private func log(_ type: SleepEntry.SleepType, from start: Date, to end: Date?) -> SleepEntry {
        let entry = SleepEntry(startTime: start, type: type)
        entry.endTime = end
        entry.baby = baby
        context.insert(entry)
        return entry
    }

    /// Notifications allowed unless a test says otherwise: the test host's
    /// own answer is not this suite's business.
    private func makeSync(permission: NotificationPermission.State = .allowed) -> SleepReminderSync {
        let context = self.context!
        return SleepReminderSync(center: center, context: { context }, settings: settings,
                                 medicationDefaults: suite,
                                 calendar: { Self.calendar },
                                 permission: { permission })
    }

    private func sleepIDs() -> Set<String> {
        center.ids.filter(SleepReminderPlan.owns)
    }

    /// One pass at `minute` of today, then the centre's sleep ids against
    /// what the plan wants at that moment.
    private func assertPendingIsThePlan(_ sync: SleepReminderSync, at minute: Int,
                                        file: StaticString = #filePath, line: UInt = #line) async {
        let now = moment(0, minute)
        await sync.rebuild(now: now).value
        let wanted = Set(SleepReminderPlan.fit(sync.wanted(now: now), room: await sync.room(now: now)).map(\.id))
        XCTAssertFalse(wanted.isEmpty, file: file, line: line)
        XCTAssertEqual(sleepIDs(), wanted, file: file, line: line)
    }

    // MARK: Triggers

    func testAPassLeavesExactlyThePlansRemindersWithTheBedtimeAmongThem() async {
        let sync = makeSync()
        await assertPendingIsThePlan(sync, at: 480)
        XCTAssertTrue(center.ids.contains("bb.sleep.plan.today.bedtime"))
        XCTAssertTrue(center.ids.contains("bb.sleep.plan.tomorrow.bedtime"))
    }

    func testLoggingASleepCancelsTheChainAndStoppingItRebuildsIt() async throws {
        let sync = makeSync()
        await assertPendingIsThePlan(sync, at: 480)

        let running = log(.nap, from: moment(0, 570), to: nil)
        try context.save()
        await assertPendingIsThePlan(sync, at: 600)
        XCTAssertEqual(sleepIDs(), ["bb.sleep.active"], "with the wake switch off, no plan reminder runs a nap")

        running.endTime = moment(0, 640)
        try context.save()
        await assertPendingIsThePlan(sync, at: 641)
        XCTAssertTrue(center.ids.contains("bb.sleep.plan.today.bedtime"))
        XCTAssertFalse(center.ids.contains("bb.sleep.active"))
    }

    func testThePreWakeIsSetForARunningNapAndGoesWhenItStopsOrIsDeleted() async throws {
        settings.setReminder(.beforeWake, .init(isOn: true, leadMinutes: 5))
        let sync = makeSync()

        let stopped = log(.nap, from: moment(0, 570), to: nil)
        try context.save()
        await assertPendingIsThePlan(sync, at: 600)
        XCTAssertEqual(sleepIDs().filter { $0.hasPrefix(SleepReminderPlan.planPrefix) }, ["bb.sleep.plan.wake"])
        stopped.endTime = moment(0, 640)
        try context.save()
        await assertPendingIsThePlan(sync, at: 641)
        XCTAssertFalse(center.ids.contains("bb.sleep.plan.wake"))

        let deleted = log(.nap, from: moment(0, 780), to: nil)
        try context.save()
        await assertPendingIsThePlan(sync, at: 800)
        XCTAssertTrue(center.ids.contains("bb.sleep.plan.wake"))
        context.delete(deleted)
        try context.save()
        await assertPendingIsThePlan(sync, at: 801)
        XCTAssertFalse(center.ids.contains("bb.sleep.plan.wake"))
        XCTAssertFalse(center.ids.contains("bb.sleep.active"))
    }

    /// Today's plan reminders and their times: the ids stay the same when
    /// the day moves.
    private func pendingToday() throws -> [String: Int] {
        try center.requests.filter { $0.key.hasPrefix("bb.sleep.plan.today.") }.mapValues {
            let parts = try XCTUnwrap($0.trigger as? UNCalendarNotificationTrigger).dateComponents
            XCTAssertEqual(parts.day, Self.calendar.component(.day, from: Self.today))
            return try XCTUnwrap(parts.hour) * 60 + XCTUnwrap(parts.minute)
        }
    }

    func testEachPutDownNowMovesThePendingRemindersToTheReplannedDay() async throws {
        let sync = makeSync()
        func reading(at minute: Int) throws -> SleepPlanReading {
            try XCTUnwrap(SleepPlanReading(in: context, settings: settings, now: moment(0, minute),
                                           calendar: Self.calendar))
        }
        let morning = try reading(at: 480)
        guard case .nap(let start, false)? = morning.plan.nextSleep else { return XCTFail("a nap is next") }
        await sync.rebuild(now: moment(0, start + 9)).value
        var before = try pendingToday()

        for tap in [start + 10, start + 30] {
            // With the seconds a real tap has.
            await sync.putDownNow(SleepPutDown(at: moment(0, tap).addingTimeInterval(40),
                                               lastSleepEnd: morning.today.lastFinished?.end)).value
            // The plan, made by hand from the morning's facts and the tap.
            var facts = morning.today.facts
            facts.putDownMinutes = tap
            let plan = SleepDayPlan.make(row: morning.row, schedule: morning.schedule, fit: nil, facts: facts, now: tap)
            XCTAssertEqual(plan.nextSleep, .nap(startMinutes: tap, overdue: true))
            XCTAssertEqual(try reading(at: tap).plan, plan, "what the card reads")

            var planned = ["bb.sleep.plan.today.bedtime": plan.bedtimeMinutes - 20]
            for (index, nap) in plan.naps.enumerated() where nap.state == .planned {
                planned["bb.sleep.plan.today.nap.\(index)"] = nap.start - 20
            }
            XCTAssertGreaterThan(planned.count, 1, "a nap is still to come")
            let pending = try pendingToday()
            XCTAssertEqual(pending, planned)
            XCTAssertNotEqual(pending, before, "the tap moved the day")
            before = pending
        }

        // A pass that something else starts later keeps the tap.
        await sync.rebuild(now: moment(0, start + 31)).value
        XCTAssertEqual(try pendingToday(), before)
    }

    /// A sleep added before the tap takes its nap, so the reminders are
    /// those of the day with no tap.
    func testADroppedTapLeavesTheRemindersOfTheDayWithoutIt() async throws {
        let sync = makeSync()
        let morning = try XCTUnwrap(SleepPlanReading(in: context, settings: settings, now: moment(0, 480),
                                                     calendar: Self.calendar))
        guard case .nap(let start, false)? = morning.plan.nextSleep else { return XCTFail("a nap is next") }
        let tap = start + 30
        let stored = SleepPutDown(at: moment(0, tap), lastSleepEnd: morning.today.lastFinished?.end)
        await sync.putDownNow(stored).value
        let tapped = try pendingToday()

        log(.nap, from: moment(0, start), to: moment(0, start + 20))
        try context.save()
        await sync.rebuild(now: moment(0, tap + 1)).value
        let dropped = try pendingToday()
        XCTAssertEqual(settings.putDown(at: moment(0, tap + 1), calendar: Self.calendar), stored, "still stored")

        let other = try XCTUnwrap(UserDefaults(suiteName: suiteName + ".untapped"))
        defer { other.removePersistentDomain(forName: suiteName + ".untapped") }
        let untapped = try XCTUnwrap(SleepPlanReading(in: context, settings: SleepPlanDeviceSettings(defaults: other),
                                                      now: moment(0, tap + 1), calendar: Self.calendar))
        var planned = ["bb.sleep.plan.today.bedtime": untapped.plan.bedtimeMinutes - 20]
        for (index, nap) in untapped.plan.naps.enumerated() where nap.state == .planned {
            planned["bb.sleep.plan.today.nap.\(index)"] = nap.start - 20
        }
        XCTAssertEqual(dropped, planned)
        XCTAssertNotEqual(dropped, tapped)
    }

    func testAScheduleChangeMovesTheBedtimeReminder() async throws {
        let sync = makeSync()
        await assertPendingIsThePlan(sync, at: 480)
        let before = try XCTUnwrap(center.requests["bb.sleep.plan.tomorrow.bedtime"]?.trigger
            as? UNCalendarNotificationTrigger)
        XCTAssertEqual(before.dateComponents.hour, 19)
        XCTAssertEqual(before.dateComponents.minute, 55)

        baby.sleepBedtimeMinutes = 1170
        try context.save()
        await assertPendingIsThePlan(sync, at: 481)
        let after = try XCTUnwrap(center.requests["bb.sleep.plan.tomorrow.bedtime"]?.trigger
            as? UNCalendarNotificationTrigger)
        XCTAssertEqual(after.dateComponents.hour, 19)
        XCTAssertEqual(after.dateComponents.minute, 10)
    }

    /// On the eve of a month's birthday tomorrow's plan takes the new age's
    /// default times, and a stored 0 that is still Auto today is "No naps".
    func testTomorrowsPlanTakesItsRowAndScheduleAtTomorrowsAge() throws {
        let now = try XCTUnwrap(Self.calendar.date(from: DateComponents(year: 2024, month: 3, day: 14, hour: 10)))
        func input(bornMonthsBefore months: Int, naps: Int?) throws -> SleepReminderPlan.Input {
            let container = try ModelContainer(
                for: AppSchema.schema,
                configurations: [ModelConfiguration(schema: AppSchema.schema, isStoredInMemoryOnly: true,
                                                    cloudKitDatabase: .none)])
            let context = ModelContext(container)
            let tomorrow = try XCTUnwrap(Self.calendar.date(from: DateComponents(year: 2024, month: 3, day: 15, hour: 6)))
            let birth = try XCTUnwrap(Self.calendar.date(byAdding: .month, value: -months, to: tomorrow))
            let baby = Baby(name: "Mia", birthDate: birth, gender: .female, feedingType: .breast)
            baby.sleepNapCountManual = naps
            context.insert(baby)
            try context.save()
            return try XCTUnwrap(SleepReminderSync.input(in: context, settings: settings, now: now,
                                                         calendar: Self.calendar))
        }

        let young = try input(bornMonthsBefore: 2, naps: nil)
        XCTAssertEqual(young.row?.month, 1)
        XCTAssertEqual(young.schedule.bedtimeMinutes, 1350)
        XCTAssertEqual(young.tomorrow.bedtimeMinutes, 1305)
        XCTAssertEqual(young.tomorrow, SleepBasePlan.make(row: SleepUsualTable.row(month: 2), wakeMinutes: 420,
                                                          bedtimeMinutes: 1305, napCount: nil))

        let older = try input(bornMonthsBefore: 12, naps: 0)
        XCTAssertEqual(older.row?.month, 11)
        XCTAssertNil(older.schedule.napCount)
        XCTAssertTrue(older.tomorrow.isNightOnly)
    }

    /// The still-sleeping body quotes the button in the baby's form, so the
    /// input carries the first baby's sex.
    func testTheInputCarriesTheBabysSex() throws {
        let now = try XCTUnwrap(Self.calendar.date(from: DateComponents(year: 2024, month: 3, day: 14, hour: 10)))
        func input(_ gender: Baby.Gender) throws -> SleepReminderPlan.Input {
            let container = try ModelContainer(
                for: AppSchema.schema,
                configurations: [ModelConfiguration(schema: AppSchema.schema, isStoredInMemoryOnly: true,
                                                    cloudKitDatabase: .none)])
            let context = ModelContext(container)
            let birth = try XCTUnwrap(Self.calendar.date(byAdding: .month, value: -4, to: now))
            context.insert(Baby(name: "Mia", birthDate: birth, gender: gender, feedingType: .breast))
            try context.save()
            return try XCTUnwrap(SleepReminderSync.input(in: context, settings: settings, now: now,
                                                         calendar: Self.calendar))
        }

        XCTAssertEqual(try input(.female).girl, true)
        XCTAssertEqual(try input(.male).girl, false)
    }

    func testTheNextDayTurnsTomorrowsChainIntoTodays() async {
        let sync = makeSync()
        await assertPendingIsThePlan(sync, at: 480)
        // A time change at midnight: the same store, a new day.
        await assertPendingIsThePlan(sync, at: 1440 + 30)
        XCTAssertTrue(center.ids.contains("bb.sleep.plan.today.bedtime"))
    }

    func testASwitchChangedOnThisPhoneIsTakenOnTheNextPass() async {
        let sync = makeSync()
        await assertPendingIsThePlan(sync, at: 480)
        settings.setReminder(.beforeNap, .init(isOn: false, leadMinutes: 20))
        let own = SleepPlanDeviceSettings.OwnReminder(text: "Vitamin D", minutes: 600)
        settings.setOwnReminders([own])
        await assertPendingIsThePlan(sync, at: 480)
        XCTAssertFalse(sleepIDs().contains { $0.contains(".nap.") })
        XCTAssertTrue(center.ids.contains("bb.sleep.own.\(own.id.uuidString)"))
    }

    func testALeadTimeChangeMovesThePendingTime() async throws {
        let sync = makeSync()
        await assertPendingIsThePlan(sync, at: 480)
        func bedtime() throws -> DateComponents {
            try XCTUnwrap(center.requests["bb.sleep.plan.tomorrow.bedtime"]?.trigger
                as? UNCalendarNotificationTrigger).dateComponents
        }
        XCTAssertEqual(try bedtime().hour, 19)
        XCTAssertEqual(try bedtime().minute, 55)

        settings.setReminder(.beforeBedtime, .init(isOn: true, leadMinutes: 45))
        await assertPendingIsThePlan(sync, at: 481)
        XCTAssertEqual(try bedtime().hour, 19)
        XCTAssertEqual(try bedtime().minute, 30)
    }

    func testARemovedOrSwitchedOffOwnReminderLeavesPendingOnTheNextPass() async {
        let bath = SleepPlanDeviceSettings.OwnReminder(text: "Bath", minutes: 1110)
        let vitamin = SleepPlanDeviceSettings.OwnReminder(text: "Vitamin D", minutes: 600)
        settings.setOwnReminders([bath, vitamin])
        let sync = makeSync()
        await sync.rebuild(now: moment(0, 480)).value
        XCTAssertTrue(center.ids.isSuperset(of: ["bb.sleep.own.\(bath.id.uuidString)",
                                                 "bb.sleep.own.\(vitamin.id.uuidString)"]))

        settings.setOwnReminders(SleepRemindersEdit.deleting(bath.id, from: settings.ownReminders))
        await sync.rebuild(now: moment(0, 481)).value
        XCTAssertFalse(center.ids.contains("bb.sleep.own.\(bath.id.uuidString)"))
        XCTAssertTrue(center.ids.contains("bb.sleep.own.\(vitamin.id.uuidString)"))

        var off = vitamin
        off.isOn = false
        settings.setOwnReminders(SleepRemindersEdit.saving(off, in: settings.ownReminders) ?? [])
        await sync.rebuild(now: moment(0, 482)).value
        XCTAssertFalse(sleepIDs().contains { $0.hasPrefix("bb.sleep.own.") })
    }

    /// The hints and the reminders are separate choices: with the hints
    /// off, the reminders' switches still decide what is pending.
    func testTheSwitchesWorkWithTheHintsOff() async throws {
        baby.sleepHintsOn = false
        try context.save()
        let sync = makeSync()
        await assertPendingIsThePlan(sync, at: 480)
        XCTAssertTrue(sleepIDs().contains { $0.contains(".nap.") })
        XCTAssertTrue(center.ids.contains("bb.sleep.plan.today.bedtime"))

        settings.setReminder(.beforeNap, .init(isOn: false, leadMinutes: 20))
        settings.setReminder(.beforeBedtime, .init(isOn: false, leadMinutes: 20))
        await sync.rebuild(now: moment(0, 481)).value
        XCTAssertFalse(sleepIDs().contains { $0.hasPrefix(SleepReminderPlan.planPrefix) })
    }

    func testARepeatedPassChangesNothing() async {
        let sync = makeSync()
        await assertPendingIsThePlan(sync, at: 480)
        let first = center.ids
        await assertPendingIsThePlan(sync, at: 480)
        XCTAssertEqual(center.ids, first)
    }

    /// The wiring every surface rests on: a save starts a pass with no call
    /// from the surface that saved, and the time-change notice starts one too.
    func testASaveAndATimeChangeEachStartAPass() async throws {
        let sync = makeSync()
        sync.start()
        try await waitForPasses(sync, atLeast: 1)
        let afterStart = sync.passes

        log(.nap, from: AppClock.now.addingTimeInterval(-600), to: nil)
        try context.save()
        try await waitForPasses(sync, atLeast: afterStart + 1)
        XCTAssertTrue(center.ids.contains("bb.sleep.active"))

        let afterSave = sync.passes
        NotificationCenter.default.post(name: UIApplication.significantTimeChangeNotification, object: nil)
        try await waitForPasses(sync, atLeast: afterSave + 1)
    }

    /// A lapse plans the chain again, by the table's plan, and tells the
    /// screens once; the same answer again plans and tells nothing.
    func testALapsePlansTheChainAgainByTheTable() async {
        final class Count: @unchecked Sendable { var value = 0 }
        let told = Count()
        let observer = NotificationCenter.default.addObserver(
            forName: SleepPlanModeSync.changed, object: nil, queue: nil) { _ in told.value += 1 }
        defer { NotificationCenter.default.removeObserver(observer) }
        let source = SleepPlanModeSource(defaults: suite, releaseOn: { true })
        source.noteEntitlement(true)
        let context = self.context!
        let sync = SleepReminderSync(center: center, context: { context }, settings: settings,
                                     medicationDefaults: suite, calendar: { Self.calendar },
                                     mode: { source.mode })
        let now = moment(0, 480)
        await sync.rebuild(now: now).value
        XCTAssertEqual(source.mode, .fitted)
        let before = sync.passes

        XCTAssertNil(SleepPlanModeSync.apply(source.noteEntitlement(true), sync: sync, now: now))
        XCTAssertEqual(told.value, 0)
        let change = source.noteEntitlement(false)
        XCTAssertEqual(change, .lapsed)
        await SleepPlanModeSync.apply(change, sync: sync, now: now)?.value
        XCTAssertEqual(told.value, 1)
        XCTAssertEqual(sync.passes, before + 1)
        XCTAssertEqual(source.mode, .table)

        let table = SleepReminderPlan.make(
            SleepReminderSync.input(in: context, settings: settings, mode: .table, now: now,
                                    calendar: Self.calendar)!) { _ in "" }
        let wanted = SleepReminderPlan.fit(table, room: await sync.room(now: now)).map(\.id)
        XCTAssertFalse(wanted.isEmpty)
        XCTAssertEqual(sleepIDs(), Set(wanted))
    }

    private func waitForPasses(_ sync: SleepReminderSync, atLeast count: Int) async throws {
        for _ in 0 ..< 60 where sync.passes < count {
            try await Task.sleep(for: .milliseconds(50))
        }
        XCTAssertGreaterThanOrEqual(sync.passes, count)
    }

    // MARK: Budget and other kinds

    func testWithFortyMedicationsPendingEveryMedicationAndTheBedtimeStay() async {
        let medications = (0 ..< 40).map { _ in MedicationReminderPlan.identifierPrefix + UUID().uuidString }
        center.seed(medications + NotificationManager.reservedIdentifiers)
        settings.setOwnReminders((0 ..< 3).map { .init(text: "own \($0)", minutes: 600 + $0) })
        let sync = makeSync()

        await sync.rebuild(now: moment(0, 480)).value

        XCTAssertLessThanOrEqual(center.ids.count, SleepReminderSync.pendingLimit)
        XCTAssertTrue(center.ids.isSuperset(of: medications))
        XCTAssertTrue(center.ids.isSuperset(of: NotificationManager.reservedIdentifiers))
        XCTAssertTrue(center.ids.contains("bb.sleep.plan.today.bedtime"))
        XCTAssertEqual(sleepIDs().filter { $0.hasPrefix(SleepReminderPlan.ownPrefix) }.count, 3)
    }

    func testWhenTheRoomIsShortTomorrowGoesFirstAndTodaysBedtimeStays() async {
        // 50 medications: 4 places are left for sleep.
        let medications = (0 ..< 50).map { _ in MedicationReminderPlan.identifierPrefix + UUID().uuidString }
        center.seed(medications + NotificationManager.reservedIdentifiers)
        let sync = makeSync()

        await sync.rebuild(now: moment(0, 480)).value

        XCTAssertEqual(center.ids.count, SleepReminderSync.pendingLimit)
        XCTAssertTrue(center.ids.isSuperset(of: medications))
        XCTAssertTrue(center.ids.contains("bb.sleep.plan.today.bedtime"))
        XCTAssertFalse(sleepIDs().contains { $0.hasPrefix("bb.sleep.plan.tomorrow.") })
    }

    /// An update straight from 1.4.0 can leave both of its sleep requests
    /// pending: the wake window, and "Still sleeping?" on 1.4.0's timing. The
    /// first pass leaves neither; no sleep is running, so the plan wants no
    /// "Still sleeping?" either.
    func testAnUpdateFrom140KeepsNoneOfItsSleepRequestsAndLeavesOtherKindsAlone() async {
        center.seed(["bb.sleep.wake_window", "bb.sleep.active", "bb.feeding.reminder", "bb.med.x",
                     "bb.sleep.plan.today.nap.7"])
        let sync = makeSync()
        await assertPendingIsThePlan(sync, at: 480)
        XCTAssertFalse(center.ids.contains("bb.sleep.wake_window"))
        XCTAssertFalse(center.ids.contains("bb.sleep.active"))
        XCTAssertFalse(center.ids.contains("bb.sleep.plan.today.nap.7"), "a stale plan id goes")
        XCTAssertTrue(center.ids.isSuperset(of: ["bb.feeding.reminder", "bb.med.x"]))
    }

    // MARK: Time passing

    /// Yesterday's naps were five minutes each and none is logged today
    /// since the 07:00 wake: the day is read as abandoned after a while, and
    /// its plain plan ends at the carry-over's earlier bedtime. The pass waits
    /// for that moment, the first time alone moves the plan.
    func testAPassWaitsForThePlansNextChange() async throws {
        for entry in try context.fetch(FetchDescriptor<SleepEntry>())
        where entry.type == .nap && entry.startTime >= moment(-1, 0) && entry.startTime < moment(0, 0) {
            entry.endTime = entry.startTime.addingTimeInterval(300)
        }
        try context.save()
        let sync = makeSync()
        let now = moment(0, 480)
        await sync.rebuild(now: now).value
        let input = try XCTUnwrap(SleepReminderSync.input(in: context, settings: settings, now: now,
                                                          calendar: Self.calendar))
        let next = try XCTUnwrap(sync.nextChange)
        XCTAssertEqual(next, SleepReminderPlan.nextChange(input))
        XCTAssertGreaterThan(next, now)
    }

    /// Refused: no sleep request is left to fail, other kinds stay, and no
    /// pass waits for the plan to change.
    func testWithNotificationsRefusedNoSleepRequestStaysPending() async {
        center.seed(["bb.sleep.plan.today.bedtime", "bb.sleep.plan.today.nap.0", "bb.sleep.active",
                     "bb.feeding.reminder", "bb.med.x"])
        let sync = makeSync(permission: .denied)
        await sync.rebuild(now: moment(0, 480)).value
        XCTAssertEqual(sleepIDs(), [])
        XCTAssertTrue(center.ids.isSuperset(of: ["bb.feeding.reminder", "bb.med.x"]))
        XCTAssertNil(sync.nextChange)

        let allowed = makeSync()
        await allowed.rebuild(now: moment(0, 480)).value
        XCTAssertTrue(center.ids.contains("bb.sleep.plan.today.bedtime"), "an allow plans them again")
    }

    // MARK: Requests

    func testARequestCarriesTheWordsTheClockTimeAndTheInterruptionLevel() async throws {
        log(.nap, from: moment(0, 570), to: nil)
        try context.save()
        let sync = makeSync()
        await sync.rebuild(now: moment(0, 600)).value

        let active = try XCTUnwrap(center.requests["bb.sleep.active"])
        XCTAssertEqual(active.content.interruptionLevel, .timeSensitive)
        XCTAssertEqual(active.content.title, "notification.sleep_active_title".l)
        let interval = try XCTUnwrap(active.trigger as? UNTimeIntervalNotificationTrigger)
        let fire = try XCTUnwrap(sync.wanted(now: moment(0, 600)).first { $0.id == "bb.sleep.active" }?.fireDate)
        XCTAssertEqual(interval.timeInterval, fire.timeIntervalSince(moment(0, 600)), accuracy: 1)

        for entry in try context.fetch(FetchDescriptor<SleepEntry>()) where entry.endTime == nil {
            entry.endTime = moment(0, 640)
        }
        try context.save()
        await sync.rebuild(now: moment(0, 641)).value
        let bedtime = try XCTUnwrap(center.requests["bb.sleep.plan.today.bedtime"])
        XCTAssertEqual(bedtime.content.interruptionLevel, .active)
        let calendar = try XCTUnwrap(bedtime.trigger as? UNCalendarNotificationTrigger)
        XCTAssertFalse(calendar.repeats)
        XCTAssertNotNil(calendar.dateComponents.day, "a one-shot clock time names its day")
    }

    func testAnOwnReminderRepeatsDailyInTheParentsWords() async throws {
        let own = SleepPlanDeviceSettings.OwnReminder(text: "Vitamin D", minutes: 610)
        settings.setOwnReminders([own])
        let sync = makeSync()
        await sync.rebuild(now: moment(0, 480)).value

        let request = try XCTUnwrap(center.requests["bb.sleep.own.\(own.id.uuidString)"])
        XCTAssertEqual(request.content.title, "Vitamin D")
        let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
        XCTAssertTrue(trigger.repeats)
        XCTAssertEqual(trigger.dateComponents.hour, 10)
        XCTAssertEqual(trigger.dateComponents.minute, 10)
        XCTAssertNil(trigger.dateComponents.day)
    }
}
