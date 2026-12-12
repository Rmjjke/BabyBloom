import XCTest
import CoreData
import SwiftData
@testable import BabyBloom

/// The baby's sleep schedule: four optional fields on the profile, the age's
/// default for each one left unset, and the plan's device settings beside
/// the store.
final class SleepScheduleModelTests: XCTestCase {

    private let scheduleFields = ["sleepWakeMinutes", "sleepBedtimeMinutes", "sleepNapCountManual", "sleepHintsOn",
                                  "sleepFixedNapTimes"]

    // MARK: The model

    /// Optional, so a profile saved before them opens; never unique, so the
    /// store stays mirrorable.
    func testTheScheduleFieldsAreOptionalAndNotUnique() throws {
        let baby = try XCTUnwrap(AppSchema.schema.entities.first { $0.name == "Baby" })
        for name in scheduleFields {
            let attribute = try XCTUnwrap(baby.attributes.first { $0.name == name }, name)
            XCTAssertTrue(attribute.isOptional, name)
            XCTAssertFalse(attribute.isUnique, name)
        }
    }

    // MARK: The defaults

    /// The usual-sleep table's defaults: 22:30 at birth, earlier by the month,
    /// 07:15 / 20:00 at 36 months and held past it.
    func testUnsetFieldsReadTheAgesDefault() {
        let expected: [(Int, Int, Int)] = [(0, 420, 1350), (3, 420, 1260), (4, 420, 1245), (12, 420, 1185),
                                           (35, 435, 1200), (36, 435, 1200), (48, 435, 1200)]
        for (months, wake, bedtime) in expected {
            let schedule = SleepSchedule.resolve(wakeMinutes: nil, bedtimeMinutes: nil, napCountManual: nil,
                                                 hintsOn: nil, correctedAgeMonths: months)
            XCTAssertEqual(schedule.wakeMinutes, wake, "\(months) months")
            XCTAssertEqual(schedule.bedtimeMinutes, bedtime, "\(months) months")
            XCTAssertNil(schedule.napCount, "Auto")
            XCTAssertTrue(schedule.hintsOn)
            XCTAssertFalse(schedule.wakeIsSet || schedule.bedtimeIsSet)
        }
    }

    func testTheParentsValuesWin() {
        let schedule = SleepSchedule.resolve(wakeMinutes: 390, bedtimeMinutes: 1230, napCountManual: 2,
                                             hintsOn: false, correctedAgeMonths: 6)
        XCTAssertEqual(schedule, SleepSchedule(wakeMinutes: 390, bedtimeMinutes: 1230, napCount: 2, hintsOn: false,
                                               wakeIsSet: true, bedtimeIsSet: true))
        let half = SleepSchedule.resolve(wakeMinutes: nil, bedtimeMinutes: 1230, napCountManual: nil,
                                         hintsOn: nil, correctedAgeMonths: 6)
        XCTAssertEqual(half.wakeMinutes, 420)
        XCTAssertFalse(half.wakeIsSet)
        XCTAssertTrue(half.bedtimeIsSet)
    }

    /// Beside a set time the other default moves by the least that keeps the
    /// pair inside the limits, and stays a default.
    func testADefaultMovesToStayInsideTheLimits() {
        func resolve(wake: Int?, bedtime: Int?, months: Int) -> SleepSchedule {
            SleepSchedule.resolve(wakeMinutes: wake, bedtimeMinutes: bedtime, napCountManual: nil,
                                  hintsOn: nil, correctedAgeMonths: months)
        }
        for months in [0, 1] {
            let early = resolve(wake: 300, bedtime: nil, months: months)
            XCTAssertEqual(early.bedtimeMinutes, 1320, "22:30 would leave a night of 6 h 30 min")
            XCTAssertTrue(early.wakeIsSet)
            XCTAssertFalse(early.bedtimeIsSet)
        }
        let late = resolve(wake: nil, bedtime: 1020, months: 36)
        XCTAssertEqual(late.wakeMinutes, 420, "7:15 would leave a night of 14 h 15 min")
        XCTAssertFalse(late.wakeIsSet)
        XCTAssertTrue(late.bedtimeIsSet)

        for months in 0...48 {
            for wake in SleepScheduleLimits.wake {
                let schedule = resolve(wake: wake, bedtime: nil, months: months)
                XCTAssertTrue(SleepScheduleLimits.contains(wakeMinutes: wake, bedtimeMinutes: schedule.bedtimeMinutes),
                              "\(months) months, wake \(wake)")
            }
            for bedtime in SleepScheduleLimits.earliestBedtime...SleepScheduleLimits.latestBedtime {
                let schedule = resolve(wake: nil, bedtime: bedtime, months: months)
                XCTAssertTrue(SleepScheduleLimits.contains(wakeMinutes: schedule.wakeMinutes, bedtimeMinutes: bedtime),
                              "\(months) months, bedtime \(bedtime)")
            }
        }
        // A pair the parent set stays, inside the limits or not.
        let both = resolve(wake: 570, bedtime: 1110, months: 36)
        XCTAssertEqual([both.wakeMinutes, both.bedtimeMinutes], [570, 1110])
    }

