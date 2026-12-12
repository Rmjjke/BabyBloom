import XCTest
@testable import BabyBloom

/// Which sleep reminders should be pending at a moment, read from today's
/// plan, tomorrow's base plan and this phone's switches. Days are built from
/// records on a fixed UTC calendar.
final class SleepReminderPlanTests: XCTestCase {

    private typealias Plan = SleepReminderPlan
    private typealias Settings = SleepPlanDeviceSettings

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    private static let today = calendar.date(from: DateComponents(year: 2026, month: 6, day: 15))!

    // MARK: Helpers

    private func moment(_ day: Int, _ minutes: Int) -> Date {
        Self.calendar.date(byAdding: .minute, value: day * 1440 + minutes, to: Self.today)!
    }

    private func nap(_ day: Int, _ start: Int, _ end: Int?) -> SleepPiece {
        SleepPiece(start: moment(day, start), end: end.map { moment(day, $0) }, type: .nap)
    }

    private func night(_ day: Int, _ start: Int, _ end: Int?) -> SleepPiece {
        SleepPiece(start: moment(day, start), end: end.map { moment(day, $0) }, type: .night)
    }

    /// Four usual days (naps 09:30, 13:00, 16:45; nights 20:15 to 07:00), the
    /// last night ending this morning at 07:00.
    private func usualDays() -> [SleepPiece] {
        var pieces = [night(-5, 1215, 1860)]
        for day in -4 ... -1 {
            pieces += [nap(day, 570, 645), nap(day, 780, 870), nap(day, 1005, 1035), night(day, 1215, 1860)]
        }
        return pieces
    }

    /// "≈ HH:mm" on the test calendar, as the app's title argument.
    private func approx(_ date: Date) -> String {
        let parts = Self.calendar.dateComponents([.hour, .minute], from: date)
        return String(format: "≈ %02d:%02d", parts.hour!, parts.minute!)
    }

