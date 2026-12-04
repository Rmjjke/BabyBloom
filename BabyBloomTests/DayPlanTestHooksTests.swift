import XCTest
import SwiftData
@testable import BabyBloom

/// The switch, the clock and the levers the day plan is checked with.
final class DayPlanTestHooksTests: XCTestCase {

    private var suite: UserDefaults!
    private var suiteName = ""

    override func setUp() {
        super.setUp()
        suiteName = "DayPlanTestHooksTests.\(UUID().uuidString)"
        suite = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        suite.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    // MARK: The flag

    /// The release ships the day plan; only the simulator lever turns it off.
    func testTheFlagIsCompiledOn() {
        XCTAssertTrue(DayPlanFlag.compiledDefault)
        XCTAssertTrue(DayPlanFlag.isOn, "the test host launches without -BBDayPlan")
    }

    func testTheLaunchArgumentReadsOnAndOffInAnySpelling() {
        XCTAssertEqual(DayPlanFlag.resolve(argument: nil), true)
        XCTAssertEqual(DayPlanFlag.resolve(argument: nil, default: false), false)
        for on in ["on", "ON", "true", "yes", "1"] { XCTAssertEqual(DayPlanFlag.resolve(argument: on), true, on) }
        for off in ["off", "Off", "false", "no", "0"] { XCTAssertEqual(DayPlanFlag.resolve(argument: off), false, off) }
        // A typo is not "off": the launch traps instead of running the wrong app.
        XCTAssertNil(DayPlanFlag.resolve(argument: "onn"))
    }

    /// The widget reads the copy; before the app's first launch there is none.
    func testTheWidgetReadsTheMirroredFlag() {
        XCTAssertEqual(DayPlanFlag.read(from: suite), DayPlanFlag.compiledDefault)
        suite.set(false, forKey: DayPlanFlag.mirrorKey)
        XCTAssertFalse(DayPlanFlag.read(from: suite))
        DayPlanFlag.mirror(into: suite)
        XCTAssertEqual(suite.object(forKey: DayPlanFlag.mirrorKey) as? Bool, true,
                       "the launch's value replaces a previous launch's")
    }

    // MARK: The clock

    func testTheClockParsesAnOffsetOrLocalTime() throws {
        let utc = try XCTUnwrap(AppClock.parse("2026-10-26T09:00:00Z"))
        XCTAssertEqual(utc.timeIntervalSince1970, 1_793_005_200)
        let madrid = try XCTUnwrap(TimeZone(identifier: "Europe/Madrid"))
        let local = try XCTUnwrap(AppClock.parse("2026-10-26T09:00:00", timeZone: madrid))
        XCTAssertEqual(local.timeIntervalSince(utc), -3600, "09:00 in Madrid is 08:00 UTC after the clocks went back")
        XCTAssertNil(AppClock.parse("26.10.2026 09:00"))
    }

    func testAnUnpinnedClockRunsAndTicks() {
        XCTAssertFalse(AppClock.isPinned)
        let tick = Date(timeIntervalSince1970: 1_000)
        XCTAssertEqual(AppClock.ticking(tick), tick)
        XCTAssertLessThan(abs(AppClock.now.timeIntervalSinceNow), 1)
    }

    /// A pin the previous launch left must not hold the widget's clock.
    func testAnUnpinnedLaunchClearsTheWidgetsCopy() {
        suite.set("2026-10-26T09:00:00", forKey: AppClock.mirrorKey)
        AppClock.mirrorPin(into: suite)
        XCTAssertNil(suite.string(forKey: AppClock.mirrorKey))
    }

    /// The sleep path reads the clock a check can pin. A record's own
    /// `createdAt` stamp and SwiftData's attribute defaults are writes, not
    /// readings, and stay on the real clock.
    func testNoSleepPathFileReadsTheRealClock() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let files = [
            "BabyBloom/Core/Models/SleepEntry.swift",
            "BabyBloom/Services/TimerActions.swift",
            "BabyBloom/Features/Sleep/SleepView.swift",
            "BabyBloom/DesignSystem/Components/BBElapsedTimer.swift",
            "BabyBloom/Core/History/HistoryWindow.swift",
            "BabyBloom/Core/SleepSchedule/SleepSchedule.swift",
            "BabyBloom/Core/SleepSchedule/SleepScheduleEdit.swift",
            "BabyBloom/Core/SleepSchedule/SleepPlanDeviceSettings.swift",
            "BabyBloom/Core/Formatting/SleepPlanText.swift",
            "BabyBloom/Features/Profile/SleepScheduleView.swift",
            "BabyBloom/Core/Models/SeedScenario+DayPlan.swift",
            "BabyBloom/Features/Widget/WidgetViews.swift",
            "BabyBloom/DesignSystem/Components/BBCharts.swift",
            "BabyBloom/Core/SleepDay/SleepDay.swift",
            "BabyBloom/Core/SleepDay/SleepDay+PeriodSummary.swift",
            "BabyBloom/Core/SleepPlan/SleepUsualTable.swift",
            "BabyBloom/Core/SleepPlan/SleepBasePlan.swift",
            "BabyBloom/Core/SleepPlan/SleepScheduleFit.swift",
            "BabyBloom/Core/SleepPlan/SleepPlanReading.swift",
            "BabyBloom/Core/SleepPlan/SleepPlanReading+Questions.swift",
            "BabyBloom/Core/SleepPlan/SleepContinue.swift",
            "BabyBloom/Core/SleepRecords/SleepEarlier.swift",
            "BabyBloom/Core/SleepRecords/SleepWallTime.swift",
            "BabyBloom/Core/SleepRecords/SleepFormTimes.swift",
            "BabyBloom/Core/SleepRecords/SleepRecordCheck.swift",
            "BabyBloom/Core/SleepSchedule/SleepPlanDeviceSettings+Card.swift",
            "BabyBloom/Core/SleepSchedule/SleepPlanDeviceSettings+Timer.swift",
            "BabyBloom/Services/SleepScheduleStore.swift",
            "BabyBloom/Features/Dashboard/HomeSleepModel.swift",
            "BabyBloom/Features/Dashboard/HomeSleepSection.swift",
            "BabyBloom/Features/Dashboard/HomeSleepScreen.swift",
            "BabyBloom/Features/Dashboard/SleepCardContent.swift",
            "BabyBloom/Features/Dashboard/SleepNoticeContent.swift",
            "BabyBloom/Features/Dashboard/BBNextSleepCard.swift",
            "BabyBloom/Features/Dashboard/BBNoticeCard.swift",
            "BabyBloom/Features/Sleep/BBSleepQuestionSheet.swift",
            "BabyBloom/Features/Sleep/SleepQuestionSession.swift",
            "BabyBloom/Features/Sleep/SleepLogCard.swift",
            "BabyBloom/Features/Sleep/SleepLogModel.swift",
            "BabyBloom/Features/Sleep/SleepLogTimeSheet.swift",
            "BabyBloom/Features/Sleep/SleepTimeField.swift",
            "BabyBloom/Features/Sleep/SleepRecordDeleter.swift",
            "BabyBloom/Features/Sleep/SleepRecordMessage.swift",
            "BabyBloom/Features/Sleep/SleepRecordRow.swift",
        ]
        // Whole words only: `startDate()` is a call of our own, not a reading.
        let reading = try Regex(#"\b(Date\(\)|Date\.now\b|isDateInToday\b|isDateInYesterday\b)"#)
        for file in files {
            let text = try String(contentsOf: root.appending(path: file), encoding: .utf8)
            let offenders = text.split(separator: "\n", omittingEmptySubsequences: false).enumerated().filter { _, line in
                let code = line.trimmingCharacters(in: .whitespaces)
                return code.contains(reading) && !code.hasPrefix("//")
                    && !code.contains(": Date = Date()") && !code.hasPrefix("self.createdAt = Date()")
            }
            XCTAssertTrue(offenders.isEmpty, "\(file) reads the real clock on lines \(offenders.map { $0.offset + 1 })")
        }
    }

    // MARK: The notification levers

    func testPendingRequestsAreCountedByFamily() {
        XCTAssertEqual(PendingNotificationKind.of("bb.sleep.wake_window"), .sleep)
        XCTAssertEqual(PendingNotificationKind.of(MedicationReminderPlan.identifier(for: UUID())), .medication)
        XCTAssertEqual(PendingNotificationKind.of("bb.weekly.summary"), .other)
        let ids = ["bb.sleep.active", "bb.med.A", "bb.med.B", "bb.diaper"]
        XCTAssertEqual(PendingNotificationKind.summary(of: ids), "total 4 (sleep 1, medication 2, other 1)")
        XCTAssertEqual(PendingNotificationKind.summary(of: []), "total 0 (sleep 0, medication 0, other 0)")
    }

    func testTheFireLeverMovesOnlySleepRequests() {
        XCTAssertEqual(SleepReminderFireLever.delay(for: "bb.sleep.active", requested: 5400, lever: 10), 10)
        XCTAssertEqual(SleepReminderFireLever.delay(for: "bb.med.A", requested: 5400, lever: 10), 5400)
        XCTAssertEqual(SleepReminderFireLever.delay(for: "bb.sleep.active", requested: 5400, lever: 0), 5400)
        XCTAssertEqual(SleepReminderFireLever.lever, 0, "the test host launches without the lever")
    }
}

#if targetEnvironment(simulator)
/// The day-plan seeds: records on clock times of the day of `now`, never one
/// in the future, the running one left open.
@MainActor
final class DayPlanSeedTests: XCTestCase {

