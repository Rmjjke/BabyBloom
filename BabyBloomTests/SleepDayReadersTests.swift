import XCTest
@testable import BabyBloom

/// One seeded week read by every place that counts sleep: Home's day, the
/// weekly summary, the doctor report, the PDF summary, the offer cards and the
/// widget. Read by sleep day, a day's total is the same everywhere and a night
/// crossing midnight is counted whole on its morning; with no reading every
/// reader counts its records as before.
final class SleepDayReadersTests: XCTestCase {

    private let calendar = WeeklySummary.calendar

    /// December 2026: Monday 7 to Monday 14.
    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    private var week: WeeklySummary.Week { WeeklySummary.Week(start: at(7, 0), end: at(14, 0)) }

    /// 4 months: a 45 min join gap, a 07:00 wake.
    private let rule = SleepJoinRule(minWakeWindow: 90 * 60, scheduleWakeMinutes: 7 * 60)

    private func entry(_ start: Date, _ end: Date, _ type: SleepEntry.SleepType) -> SleepEntry {
        let sleep = SleepEntry(startTime: start, type: type)
        sleep.endTime = end
        return sleep
    }

    /// Three broken nights, a nap across midnight, an afternoon piece typed night.
    private lazy var seed: [SleepEntry] = [
        entry(at(6, 20), at(7, 1), .night), entry(at(7, 1, 20), at(7, 6, 30), .night),
        entry(at(7, 9, 30), at(7, 10, 30), .nap), entry(at(7, 13), at(7, 14, 30), .nap),
        entry(at(7, 19, 30), at(8, 2), .night), entry(at(8, 2, 30), at(8, 6, 45), .night),
        entry(at(8, 10), at(8, 11), .nap), entry(at(8, 13), at(8, 14, 30), .night),
        entry(at(8, 20), at(9, 6), .night),
        entry(at(9, 9), at(9, 10), .nap), entry(at(9, 20), at(9, 23), .night),
        entry(at(9, 23, 30), at(10, 0, 40), .nap), entry(at(10, 1), at(10, 6, 30), .night),
        entry(at(10, 12), at(10, 13, 30), .nap),
        entry(at(10, 20), at(11, 6), .night), entry(at(11, 10), at(11, 11), .nap),
        entry(at(11, 20), at(12, 6), .night), entry(at(12, 10), at(12, 11, 30), .nap),
        entry(at(12, 20), at(13, 6), .night), entry(at(13, 10), at(13, 11), .nap),
        entry(at(13, 20), at(14, 6), .night),
    ]

    /// Monday to Sunday, in minutes, by sleep day.
    private let expectedDays = [760, 795, 730, 600, 660, 690, 660]

    private func reading(now: Date) -> SleepDayReading {
        SleepDayReading(pieces: seed.map(SleepPiece.init), rule: rule, now: now)
    }

    private func weeklyInput(_ reading: SleepDayReading?) -> WeeklySummary.Input {
        WeeklySummary.Input(sleeps: seed.compactMap { s in s.endTime.map { (start: s.startTime, end: $0) } },
                            birthDate: at(1, 0), correctedBirthDate: at(1, 0), isMale: false,
                            sleepDay: reading)
    }

    private func doctor(start: Date, now: Date, rule: SleepJoinRule?) -> DoctorReportSummary.Sleep? {
        let input = DoctorReportSummary.Input(
            sleeps: seed.map { .init(start: $0.startTime, end: $0.endTime, type: $0.type) },
            birthDate: at(1, 0), correctedBirthDate: at(1, 0), birthWeightKg: nil, isMale: false,
            sleepRule: rule)
        return DoctorReportSummary.make(input: input, periodStart: start, now: now, startsAtVisit: false,
                                        calendar: calendar).sleep
    }

    private func offerInput(_ reading: SleepDayReading?, now: Date) -> OfferCardModel.Input {
        OfferCardModel.Input(sleeps: seed.map { (start: $0.startTime, end: $0.endTime) },
                             correctedBirthDate: at(1, 0), onboardingEndedAt: at(1, 0), now: now,
                             calendar: calendar, sleepDay: reading)
    }

    private func minutes(_ seconds: TimeInterval) -> Int { Int((seconds / 60).rounded()) }

    // MARK: By sleep day

    func testEachDayHasOneTotalOnHomeAndInTheWeeklySummary() {
        let reading = reading(now: at(14, 0))
        let weekly = WeeklySummary.totals(for: week, input: weeklyInput(reading))
        XCTAssertEqual(weekly.sleepByDay.map(minutes), expectedDays)
        for day in 0..<7 {
            let date = at(7 + day, 0)
            XCTAssertEqual(minutes(reading.total(day: date, calendar: calendar)), expectedDays[day], "Home, day \(day)")
        }
    }