    private func input(_ pieces: [SleepPiece], at minute: Int, month: Int = 6, wake: Int = 420,
                       bedtime: Int = 1215, napCount: Int? = nil,
                       settings: [Settings.ReminderKind: Settings.Reminder] = [:],
                       own: [Settings.OwnReminder] = []) -> Plan.Input {
        let schedule = SleepSchedule(wakeMinutes: wake, bedtimeMinutes: bedtime, napCount: napCount,
                                     hintsOn: true, wakeIsSet: true, bedtimeIsSet: true)
        let row = SleepUsualTable.row(month: month)
        let base = SleepBasePlan.make(row: row, schedule: schedule)
        let now = moment(0, minute)
        let today = SleepToday.read(pieces: pieces, earliest: pieces.min { $0.start < $1.start },
                                    rule: SleepJoinRule(schedule: schedule, correctedAgeMonths: month),
                                    expectedNaps: base.napCount, now: now, calendar: Self.calendar)
        let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: today.facts, now: today.nowMinutes)
        return Plan.Input(today: today, plan: plan, tomorrow: base, row: row, schedule: schedule, fit: nil,
                          settings: settings, own: own, now: now, calendar: Self.calendar)
    }

    private func make(_ input: Plan.Input) -> [Plan.Reminder] {
        Plan.make(input, approx: approx)
    }

    private func ids(_ reminders: [Plan.Reminder]) -> Set<String> {
        Set(reminders.map(\.id))
    }

    private func planIDs(_ reminders: [Plan.Reminder]) -> Set<String> {
        ids(reminders).filter { $0.hasPrefix(Plan.planPrefix) }
    }

    private let wakeOn: [Settings.ReminderKind: Settings.Reminder] = [.beforeWake: .init(isOn: true, leadMinutes: 5)]

    // MARK: Today and tomorrow

    func testWithNothingRunningEachPlannedNapAndBedtimeOfTodayAndTomorrowHasAReminder() {
        let input = input(usualDays(), at: 480)
        let reminders = make(input)

        let todayNaps = input.plan.naps.indices.filter { input.plan.naps[$0].state == .planned }
        XCTAssertFalse(todayNaps.isEmpty, "a 6-month day at 08:00 still has its naps ahead")
        XCTAssertFalse(input.tomorrow.naps.isEmpty)
        var expected: Set<String> = ["bb.sleep.plan.today.bedtime", "bb.sleep.plan.tomorrow.bedtime"]
        todayNaps.forEach { expected.insert("bb.sleep.plan.today.nap.\($0)") }
        input.tomorrow.naps.indices.forEach { expected.insert("bb.sleep.plan.tomorrow.nap.\($0)") }
        XCTAssertEqual(ids(reminders), expected)
    }

    func testAReminderFiresTheLeadBeforeTheExactTimeAndItsTitleNamesTheRoundedTime() throws {
        let input = input(usualDays(), at: 480)
        let reminders = make(input)

        for (index, nap) in input.plan.naps.enumerated() where nap.state == .planned {
            let reminder = try XCTUnwrap(reminders.first { $0.id == "bb.sleep.plan.today.nap.\(index)" })
            XCTAssertEqual(reminder.fireDate, moment(0, nap.start - 20), "the default lead is 20 minutes")
            XCTAssertEqual(reminder.trigger, .at(reminder.fireDate))
            XCTAssertEqual(reminder.title, .key("notification.plan_nap_title_fmt",
                                                [approx(moment(0, SleepPlanRounding.rounded(nap.start)))]))
            XCTAssertEqual(reminder.body, .key("notification.plan_nap_body", []))
        }
        let bedtime = try XCTUnwrap(reminders.first { $0.id == "bb.sleep.plan.today.bedtime" })
        XCTAssertEqual(bedtime.fireDate, moment(0, input.plan.bedtimeMinutes - 20))
        XCTAssertEqual(bedtime.title, .key("notification.plan_bedtime_title_fmt",
                                           [approx(moment(0, SleepPlanRounding.rounded(input.plan.bedtimeMinutes)))]))
        XCTAssertEqual(bedtime.body, .key("notification.plan_bedtime_body", []))
    }

    func testTomorrowsChainComesFromTheBasePlanWithTheBaseBody() throws {
        let input = input(usualDays(), at: 480)
        let reminders = make(input)

        for (index, slot) in input.tomorrow.naps.enumerated() {
            let reminder = try XCTUnwrap(reminders.first { $0.id == "bb.sleep.plan.tomorrow.nap.\(index)" })
            XCTAssertEqual(reminder.fireDate, moment(1, slot.start - 20))
            XCTAssertEqual(reminder.body, .key("notification.plan_base_body", []))
        }
        let bedtime = try XCTUnwrap(reminders.first { $0.id == "bb.sleep.plan.tomorrow.bedtime" })
        XCTAssertEqual(bedtime.fireDate, moment(1, 1215 - 20))
        XCTAssertEqual(bedtime.body, .key("notification.plan_base_body", []))
    }

    func testTheLeadComesFromThisPhonesSwitches() throws {
        let input = input(usualDays(), at: 480, settings: [.beforeBedtime: .init(isOn: true, leadMinutes: 45)])
        let bedtime = try XCTUnwrap(make(input).first { $0.id == "bb.sleep.plan.today.bedtime" })
        XCTAssertEqual(bedtime.fireDate, moment(0, input.plan.bedtimeMinutes - 45))
    }

    func testASwitchTurnedOffTakesItsKindAwayForTodayAndTomorrow() {
        let napsOff = make(input(usualDays(), at: 480, settings: [.beforeNap: .init(isOn: false, leadMinutes: 20)]))
        XCTAssertEqual(planIDs(napsOff), ["bb.sleep.plan.today.bedtime", "bb.sleep.plan.tomorrow.bedtime"])

        let bedtimeOff = make(input(usualDays(), at: 480,
                                    settings: [.beforeBedtime: .init(isOn: false, leadMinutes: 20)]))
        XCTAssertFalse(planIDs(bedtimeOff).contains { $0.hasSuffix("bedtime") })
        XCTAssertTrue(planIDs(bedtimeOff).contains("bb.sleep.plan.today.nap.0"))
    }

    func testAMomentAlreadyPassedIsNotSet() throws {
        let morning = input(usualDays(), at: 480)
        let first = try XCTUnwrap(morning.plan.naps.first { $0.state == .planned })
        // Ten minutes before the nap: its reminder was due ten minutes ago.
        let late = input(usualDays(), at: first.start - 10)
        let reminders = make(late)
        XCTAssertFalse(ids(reminders).contains("bb.sleep.plan.today.nap.0"))
        XCTAssertTrue(reminders.allSatisfy { $0.fireDate > late.now })
    }

    func testANapOverdueOrDoneHasNoReminder() {
        // The first nap slept 09:30 to 10:45; it is now 11:00.
        let input = input(usualDays() + [nap(0, 570, 645)], at: 660)
        let reminders = make(input)
        for (index, nap) in input.plan.naps.enumerated() where nap.state != .planned {
            XCTAssertFalse(ids(reminders).contains("bb.sleep.plan.today.nap.\(index)"))
        }
        XCTAssertTrue(ids(reminders).contains("bb.sleep.plan.today.bedtime"))
    }

    func testANapCountOfZeroHasNoNapReminder() {
        let input = input(usualDays(), at: 480, napCount: 0)
        XCTAssertTrue(input.tomorrow.naps.isEmpty)
        let reminders = make(input)
        XCTAssertFalse(ids(reminders).contains { $0.contains(".nap.") })
        XCTAssertTrue(ids(reminders).isSuperset(of: ["bb.sleep.plan.today.bedtime", "bb.sleep.plan.tomorrow.bedtime"]))
    }

    func testUnderFourMonthsTodaysBodiesAreSoftAndTomorrowsStayTheBaseOne() throws {
        let input = input(usualDays(), at: 480, month: 2)
        XCTAssertEqual(input.row?.weakEvidence, true)
        let reminders = make(input)
        let today = reminders.filter { $0.id.hasPrefix("bb.sleep.plan.today.") }
        XCTAssertFalse(today.isEmpty)
        XCTAssertTrue(today.allSatisfy { $0.body == .key("notification.plan_body_soft", []) })
        let tomorrow = reminders.filter { $0.id.hasPrefix("bb.sleep.plan.tomorrow.") }
        XCTAssertFalse(tomorrow.isEmpty)
        XCTAssertTrue(tomorrow.allSatisfy { $0.body == .key("notification.plan_base_body", []) })
    }

    func testFromFourMonthsTodaysBodiesAreThePlainOnes() {
        let reminders = make(input(usualDays(), at: 480, month: 4))
        XCTAssertFalse(reminders.contains { $0.body == .key("notification.plan_body_soft", []) })
    }

    // MARK: While a sleep runs

    func testWhileANapRunsWithTheWakeSwitchOffNoPlanReminderIsPending() {
        let input = input(usualDays() + [nap(0, 570, nil)], at: 600)
        let reminders = make(input)
        XCTAssertEqual(planIDs(reminders), [])
        XCTAssertEqual(ids(reminders), ["bb.sleep.active"])
    }

    func testWhileANapRunsThePreWakeIsTheOnlyPlanReminder() throws {
        let input = input(usualDays() + [nap(0, 570, nil)], at: 600, settings: wakeOn)
        let running = try XCTUnwrap(input.plan.naps.first { $0.state == .running })
        let length = try XCTUnwrap(running.plannedMinutes)

        let reminders = make(input)
        XCTAssertEqual(planIDs(reminders), ["bb.sleep.plan.wake"])
        let wake = try XCTUnwrap(reminders.first { $0.id == "bb.sleep.plan.wake" })
        XCTAssertEqual(wake.kind, .wake)
        XCTAssertEqual(wake.fireDate, moment(0, 570 + length - 5))
        XCTAssertEqual(wake.title, .key("notification.plan_wake_title_fmt",
                                        [approx(moment(0, SleepPlanRounding.rounded(570 + length)))]))
        XCTAssertEqual(wake.body, .key("notification.plan_wake_body", []))
    }

    func testThePreWakeIsNotSetOnceItsMomentHasPassed() throws {
        let started = input(usualDays() + [nap(0, 570, nil)], at: 600, settings: wakeOn)
        let length = try XCTUnwrap(started.plan.naps.first { $0.state == .running }?.plannedMinutes)
        let late = input(usualDays() + [nap(0, 570, nil)], at: 570 + length - 4, settings: wakeOn)
        XCTAssertEqual(planIDs(make(late)), [])
    }

    func testThePreWakeIsNotSetWhenThePlanGivesTheNapNoPlannedEnd() {
        // "No naps": a nap logged anyway has no length in the plan.
        let input = input(usualDays() + [nap(0, 570, nil)], at: 600, napCount: 0, settings: wakeOn)
        XCTAssertNil(input.plan.naps.first { $0.state == .running }?.plannedMinutes)
        let reminders = make(input)
        XCTAssertEqual(planIDs(reminders), [])
        XCTAssertTrue(ids(reminders).contains("bb.sleep.active"))
    }

    func testNoPreWakeIsPendingForANapThatHasNotStarted() {
        let reminders = make(input(usualDays(), at: 480, settings: wakeOn))
        XCTAssertFalse(ids(reminders).contains("bb.sleep.plan.wake"))
    }

    func testThePreWakeGoesWhenTheNapStops() {
        let stopped = input(usualDays() + [nap(0, 570, 640)], at: 641, settings: wakeOn)
        let reminders = make(stopped)
        XCTAssertFalse(ids(reminders).contains("bb.sleep.plan.wake"))
        XCTAssertFalse(ids(reminders).contains("bb.sleep.active"))
        XCTAssertTrue(ids(reminders).contains("bb.sleep.plan.today.bedtime"), "the chain is back once it stops")
    }

    func testWhileANightRunsNoPlanReminderIsPending() {
        let input = input(usualDays() + [night(0, 1215, nil)], at: 1260, settings: wakeOn)
        let reminders = make(input)
        XCTAssertEqual(planIDs(reminders), [])
        XCTAssertEqual(ids(reminders), ["bb.sleep.active"])
    }

    func testDuringANightWakingTodaysChainFollowsTheSchedule() throws {
        // The night ended at 03:50; at 04:00 the morning edge is still ahead.
        let pieces = usualDays().dropLast() + [night(-1, 1215, 1670)]
        let input = input(Array(pieces), at: 240)
        XCTAssertTrue(input.today.isNightWaking)
        let base = SleepBasePlan.make(row: input.row, schedule: input.schedule)
        let today = make(input).filter { $0.id.hasPrefix("bb.sleep.plan.today.") }

        XCTAssertEqual(Set(today.filter { $0.kind != .todayBedtime }.map(\.fireDate)),
                       Set(base.naps.map { moment(0, $0.start - 20) }), "not 03:50 read as the morning")
        XCTAssertEqual(today.first { $0.kind == .todayBedtime }?.fireDate, moment(0, base.bedtimeMinutes - 20))
        XCTAssertTrue(today.allSatisfy { $0.body == .key("notification.plan_base_body", []) })
        XCTAssertTrue(ids(make(input)).contains("bb.sleep.plan.tomorrow.bedtime"))
    }

    // MARK: Still sleeping?

    func testByDayStillSleepingWaitsForTheTablesDayLength() throws {
        let input = input(usualDays() + [nap(0, 570, nil)], at: 600)
        let row = try XCTUnwrap(input.row)
        let reminder = try XCTUnwrap(make(input).first { $0.id == "bb.sleep.active" })
        XCTAssertEqual(reminder.fireDate, moment(0, 570 + row.dayReminder))
        XCTAssertEqual(reminder.trigger, .after(reminder.fireDate))
        XCTAssertEqual(reminder.kind, .stillSleeping)
        XCTAssertEqual(reminder.title, .key("notification.sleep_active_title", []))
        XCTAssertEqual(reminder.body, .gendered("notification.sleep_active_body", girl: nil))
    }

    func testStillSleepingQuotesTheButtonInTheBabysForm() throws {
        for girl in [true, false] {
            var input = input(usualDays() + [nap(0, 570, nil)], at: 600)
            input.girl = girl
            let reminder = try XCTUnwrap(make(input).first { $0.id == "bb.sleep.active" })
            XCTAssertEqual(reminder.body, .gendered("notification.sleep_active_body", girl: girl))
        }
    }

    func testAtNightStillSleepingWaitsForTheTablesNightLength() throws {
        // Asleep at 20:15 yesterday: the table's length ends well after 07:30.
        let pieces = usualDays().dropLast() + [night(-1, 1215, nil)]
        let input = input(Array(pieces), at: 120)
        let row = try XCTUnwrap(input.row)
        XCTAssertGreaterThan(-225 + row.nightReminder, 450)
        let reminder = try XCTUnwrap(make(input).first { $0.id == "bb.sleep.active" })
        XCTAssertEqual(reminder.fireDate, moment(-1, 1215 + row.nightReminder))
    }

    func testANightResumedAfterAWakingCountsFromTheNightsStart() throws {
        // Asleep at 20:15, awake 03:00 to 03:30, asleep again.
        let pieces = usualDays().dropLast() + [night(-1, 1215, 1620), night(0, 210, nil)]
        let input = input(Array(pieces), at: 240)
        let row = try XCTUnwrap(input.row)
        XCTAssertEqual(input.today.runningNightStartMinutes, -225)
        let reminder = try XCTUnwrap(make(input).first { $0.id == "bb.sleep.active" })
        XCTAssertEqual(reminder.fireDate, moment(-1, 1215 + row.nightReminder))
    }

    func testATopUpPastTheNightsLengthWaitsADaySleepsLength() throws {
        // The night ran 20:15 to 06:30; a top-up from 06:45 is still on at 09:20.
        let pieces = usualDays().dropLast() + [night(-1, 1215, 1830), night(0, 405, nil)]
        let input = input(Array(pieces), at: 560)
        let row = try XCTUnwrap(input.row)
        XCTAssertLessThanOrEqual(-225 + row.nightReminder, 560, "the night's own moment has passed")
        guard case .night(_, let topUp)? = input.today.running else { return XCTFail("a night piece runs") }
        XCTAssertTrue(topUp)
        let reminder = try XCTUnwrap(make(input).first { $0.id == "bb.sleep.active" })
        XCTAssertEqual(reminder.fireDate, moment(0, 405 + row.dayReminder))
    }

    func testAtNightStillSleepingNeverComesBeforeTheWakePlusHalfAnHour() throws {
        // One month, asleep at 18:00: 10 h 30 min ends at 04:30, before 07:30.
        let pieces = [night(-2, 1140, 1860), night(-1, 1080, nil)]
        let input = input(pieces, at: 60, month: 1, bedtime: 1140)
        XCTAssertEqual(input.row?.nightReminder, 630)
        let reminder = try XCTUnwrap(make(input).first { $0.id == "bb.sleep.active" })
        XCTAssertEqual(reminder.fireDate, moment(0, 420 + 30))
    }

    func testPastTheTableStillSleepingUsesTheOldLengthsWithTheNightFloor() throws {
        let day = input([night(-1, 1215, 1860), nap(0, 780, nil)], at: 800, month: 40)
        XCTAssertNil(day.row)
        XCTAssertEqual(make(day).first { $0.id == "bb.sleep.active" }?.fireDate, moment(0, 780 + 120))

        let night = input([night(-2, 1215, 1860), night(-1, 1140, nil)], at: 60, month: 40)
        XCTAssertEqual(make(night).first { $0.id == "bb.sleep.active" }?.fireDate, moment(0, 450),
                       "19:00 + 9 h is 04:00; the floor is 07:30")
    }

    func testOnlyStillSleepingIsTimeSensitive() {
        let own = [Settings.OwnReminder(text: "Vitamin D", minutes: 600)]
        let quiet = make(input(usualDays(), at: 480, own: own))
        let napping = make(input(usualDays() + [nap(0, 570, nil)], at: 600, settings: wakeOn, own: own))
        for reminder in quiet + napping {
            XCTAssertEqual(reminder.timeSensitive, reminder.id == "bb.sleep.active", reminder.id)
        }
        XCTAssertTrue(napping.contains { $0.timeSensitive })
    }

    // MARK: Own reminders

    func testOwnRemindersRepeatDailyInTheParentsWordsAndStayThroughASleep() throws {
        let on = Settings.OwnReminder(text: "Vitamin D", minutes: 600)
        let off = Settings.OwnReminder(text: "Walk", minutes: 900, isOn: false)
        let id = "bb.sleep.own.\(on.id.uuidString)"

        let quiet = make(input(usualDays(), at: 480, own: [on, off]))
        let reminder = try XCTUnwrap(quiet.first { $0.id == id })
        XCTAssertEqual(reminder.trigger, .daily(minutes: 600))
        XCTAssertEqual(reminder.fireDate, moment(0, 600))
        XCTAssertEqual(reminder.title, .literal("Vitamin D"))
        XCTAssertFalse(ids(quiet).contains("bb.sleep.own.\(off.id.uuidString)"))

        let napping = make(input(usualDays() + [nap(0, 570, nil)], at: 610, own: [on]))
        XCTAssertEqual(napping.first { $0.id == id }?.fireDate, moment(1, 600), "today's 10:00 has passed")
        let night = make(input(usualDays() + [night(0, 1215, nil)], at: 1260, own: [on]))
        XCTAssertTrue(ids(night).contains(id))
    }

    // MARK: Budget

    private func reminder(_ id: String, _ kind: Plan.Kind, _ minute: Int) -> Plan.Reminder {
        Plan.Reminder(id: id, kind: kind, fireDate: moment(0, minute), title: .literal(id), body: .literal(""),
                      trigger: .at(moment(0, minute)), timeSensitive: false)
    }

    func testTheBudgetDropsTomorrowThenThePreWakeThenTodaysFurthestNaps() {
        let wanted = [
            reminder("today.nap.0", .todayNap(0), 540), reminder("today.nap.1", .todayNap(1), 740),
            reminder("today.nap.2", .todayNap(2), 990), reminder("today.bedtime", .todayBedtime, 1195),
            reminder("wake", .wake, 600),
            reminder("tomorrow.nap.0", .tomorrowNap(0), 1980), reminder("tomorrow.bedtime", .tomorrowBedtime, 2635),
            reminder("own", .own, 600), reminder("active", .stillSleeping, 700),
        ]
        XCTAssertEqual(Plan.dropOrder(wanted).map(\.id),
                       ["tomorrow.bedtime", "tomorrow.nap.0", "wake", "today.nap.2", "today.nap.1", "today.nap.0"])
        XCTAssertEqual(Set(Plan.fit(wanted, room: 9).map(\.id)), Set(wanted.map(\.id)), "room for all: nothing goes")
        XCTAssertEqual(Set(Plan.fit(wanted, room: 6).map(\.id)),
                       ["today.nap.0", "today.nap.1", "today.nap.2", "today.bedtime", "own", "active"])
        XCTAssertEqual(Set(Plan.fit(wanted, room: 4).map(\.id)), ["today.nap.0", "today.bedtime", "own", "active"])
    }

    func testTodaysBedtimeOwnAndStillSleepingStayEvenPastTheRoom() {
        let wanted = [
            reminder("today.bedtime", .todayBedtime, 1195), reminder("own", .own, 600),
            reminder("active", .stillSleeping, 700), reminder("today.nap.0", .todayNap(0), 540),
        ]
        XCTAssertEqual(Set(Plan.fit(wanted, room: 1).map(\.id)), ["today.bedtime", "own", "active"])
        XCTAssertEqual(Set(Plan.fit(wanted, room: -3).map(\.id)), ["today.bedtime", "own", "active"])
    }

    /// The largest medication load the budget is built for: 40 courses next
    /// to the manager's fixed ids leave 14 for sleep, which a full day holds.
    func testWithFortyMedicationsAFullDayStillFitsWithItsBedtime() {
        let room = SleepReminderSync.pendingLimit - NotificationManager.reservedIdentifiers.count - 40
        let own = (0 ..< 3).map { Settings.OwnReminder(text: "own \($0)", minutes: 600 + $0) }
        let wanted = make(input(usualDays(), at: 480, own: own))
        let kept = Plan.fit(wanted, room: room)
        XCTAssertLessThanOrEqual(kept.count, room)
        XCTAssertTrue(ids(kept).contains("bb.sleep.plan.today.bedtime"))
        XCTAssertEqual(kept.filter { $0.kind == .own }.count, 3)
        XCTAssertLessThanOrEqual(kept.count + 40 + NotificationManager.reservedIdentifiers.count, 64)
    }

    // MARK: Ids

    func testThePlanOwnsItsIdsAndNoOtherKind() {
        for id in ["bb.sleep.plan.today.nap.0", "bb.sleep.plan.tomorrow.bedtime", "bb.sleep.plan.wake",
                   "bb.sleep.own.\(UUID().uuidString)", "bb.sleep.active"] {
            XCTAssertTrue(Plan.owns(id), id)
        }
        for id in ["bb.sleep.wake_window", "bb.med.\(UUID().uuidString)", "bb.feeding.reminder", "bb.sleepx"] {
            XCTAssertFalse(Plan.owns(id), id)
        }
        XCTAssertEqual(NotificationManager.reservedIdentifiers.count, 10, "the manager's ids less the two sleep ones")
        XCTAssertFalse(NotificationManager.reservedIdentifiers.contains("bb.sleep.active"))
        XCTAssertFalse(NotificationManager.reservedIdentifiers.contains("bb.sleep.wake_window"))
    }

    // MARK: Time passing

    /// 6 months on 07:00–20:15, the wake logged and no nap, after a full day
    /// with 10 minutes of day sleep: nothing changes the plan until the
    /// silence reads the day as abandoned, which lays out the plain day
    /// ending at the carry-over's 19:45.
    func testTheNextChangeIsTheMinuteTheDayReadsAsAbandoned() throws {
        let row = try XCTUnwrap(SleepUsualTable.row(month: 6))
        let schedule = SleepSchedule(wakeMinutes: 420, bedtimeMinutes: 1215, napCount: nil,
                                     hintsOn: true, wakeIsSet: true, bedtimeIsSet: true)
        let facts = SleepDayFacts(wakeMinutes: 420, yesterday: .init(daySleepMinutes: 10, isFull: true))
        let started = Date()
        let minute = try XCTUnwrap(Plan.nextChangeMinute(row: row, schedule: schedule, fit: nil, facts: facts, now: 600))
        let elapsed = Date().timeIntervalSince(started)
        let plan = { (now: Int) in SleepDayPlan.make(row: row, schedule: schedule, fit: nil, facts: facts, now: now) }
        XCTAssertFalse(plan(minute - 1).abandoned)
        XCTAssertTrue(plan(minute).abandoned)
        XCTAssertEqual(plan(minute).bedtimeMinutes, 1185)
        XCTAssertLessThan(elapsed, 1, "a scan of \(minute - 600) minutes took \(elapsed) s")
        print("nextChangeMinute: \(minute - 600) minutes scanned in \(elapsed) s")
    }

    /// 6 months, all three naps done as planned, the evening's window under
    /// the cap: nothing moves before bedtime, so no pass is waited for.
    func testADayOnPlanHasNoChangeBeforeBedtime() {
        let today = usualDays() + [nap(0, 570, 645), nap(0, 780, 870), nap(0, 1005, 1035)]
        XCTAssertNil(Plan.nextChange(input(today, at: 1040)))
    }

    /// A waking inside the night waits for the morning edge: today's when
    /// the night began yesterday, tomorrow's when it began this evening.
    func testANightWakingWaitsForItsOwnMorningEdge() throws {
        let early = input(Array(usualDays().dropLast() + [night(-1, 1215, 1670)]), at: 240)
        XCTAssertTrue(early.today.isNightWaking)
        XCTAssertEqual(Plan.nextChange(early), moment(0, early.today.edgeMinutes))

        // Asleep at 20:15, awake since 21:40.
        let evening = input(usualDays() + [night(0, 1215, 1300)], at: 1310)
        XCTAssertTrue(evening.today.isNightWaking)
        let change = try XCTUnwrap(Plan.nextChange(evening))
        XCTAssertEqual(change, moment(1, evening.today.edgeMinutes))
        XCTAssertGreaterThan(change, evening.now, "a moment already past repeats the pass every second")
    }

    /// A running nap's chain does not move with the clock.
    func testWhileANapRunsNoChangeIsWaitedFor() {
        XCTAssertNil(Plan.nextChange(input(usualDays() + [nap(0, 570, nil)], at: 600)))
    }
}
