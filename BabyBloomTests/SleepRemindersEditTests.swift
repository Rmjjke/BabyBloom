import XCTest
@testable import BabyBloom

/// What the sleep reminders screen offers and saves: the lead times, the
/// five own reminders in the order of the day, and a new one's start.
final class SleepRemindersEditTests: XCTestCase {
    private typealias Own = SleepPlanDeviceSettings.OwnReminder

    private var suite: UserDefaults!
    private var suiteName = ""

    override func setUp() {
        super.setUp()
        suiteName = "SleepRemindersEditTests.\(UUID().uuidString)"
        suite = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        suite.removePersistentDomain(forName: suiteName)
        super.tearDown()
    }

    private func reminders(_ count: Int) -> [Own] {
        (0..<count).map { Own(text: "R\($0)", minutes: 600 + $0 * 30) }
    }

    // MARK: Lead times

    func testTheDefaultsAreTwentyMinutesOnForNapAndBedtimeAndFiveOffBeforeAWake() {
        let settings = SleepPlanDeviceSettings(defaults: suite)
        XCTAssertEqual(settings.reminder(.beforeNap), .init(isOn: true, leadMinutes: 20))
        XCTAssertEqual(settings.reminder(.beforeBedtime), .init(isOn: true, leadMinutes: 20))
        XCTAssertEqual(settings.reminder(.beforeWake), .init(isOn: false, leadMinutes: 5))
    }

    func testThePreWakeLeadStopsAtFifteenMinutes() {
        XCTAssertEqual(SleepRemindersEdit.choices(.beforeNap), [5, 10, 15, 20, 30, 45, 60])
        XCTAssertEqual(SleepRemindersEdit.choices(.beforeBedtime), [5, 10, 15, 20, 30, 45, 60])
        XCTAssertEqual(SleepRemindersEdit.choices(.beforeWake), [5, 10, 15])
    }

    func testASavedLeadOutsideItsListIsOfferedAsItIs() {
        XCTAssertEqual(SleepRemindersEdit.choices(.beforeWake, saved: 10), [5, 10, 15])
        XCTAssertEqual(SleepRemindersEdit.choices(.beforeWake, saved: 20), [5, 10, 15, 20])
        XCTAssertEqual(SleepRemindersEdit.choices(.beforeNap, saved: 25), [5, 10, 15, 20, 25, 30, 45, 60])
    }

    // MARK: Permission

    func testNoNoticeUntilTheAnswerIsReadThenOneForNotAskedAndRefused() {
        for state in [NotificationPermission.State.notAsked, .allowed, .denied] {
            XCTAssertEqual(SleepRemindersEdit.notice(state: state, isRead: false), .none)
        }
        XCTAssertEqual(SleepRemindersEdit.notice(state: .notAsked, isRead: true), .notAsked)
        XCTAssertEqual(SleepRemindersEdit.notice(state: .denied, isRead: true), .refused)
        XCTAssertEqual(SleepRemindersEdit.notice(state: .allowed, isRead: true), .none)
    }

    // MARK: Own reminders

    func testASixthOwnReminderCannotBeAdded() {
        let five = reminders(5)
        XCTAssertTrue(SleepRemindersEdit.canAdd(reminders(4)))
        XCTAssertFalse(SleepRemindersEdit.canAdd(five))
        XCTAssertNil(SleepRemindersEdit.saving(Own(text: "Sixth", minutes: 700), in: five))
        XCTAssertFalse(SleepPlanDeviceSettings(defaults: suite).setOwnReminders(reminders(6)))
    }

    func testAtFiveASavedReminderCanStillBeChanged() throws {
        let five = reminders(5)
        var changed = five[2]
        changed.text = "Bath"
        let list = try XCTUnwrap(SleepRemindersEdit.saving(changed, in: five))
        XCTAssertEqual(list.count, 5)
        XCTAssertEqual(list.first { $0.id == changed.id }?.text, "Bath")
    }

    func testRemindersGoByTimeOfDayAndTheSameTimeKeepsTheOrderAdded() throws {
        let late = Own(text: "Bath", minutes: 1110)
        let early = Own(text: "Vitamin D", minutes: 540)
        let sameTime = Own(text: "Walk", minutes: 1110)
        var list = try XCTUnwrap(SleepRemindersEdit.saving(late, in: []))
        list = try XCTUnwrap(SleepRemindersEdit.saving(early, in: list))
        list = try XCTUnwrap(SleepRemindersEdit.saving(sameTime, in: list))
        XCTAssertEqual(list.map(\.text), ["Vitamin D", "Bath", "Walk"])
    }

    func testDeletingRemovesOnlyThatReminder() {
        let list = reminders(3)
        let after = SleepRemindersEdit.deleting(list[1].id, from: list)
        XCTAssertEqual(after.map(\.id), [list[0].id, list[2].id])
    }

    func testATextOfSpacesCannotBeSaved() {
        XCTAssertFalse(SleepRemindersEdit.canSave(text: ""))
        XCTAssertFalse(SleepRemindersEdit.canSave(text: "  \n "))
        XCTAssertTrue(SleepRemindersEdit.canSave(text: " Bath "))
        XCTAssertEqual(SleepRemindersEdit.trimmed(" Bath \n"), "Bath")
    }

    func testANewReminderStartsAtTheNextFullHour() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Lisbon"))
        func at(_ hour: Int, _ minute: Int) throws -> Date {
            try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 6, day: 1, hour: hour, minute: minute)))
        }
        XCTAssertEqual(SleepRemindersEdit.newMinutes(now: try at(14, 5), calendar: calendar), 15 * 60)
        XCTAssertEqual(SleepRemindersEdit.newMinutes(now: try at(14, 0), calendar: calendar), 15 * 60)
        XCTAssertEqual(SleepRemindersEdit.newMinutes(now: try at(23, 40), calendar: calendar), 0)
    }

    // MARK: Footer

    func testWithNoNapsInThePlanTheFooterSaysOnlyBedtimeComes() throws {
        let row = try XCTUnwrap(SleepUsualTable.row(month: 6))
        let baby = Baby(name: "Mia", birthDate: Date(), gender: .female, feedingType: .breast)
        let usual = baby.sleepSchedule(correctedAgeMonths: 6)
        XCTAssertTrue(SleepRemindersEdit.hasNaps(row: row, schedule: usual, fit: nil))
        var noNaps = usual
        noNaps.napCount = 0
        XCTAssertFalse(SleepRemindersEdit.hasNaps(row: row, schedule: noNaps, fit: nil))
        XCTAssertFalse(SleepRemindersEdit.hasNaps(row: nil, schedule: usual, fit: nil), "past the table's range")
    }
}
