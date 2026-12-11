import SwiftData
import XCTest
@testable import BabyBloom

/// A sleep record that starts and ends in the same clock minute, as Add Sleep
/// saves one left at its opening times: the plan reads the day, yesterday and
/// the history as if it were not there. Six months old, on a fixed UTC
/// calendar, so a minute here is a minute on the card.
@MainActor
final class SleepNoLengthTests: XCTestCase {

    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()
    private static let today = calendar.date(from: DateComponents(year: 2026, month: 6, day: 15))!

    private let schedule = SleepSchedule(wakeMinutes: 420, bedtimeMinutes: 1170, napCount: nil, hintsOn: true,
                                         wakeIsSet: true, bedtimeIsSet: true)
    private var row: SleepUsualRow? { SleepUsualTable.row(month: 6) }
    private var rule: SleepJoinRule { SleepJoinRule(schedule: schedule, correctedAgeMonths: 6) }
    private var expectedNaps: Int { row.map { SleepBasePlan.make(row: $0, schedule: schedule).napCount } ?? 0 }

    // MARK: Helpers

    private func moment(_ day: Int, _ minutes: Int, seconds: Double = 0) -> Date {
        Self.calendar.date(byAdding: .minute, value: day * 1440 + minutes, to: Self.today)!
            .addingTimeInterval(seconds)
    }

    private func nap(_ day: Int, _ start: Int, _ end: Int?) -> SleepPiece {
        SleepPiece(start: moment(day, start), end: end.map { moment(day, $0) }, type: .nap)
    }

    private func night(_ day: Int, _ start: Int, _ end: Int?) -> SleepPiece {
        SleepPiece(start: moment(day, start), end: end.map { moment(day, $0) }, type: .night)
    }

    /// Four usual days (naps 09:30, 13:00, 16:45; nights 19:30 to 07:00), the
    /// last night ending this morning.
    private func usualDays() -> [SleepPiece] {
        var pieces = [night(-5, 1170, 1860)]
        for day in -4 ... -1 {
            pieces += [nap(day, 570, 645), nap(day, 780, 870), nap(day, 1005, 1035), night(day, 1170, 1860)]
        }
        return pieces
    }

    private func read(_ pieces: [SleepPiece], at now: Date) -> SleepToday {
        SleepToday.read(pieces: pieces, rule: rule, expectedNaps: expectedNaps, now: now, calendar: Self.calendar)
    }

    private func card(_ today: SleepToday) -> SleepCard {
        SleepNow.read(today: today, row: row, schedule: schedule, fit: nil, scheduleCheckDue: false, newAge: nil,
                      dismissed: [], memory: SleepCardMemory()).card
    }

    private func summary(_ pieces: [SleepPiece], at now: Date) -> SleepDaySummary? {
        SleepDaySummary.read(pieces: pieces, earliest: nil, row: row, schedule: schedule, fit: nil, rule: rule,
                             expectedNaps: expectedNaps, now: now, calendar: Self.calendar)
    }

    // MARK: Today

    func testANapWithNoLengthLeavesTodayAsWithoutIt() {
        let day = usualDays() + [nap(0, 570, 645)]
        let at = moment(0, 750)
        let without = read(day, at: at)
        for zero in [nap(0, 720, 720),
                     SleepPiece(start: moment(0, 720, seconds: 10), end: moment(0, 720, seconds: 50), type: .nap)] {
            let with = read(day + [zero], at: at)
            XCTAssertEqual(with, without, "\(zero.start)")
            XCTAssertEqual(with.lastFinished?.start, moment(0, 570), "the real nap is still the last one")
            XCTAssertEqual(with.endedTodayCount, without.endedTodayCount)
            XCTAssertEqual(card(with), card(without))
        }
    }