    private func seeded(_ scenario: SeedScenario, at time: String) throws -> (Baby, [SleepEntry], Date) {
        let now = try XCTUnwrap(AppClock.parse(time))
        let container = try ModelContainer(
            for: AppSchema.schema,
            configurations: [ModelConfiguration(schema: AppSchema.schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)])
        let context = container.mainContext
        scenario.seedDayPlan(into: context, now: now)
        let baby = try XCTUnwrap(context.fetch(FetchDescriptor<Baby>()).first)
        let sleeps = try context.fetch(FetchDescriptor<SleepEntry>(sortBy: [SortDescriptor(\.startTime)]))
        containers.append(container)
        return (baby, sleeps, now)
    }

    /// The models read their values through their container; it lives as
    /// long as the test.
    private var containers: [ModelContainer] = []

    private func clock(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.day, .hour, .minute], from: date)
        return String(format: "%02d %02d:%02d", parts.day ?? 0, parts.hour ?? 0, parts.minute ?? 0)
    }

    /// The plan's own seeds, wired into the launch argument's dispatch.
    func testEveryDayPlanScenarioIsALaunchName() {
        XCTAssertEqual(SeedScenario.dayPlanScenarios.count, 42)
        for scenario in SeedScenario.dayPlanScenarios {
            XCTAssertEqual(SeedScenario(rawValue: scenario.rawValue), scenario)
        }
    }

    /// Every hour of the day, at :35 so a nap or a night is mid-way.
    func testNoSeedWritesAFutureRecord() throws {
        let times = (0..<24).map { String(format: "2026-11-30T%02d:35:00", $0) }
        for scenario in SeedScenario.dayPlanScenarios where scenario != .remindersFull {
            for time in times {
                let (baby, sleeps, now) = try seeded(scenario, at: time)
                XCTAssertLessThanOrEqual(baby.createdAt, now, "\(scenario) @ \(time)")
                for sleep in sleeps {
                    XCTAssertLessThanOrEqual(sleep.startTime, now, "\(scenario) @ \(time)")
                    XCTAssertLessThanOrEqual(sleep.endTime ?? now, now, "\(scenario) @ \(time)")
                    XCTAssertLessThanOrEqual(sleep.startTime, sleep.endTime ?? now, "\(scenario) @ \(time)")
                    XCTAssertLessThanOrEqual(sleep.createdAt, now, "\(scenario) @ \(time)")
                }
                XCTAssertLessThanOrEqual(sleeps.filter { $0.endTime == nil }.count,
                                         scenario == .twoTimers ? 2 : 1, "\(scenario) @ \(time)")
                // 42 seeds a day of hours: free each store before the next.
                containers.removeAll()
            }
        }
    }

    /// One seed serves the morning, the noon and the evening of its day.
    func testTheUsualDayFollowsTheClock() throws {
        let (_, morning, _) = try seeded(.dayOnPlan, at: "2026-11-30T08:00:00")
        XCTAssertEqual(morning.last.map { clock($0.endTime!) }, "30 07:00", "the night ends at 07:00")
        XCTAssertEqual(morning.last?.type, .night)

        let (_, noon, _) = try seeded(.dayOnPlan, at: "2026-11-30T10:00:00")
        let running = try XCTUnwrap(noon.last)
        XCTAssertNil(running.endTime, "the 09:30 nap is still running at 10:00")
        XCTAssertEqual(clock(running.startTime), "30 09:30")

        let (_, evening, _) = try seeded(.dayOnPlan, at: "2026-11-30T18:00:00")
        let today = evening.filter { Calendar.current.isDate($0.startTime, inSameDayAs: evening.last!.startTime) }
        XCTAssertEqual(today.map { clock($0.startTime) }, ["30 09:30", "30 13:00", "30 16:45"])
        XCTAssertTrue(today.allSatisfy { $0.endTime != nil })
    }

    func testABrokenNightKeepsItsPiecesAndTheMorningEdge() throws {
        let (_, sleeps, _) = try seeded(.nightBroken3TopUp0700, at: "2026-11-30T08:00:00")
        XCTAssertEqual(sleeps.suffix(4).map { clock($0.startTime) }, ["29 19:30", "29 23:20", "30 03:30", "30 06:15"])
        XCTAssertTrue(sleeps.suffix(4).allSatisfy { $0.type == .night })

        let (_, before, _) = try seeded(.nightBroken3At0559, at: "2026-11-30T08:00:00")
        let (_, after, _) = try seeded(.nightBroken3At0601, at: "2026-11-30T08:00:00")
        XCTAssertEqual(before.last.map { clock($0.startTime) }, "30 05:59")
        XCTAssertEqual(after.last.map { clock($0.startTime) }, "30 06:01")
    }

    /// The day before each new age; a relaunch a day later is the day of it.
    func testTheAgeSeedsStandOnTheEveOfTheNewAge() throws {
        let cases: [(SeedScenario, Int)] = [(.age3m, 3), (.age4m, 4), (.age6m, 6), (.age12m, 12), (.age18m, 18), (.age24m, 24)]
        for (scenario, months) in cases {
            let (baby, _, now) = try seeded(scenario, at: "2026-11-30T11:00:00")
            let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: now)!
            XCTAssertEqual(Baby.months(from: baby.birthDate, to: now), months - 1, "\(scenario)")
            XCTAssertEqual(Baby.months(from: baby.birthDate, to: tomorrow), months, "\(scenario)")
        }
        let (old, _, now) = try seeded(.age37m, at: "2026-11-30T11:00:00")
        XCTAssertEqual(Baby.months(from: old.birthDate, to: now), 37)
    }

    /// Two pieces overlapping now: the earlier one ends when the later starts
    /// running, as the app's one timer would have it.
    func testOverlappingPiecesLeaveOneRunningSleep() throws {
        let (_, sleeps, now) = try seeded(.overlap, at: "2026-11-30T10:35:00")
        let open = sleeps.filter { $0.endTime == nil }
        XCTAssertEqual(open.map { clock($0.startTime) }, ["30 10:30"])
        XCTAssertEqual(sleeps.first { clock($0.startTime) == "30 09:30" }?.endTime, now)
    }

    func testTwoTimersStayRunning() throws {
        let (_, sleeps, _) = try seeded(.twoTimers, at: "2026-11-30T10:20:00")
        let open = sleeps.filter { $0.endTime == nil }
        XCTAssertEqual(open.map { clock($0.startTime) }, ["30 09:30", "30 09:50"])
    }

    /// A month birthday that a short month cannot hold has no eve.
    func testTheEveOfANewAgeExistsOnlyWhereTheCalendarHasOne() throws {
        let shortMonth = try XCTUnwrap(AppClock.parse("2026-05-30T11:00:00"))
        XCTAssertNil(SeedScenario.eveBirthDate(ageMonths: 3, today: shortMonth))
        let usual = try XCTUnwrap(AppClock.parse("2026-11-30T11:00:00"))
        let birth = try XCTUnwrap(SeedScenario.eveBirthDate(ageMonths: 3, today: usual))
        XCTAssertEqual(Baby.months(from: birth, to: usual), 2)
        XCTAssertEqual(Baby.months(from: birth, to: usual.addingTimeInterval(86_400)), 3)
    }

    func testTheFirstDayAndTheOwnSchedule() throws {
        let (first, firstSleeps, now) = try seeded(.firstDay, at: "2026-11-30T11:00:00")
        XCTAssertTrue(firstSleeps.isEmpty)
        XCTAssertTrue(Calendar.current.isDate(first.createdAt, inSameDayAs: now))

        let (unfittable, _, unfittableNow) = try seeded(.scheduleUnfittable, at: "2026-11-30T11:00:00")
        XCTAssertEqual(unfittable.sleepWakeMinutes, 420)
        XCTAssertEqual(unfittable.sleepBedtimeMinutes, 1380)
        // The seed exists for the misfit: the day too long, a bedtime that fixes it.
        let row = SleepUsualTable.row(birthDate: unfittable.birthDate, gestationalWeeks: unfittable.gestationalWeeks,
                                      now: unfittableNow)
        let misfit = try XCTUnwrap(SleepScheduleFit.check(row: row, wakeMinutes: 420, bedtimeMinutes: 1380))
        XCTAssertEqual(misfit.direction, .dayTooLong)
        XCTAssertEqual(misfit.fixBedtimeMinutes, 1335)
        let (usual, _, _) = try seeded(.dayOnPlan, at: "2026-11-30T11:00:00")
        // Stored, so the table's defaults cannot move the nights the seed laid out.
        XCTAssertEqual(usual.sleepWakeMinutes, 420)
        XCTAssertEqual(usual.sleepBedtimeMinutes, 1170)

        // 1.4.0 stored no schedule, so an updated profile has none.
        let (updated, _, _) = try seeded(.updatedFromPrevious, at: "2026-11-30T11:00:00")
        XCTAssertNil(updated.sleepWakeMinutes)
        XCTAssertNil(updated.sleepBedtimeMinutes)
    }

    /// Clock times sit on each day's own calendar: on the morning the clocks
    /// go back the night still ends at 07:00, not at 06:00.
    func testADayTheClocksChangeKeepsItsClockTimes() throws {
        let saved = NSTimeZone.default
        defer { NSTimeZone.default = saved }
        NSTimeZone.default = try XCTUnwrap(TimeZone(identifier: "Europe/Madrid"))
        let (_, sleeps, _) = try seeded(.dayOnPlan, at: "2026-10-25T12:00:00")
        let night = try XCTUnwrap(sleeps.last { $0.type == .night })
        XCTAssertEqual(clock(night.startTime), "24 19:30")
        XCTAssertEqual(clock(night.endTime!), "25 07:00")
        XCTAssertEqual(night.endTime!.timeIntervalSince(night.startTime), 12.5 * 3600, "the extra hour is in the night")
    }
}
#endif