    func testAStoredZeroReadsAsAutoBeforeNoNapsIsOffered() {
        func napCount(months: Int) -> Int? {
            SleepSchedule.resolve(wakeMinutes: nil, bedtimeMinutes: nil, napCountManual: 0,
                                  hintsOn: nil, correctedAgeMonths: months).napCount
        }
        XCTAssertNil(napCount(months: 0))
        XCTAssertNil(napCount(months: 11))
        XCTAssertEqual(napCount(months: 12), 0)
        XCTAssertEqual(napCount(months: 48), 0)
    }

    /// The default reads the corrected age: a baby born twelve weeks early at
    /// four months is about one month old for the plan.
    func testTheDefaultFollowsTheCorrectedAge() throws {
        let birth = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: -130, to: AppClock.now))
        let term = Baby(name: "Mia", birthDate: birth, gender: .female, feedingType: .breast)
        let preterm = Baby(name: "Lea", birthDate: birth, gender: .female, feedingType: .breast)
        preterm.gestationalWeeks = 28
        XCTAssertEqual(term.sleepSchedule.bedtimeMinutes, 1245, "4 months: 20:45")
        XCTAssertEqual(preterm.sleepSchedule.bedtimeMinutes, 1350, "1 month: 22:30")
    }

    // MARK: A store from before the schedule

    /// A store written with the profile as 1.4.0 had it (no schedule fields)
    /// opens with the current model: the data stays and the baby reads the
    /// default schedule for its age with no step by the parent.
    @MainActor
    func testAStoreFromBeforeTheScheduleOpensWithItsData() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "schedule-shape-\(UUID().uuidString).store")
        defer {
            for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: url.path + suffix) }
        }
        let birth = try XCTUnwrap(Calendar.current.date(byAdding: .month, value: -6, to: AppClock.now))
        try writeEarlierStore(at: url, birthDate: birth)

        let configuration = ModelConfiguration(schema: AppSchema.schema, url: url, cloudKitDatabase: .none)
        let container = try ModelContainer(for: AppSchema.schema, configurations: [configuration])
        let baby = try XCTUnwrap(container.mainContext.fetch(FetchDescriptor<Baby>()).first)
        XCTAssertEqual(baby.name, "Mia")
        XCTAssertEqual(baby.sleepEntries?.count, 1)
        XCTAssertNil(baby.sleepWakeMinutes)
        XCTAssertNil(baby.sleepBedtimeMinutes)
        XCTAssertNil(baby.sleepNapCountManual)
        XCTAssertNil(baby.sleepHintsOn)
        XCTAssertNil(baby.sleepFixedNapTimes)
        XCTAssertEqual(baby.sleepSchedule.wakeMinutes, 420)
        XCTAssertEqual(baby.sleepSchedule.bedtimeMinutes, 1215, "6 months: 20:15")
    }

    /// A store as 1.5.0 wrote it (the schedule, no fixed nap times) opens with
    /// the parent's schedule kept and no time fixed.
    @MainActor
    func testAStoreFromBeforeTheFixedNapTimesOpensWithNoneFixed() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "nap-times-shape-\(UUID().uuidString).store")
        defer {
            for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: url.path + suffix) }
        }
        let birth = try XCTUnwrap(Calendar.current.date(byAdding: .month, value: -6, to: AppClock.now))
        try writeEarlierStore(at: url, birthDate: birth, without: ["sleepFixedNapTimes"],
                              values: ["sleepWakeMinutes": 400, "sleepNapCountManual": 3])

        let configuration = ModelConfiguration(schema: AppSchema.schema, url: url, cloudKitDatabase: .none)
        let container = try ModelContainer(for: AppSchema.schema, configurations: [configuration])
        let baby = try XCTUnwrap(container.mainContext.fetch(FetchDescriptor<Baby>()).first)
        XCTAssertEqual(baby.sleepWakeMinutes, 400)
        XCTAssertEqual(baby.sleepNapCountManual, 3)
        XCTAssertNil(baby.sleepFixedNapTimes)
        XCTAssertFalse(baby.sleepSchedule.hasFixedTimes)
        XCTAssertEqual(baby.sleepSchedule.fixedNapTimes, [])
        XCTAssertEqual(baby.sleepSchedule.napCount, 3)
    }

    /// The current model with `without` taken off the profile (by default
    /// every schedule field, as 1.4.0 stored it), written through Core Data
    /// the way SwiftData does.
    private func writeEarlierStore(at url: URL, birthDate: Date, without fields: [String]? = nil,
                                   values: [String: Any] = [:]) throws {
        let fields = fields ?? scheduleFields
        let current = try XCTUnwrap(NSManagedObjectModel.makeManagedObjectModel(for: AppSchema.models))
        let earlier = try XCTUnwrap(current.copy() as? NSManagedObjectModel)
        let baby = try XCTUnwrap(earlier.entitiesByName["Baby"])
        baby.properties = baby.properties.filter { !fields.contains($0.name) }
        XCTAssertEqual(baby.attributesByName.keys.filter { fields.contains($0) }, [])

        let coordinator = NSPersistentStoreCoordinator(managedObjectModel: earlier)
        let store = try coordinator.addPersistentStore(type: .sqlite, at: url)
        let context = NSManagedObjectContext(.mainQueue)
        context.persistentStoreCoordinator = coordinator
        let profile = NSEntityDescription.insertNewObject(forEntityName: "Baby", into: context)
        profile.setValue(UUID(), forKey: "id")
        profile.setValue("Mia", forKey: "name")
        profile.setValue(birthDate, forKey: "birthDate")
        for (key, value) in values { profile.setValue(value, forKey: key) }
        let sleep = NSEntityDescription.insertNewObject(forEntityName: "SleepEntry", into: context)
        sleep.setValue(UUID(), forKey: "id")
        sleep.setValue(birthDate.addingTimeInterval(86_400), forKey: "startTime")
        sleep.setValue(birthDate.addingTimeInterval(86_400 + 3_600), forKey: "endTime")
        sleep.setValue(profile, forKey: "baby")
        try context.save()
        try coordinator.remove(store)
    }

    // MARK: The device settings

    func testThePlansSettingsLiveOnTheDevice() throws {
        let name = "SleepScheduleModelTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = SleepPlanDeviceSettings(defaults: defaults)

        XCTAssertEqual(settings.reminder(.beforeNap), .init(isOn: true, leadMinutes: 20))
        XCTAssertEqual(settings.reminder(.beforeBedtime), .init(isOn: true, leadMinutes: 20))
        XCTAssertEqual(settings.reminder(.beforeWake), .init(isOn: false, leadMinutes: 5))
        settings.setReminder(.beforeWake, .init(isOn: true, leadMinutes: 10))
        XCTAssertEqual(SleepPlanDeviceSettings(defaults: defaults).reminder(.beforeWake), .init(isOn: true, leadMinutes: 10))

        let five = (0..<5).map { SleepPlanDeviceSettings.OwnReminder(text: "Reminder \($0)", minutes: 480 + $0 * 60) }
        XCTAssertTrue(settings.setOwnReminders(five))
        XCTAssertFalse(settings.setOwnReminders(five + [.init(text: "Reminder 5", minutes: 1200)]), "a sixth is refused")
        XCTAssertEqual(settings.ownReminders, five)

        let today = AppClock.now
        let tomorrow = try XCTUnwrap(Calendar.current.date(byAdding: .day, value: 1, to: today))
        settings.dismissUntilTomorrow("napShort", day: today)
        XCTAssertTrue(settings.isDismissed("napShort", on: today))
        XCTAssertFalse(settings.isDismissed("napShort", on: tomorrow))
        settings.hide("lateBedtime")
        XCTAssertTrue(settings.isDismissed("lateBedtime", on: tomorrow))
        settings.unhide("lateBedtime")
        XCTAssertFalse(settings.isDismissed("lateBedtime", on: tomorrow))

        XCTAssertFalse(settings.balanceOn, "off until the parent turns it on")
        settings.setBalanceOn(true)
        XCTAssertTrue(SleepPlanDeviceSettings(defaults: defaults).balanceOn)
        settings.setEarlierMinutes([])
        XCTAssertEqual(SleepPlanDeviceSettings(defaults: defaults).earlierMinutes, [])
        settings.setPutDown(SleepPutDown(at: today, lastSleepEnd: nil))
        settings.markScheduleCheckDone()

        // One prefix, so a reset finds every key.
        let keys = defaults.persistentDomain(forName: name)?.keys.map { $0 } ?? []
        XCTAssertFalse(keys.isEmpty)
        XCTAssertTrue(keys.allSatisfy { $0.hasPrefix(SleepPlanDeviceSettings.keyPrefix) }, "\(keys)")
    }

    func testPutDownNowIsReadFromItsMinuteToTheEndOfItsDay() throws {
        let name = "SleepScheduleModelTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let settings = SleepPlanDeviceSettings(defaults: defaults)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "UTC"))
        let day = calendar.startOfDay(for: Date(timeIntervalSince1970: 1_800_000_000))
        func read(_ minutes: Int) -> SleepPutDown? {
            settings.putDown(at: day.addingTimeInterval(Double(minutes * 60)), calendar: calendar)
        }

        XCTAssertNil(read(600))
        let first = SleepPutDown(at: day.addingTimeInterval(600 * 60 + 40),
                                 lastSleepEnd: day.addingTimeInterval(500 * 60 + 20))
        settings.setPutDown(first)
        XCTAssertNil(read(599), "a past time is read as it was")
        XCTAssertEqual(read(600), first, "the tap's own minute, from its first second")
        XCTAssertEqual(read(1439), first)
        XCTAssertNil(read(1440), "the next day")
        let last = SleepPutDown(at: day.addingTimeInterval(630 * 60), lastSleepEnd: nil)
        settings.setPutDown(last)
        XCTAssertEqual(read(700), last, "the last tap")
    }
}