    /// A timer stopped within the minute it began: read at its start it still
    /// runs, so the stop is asked about as before; read later it is not there.
    func testATimerStoppedWithinItsMinuteRunsAtItsStartOnly() {
        let day = usualDays() + [nap(0, 570, 645)]
        let start = moment(0, 720, seconds: 10)
        let stopped = SleepPiece(start: start, end: moment(0, 720, seconds: 40), type: .nap)

        XCTAssertEqual(read(day + [stopped], at: start).running, .nap(startMinutes: 720))
        XCTAssertEqual(SleepToday.hold([stopped], at: start).map(\.isRunning), [true])
        for later in [moment(0, 720, seconds: 50), moment(0, 721), moment(0, 800)] {
            XCTAssertEqual(SleepToday.hold([stopped], at: later), [], "\(later)")
            XCTAssertEqual(read(day + [stopped], at: later), read(day, at: later), "\(later)")
        }
    }

    func testAOneMinuteNapStillCounts() {
        let day = usualDays() + [nap(0, 570, 645)]
        let short = SleepPiece(start: moment(0, 720, seconds: 50), end: moment(0, 721, seconds: 5), type: .nap)
        let with = read(day + [short], at: moment(0, 750))
        XCTAssertEqual(with.lastFinished, short)
        XCTAssertEqual(with.endedTodayCount, read(day, at: moment(0, 750)).endedTodayCount + 1)
        XCTAssertEqual(with.facts.naps.last, SleepDayFacts.Nap(start: 720, end: 721))
        XCTAssertFalse(SleepToday.hasNoLength(short))
        XCTAssertFalse(SleepToday.hasNoLength(nap(0, 720, nil)), "a running sleep has a length still to come")
    }

    // MARK: Yesterday

    func testANapWithNoLengthIsNotInTheDayThatEnded() throws {
        // At 01:00 the night that began at 19:30 still runs: yesterday has ended.
        let days = usualDays()
        let at = moment(0, 60)
        let without = try XCTUnwrap(summary(days, at: at))
        let with = try XCTUnwrap(summary(days + [nap(-1, 1100, 1100)], at: at))
        XCTAssertEqual(with, without)
        XCTAssertEqual(with.naps.count, 3)

        let oneMinute = try XCTUnwrap(summary(days + [nap(-1, 1100, 1101)], at: at))
        XCTAssertEqual(oneMinute.naps.count, 4, "a minute of sleep still counts")
    }

    // MARK: The oldest record

    private var context: ModelContext!
    private var suite: UserDefaults!
    private var suiteName = ""

    override func setUp() async throws {
        // A "Put down now" left on the phone would change the reading.
        suiteName = "SleepNoLengthTests.\(UUID().uuidString)"
        suite = UserDefaults(suiteName: suiteName)
        let container = try ModelContainer(
            for: AppSchema.schema,
            configurations: [ModelConfiguration(schema: AppSchema.schema, isStoredInMemoryOnly: true,
                                                cloudKitDatabase: .none)])
        context = ModelContext(container)
        context.insert(Baby(name: "Mia", birthDate: moment(-190, 0), gender: .female, feedingType: .breast))
        try context.save()
    }

    override func tearDown() async throws {
        suite.removePersistentDomain(forName: suiteName)
        context = nil
    }

    private func store(_ start: Date, _ end: Date) throws {
        context.insert(SleepEntry.manual(start: start, end: end, type: .nap, location: nil))
        try context.save()
    }

    private func history(at now: Date) throws -> SleepDayFacts.History {
        try XCTUnwrap(SleepPlanReading(in: context, settings: SleepPlanDeviceSettings(defaults: suite), now: now,
                                       calendar: Self.calendar)).today.facts.history
    }

    func testALoneRecordWithNoLengthLeavesNoRecord() throws {
        try store(moment(0, 720), moment(0, 720))
        XCTAssertEqual(try history(at: moment(0, 750)), .noRecord)
    }

    func testOlderRecordsWithNoLengthDoNotMakeAHistory() throws {
        // More than one fetch's worth, so the search goes past the first few.
        for day in -6 ... -1 { try store(moment(day, 720, seconds: 5), moment(day, 720, seconds: 30)) }
        try store(moment(0, 570), moment(0, 645))
        XCTAssertEqual(try history(at: moment(0, 750)), .firstDay)

        try store(moment(-7, 570), moment(-7, 571))
        XCTAssertEqual(try history(at: moment(0, 750)), .days, "a one-minute sleep is a record")
    }
}