    func testTheReportOfOneDayIsHomeAtThatDaysEnd() {
        for day in 0..<7 {
            let start = at(7 + day, 0), end = at(8 + day, 0)
            let home = reading(now: end).total(day: start, calendar: calendar)
            XCTAssertEqual(doctor(start: start, now: end, rule: rule)?.total, home, "day \(day)")
        }
        // At Wednesday's midnight 30 min of the nap across it had happened;
        // the night after it is Thursday's.
        XCTAssertEqual(doctor(start: at(9, 0), now: at(10, 0), rule: rule).map { minutes($0.total) }, 730 - 40)
    }

    func testTheWeekHasOneTotalInEveryReader() throws {
        let reading = reading(now: at(14, 0))
        let total = expectedDays.reduce(0, +)
        let weekly = WeeklySummary.totals(for: week, input: weeklyInput(reading))
        XCTAssertEqual(minutes(weekly.sleepByDay.reduce(0, +)), total)

        let report = try XCTUnwrap(doctor(start: at(7, 0), now: at(14, 0), rule: rule))
        XCTAssertEqual(minutes(report.total), total)

        let pdf = ExportGenerator.sleepSummary(sleeps: seed, range: .all, reading: reading, calendar: calendar)
        XCTAssertEqual(pdf.totalMinutes, total, "from the earliest piece's midnight: Sunday files nothing")
        XCTAssertEqual(pdf.episodes, 18, "8 nights, 10 naps: a night of several pieces is one sleep")

        let offer = offerInput(reading, now: at(14, 0))
        XCTAssertEqual(minutes(OfferCardModel.sleepTotal(offer, start: at(7, 0), end: at(14, 0))), total)
        let month = try XCTUnwrap(OfferCardModel.monthPeriod(offer))
        XCTAssertEqual(Array(month.sleepByDay[20..<27]), weekly.sleepByDay, "the 28 days end with this Monday")
    }

    func testTheReportsLongestSleepIsTheLongestPiece() throws {
        let report = try XCTUnwrap(doctor(start: at(7, 0), now: at(14, 0), rule: rule))
        // Tuesday's night is 645 min asleep in two pieces; the longest piece is 600.
        XCTAssertEqual(report.longest.map(minutes), 600)
    }

    func testTheWidgetsLastSleepIsTheWholeNight() {
        let now = at(8, 7)
        let pieces = seed.map(SleepPiece.init).filter { $0.start < now }
        XCTAssertEqual(SleepDays.lastSleep(pieces, rule: rule, now: now, calendar: calendar).map(minutes), 645)
    }

    // MARK: Without a reading, as before

    func testWithoutAReadingEverySleepCountsOnTheDayItStarts() throws {
        let weekly = WeeklySummary.totals(for: week, input: weeklyInput(nil))
        XCTAssertEqual(minutes(weekly.sleepByDay[0]), 310 + 60 + 90 + 390, "Monday by start day")

        let started = seed.filter { week.contains($0.startTime) }
        let raw = started.reduce(0) { $0 + $1.duration }
        let offer = offerInput(nil, now: at(14, 0))
        XCTAssertEqual(OfferCardModel.sleepTotal(offer, start: at(7, 0), end: at(14, 0)), raw)

        let pdf = ExportGenerator.sleepSummary(sleeps: seed, range: .all, reading: nil, calendar: calendar)
        XCTAssertEqual(pdf.episodes, seed.count)
        XCTAssertEqual(pdf.totalMinutes, Int(seed.reduce(0) { $0 + $1.duration } / 60))
    }

    func testTheCSVKeepsEveryRecordAndItsType() throws {
        let files = ExportGenerator.csvString(feedings: [], sleeps: seed, diapers: [], growths: [], events: [],
                                              categories: [.sleep])
        let csv = try XCTUnwrap(files.first { $0.name == "sleep.csv" }?.content)
        let rows = csv.split(separator: "\n")
        XCTAssertEqual(rows.count, seed.count + 1, "one row a record, under the header")
        let afternoon = try XCTUnwrap(rows.first { $0.contains("13:00") && $0.contains("14:30") && $0.contains("2026-12-08") })
        XCTAssertTrue(afternoon.contains(SleepEntry.SleepType.night.displayName.l), "the record keeps its type")
    }

    // MARK: The day's target

    func testTheTargetIsTheUsualNightAndDay() {
        XCTAssertEqual(SleepUsualTable.dailyTargetMinutes(correctedAgeMonths: 0, napCount: nil), 930)
        XCTAssertEqual(SleepUsualTable.dailyTargetMinutes(correctedAgeMonths: 36, napCount: 1), 765)
        XCTAssertEqual(SleepUsualTable.dailyTargetMinutes(correctedAgeMonths: 40, napCount: 1), 765, "the last row")
        XCTAssertEqual(SleepUsualTable.dailyTargetMinutes(correctedAgeMonths: 24, napCount: 0),
                       SleepUsualTable.row(month: 24)!.usualNight, "no naps: the night alone")
    }
}
