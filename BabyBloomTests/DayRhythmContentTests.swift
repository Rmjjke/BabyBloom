import XCTest
@testable import BabyBloom

/// What the Day Rhythm part draws (`DayRhythmContent`): the review's figures
/// are the engine's, the count of full days still to log, when the calendar
/// gives way to the not-enough card, the calendar's reach and its months.
final class DayRhythmContentTests: XCTestCase {

    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }()

    /// The app's own: Monday first in every language.
    private let appCalendar = SupportedLanguage.gregorian(locale: Locale(identifier: "en_US"))

    /// Wednesday 9 December 2026.
    private var today: Date { day(2026, 12, 9) }

    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    private func date(_ back: Int) -> Date { DayRhythm.date(-back, after: today, calendar: calendar)! }

    private func full(_ date: Date, night: Int = 600, day: Int = 180, naps: Int = 3) -> DayRhythm.Day {
        DayRhythm.Day(date: date, isFull: true, month: 6, night: night, day: day, napCount: naps,
                      bedtimeOffset: 0, awake: 570)
    }

    private func snapshot(_ history: [DayRhythm.Day], from: Date? = nil) -> DayRhythmContent.Snapshot {
        let first = DayRhythmContent.monthStart(from ?? today, calendar: appCalendar)
        let reading = DayRhythm.read(history, from: first, through: today, today: today, calendar: calendar)
        return DayRhythmContent.Snapshot(months: [first], today: today, reading: reading)
    }

    // MARK: - The count of full days still to log

    /// From an empty store, a full day each day: the card stands four days
    /// and counts 4, 3, 2, 1; on the fifth the first figure shows, on the
    /// fourth day.
    func testTheNotEnoughCardCountsTheDaysTheFirstFigureNeeds() {
        for logged in 0...3 {
            let snapshot = snapshot((1...max(1, logged)).prefix(logged).map { full(date($0)) })
            XCTAssertFalse(snapshot.hasFigure, "\(logged) full days")
            XCTAssertEqual(snapshot.daysToLog, 4 - logged, "\(logged) full days")
            XCTAssertFalse(snapshot.showsMoreDays)
        }
        let fifth = snapshot((1...4).map { full(date($0)) })
        XCTAssertTrue(fifth.hasFigure)
        if case .figure = fifth.state(of: date(1)) {} else { XCTFail("the fourth full day has a figure") }
    }

    func testNoRecordAndNoBabyCountFour() {
        XCTAssertEqual(snapshot([]).daysToLog, 4)
        let empty = DayRhythmContent.empty(now: today, calendar: calendar, months: appCalendar)
        XCTAssertEqual(empty.daysToLog, 4)
        XCTAssertFalse(empty.hasFigure)
        XCTAssertEqual(empty.months, [day(2026, 12, 1)])
    }

    /// Older figures on the calendar, then a gap: the line under the key
    /// counts the missing reference days plus the day that gets the figure,
    /// and is absent once nothing is missing.
    func testTheMoreDaysLineCountsLikeTheCardAndLeavesAtZero() {
        let older = (26...31).map { full(date($0)) }
        for recent in 0...3 {
            let snapshot = snapshot(older + (1...max(1, recent)).prefix(recent).map { full(date($0)) },
                                    from: date(40))
            XCTAssertTrue(snapshot.hasFigure, "r = \(recent)")
            XCTAssertEqual(snapshot.showsMoreDays, recent < 3, "r = \(recent)")
            if recent < 3 { XCTAssertEqual(snapshot.daysToLog, 4 - recent, "r = \(recent)") }
        }
    }

    // MARK: - The day review

    /// The review's figure, label, values, positions and ranges are the
    /// engine's for the same date, from its own reference days.
    func testTheReviewShowsTheEnginesFigures() {
        let nights = [600, 620, 580, 610, 640, 590, 605, 615, 560, 700]
        let history = nights.enumerated().map { full(date($0.offset + 1), night: $0.element, day: 150 + $0.offset * 7) }
        let reading = DayRhythm.read(history, from: date(1), through: date(1), today: today, calendar: calendar)
        let review = DayRhythmContent.review(reading.dates[0])!

        let byDate = Dictionary(uniqueKeysWithValues: history.map { ($0.date, $0) })
        let references = DayRhythm.references(before: date(1), byDate: byDate, calendar: calendar)
        let figure = DayRhythm.figure(of: byDate[date(1)]!, references: references)
        XCTAssertEqual(review.figure, figure.value)
        XCTAssertEqual(review.band, figure.band)
        XCTAssertEqual(review.referenceDays, 7)
        XCTAssertEqual(review.rows.map(\.metric), [.night, .day, .total])
        for (row, metric) in zip(review.rows, figure.metrics) {
            XCTAssertEqual(row.value, metric.value)
            XCTAssertEqual(row.position, metric.position)
            XCTAssertEqual(row.low, max(0, Int(metric.corridor.low.rounded(.up))))
            XCTAssertEqual(row.high, Int(metric.corridor.high.rounded(.down)))
        }
        // The night of the date reviewed, as logged.
        XCTAssertEqual(review.rows[0].value, 600)
    }

    func testADateWithoutAFigureHasNoReview() {
        let reading = DayRhythm.read([full(date(1)), full(date(2))], from: date(2), through: today, today: today,
                                     calendar: calendar)
        XCTAssertTrue(reading.dates.allSatisfy { DayRhythmContent.review($0) == nil })
    }

    // MARK: - The dates' states

    func testEachDateReadsItsState() {
        let snapshot = snapshot((1...5).map { full(date($0)) } + [full(date(8))])
        XCTAssertEqual(snapshot.state(of: today), .today)
        XCTAssertEqual(snapshot.state(of: DayRhythm.date(1, after: today, calendar: calendar)!), .later)
        XCTAssertEqual(snapshot.state(of: date(6)), .notFull)
        XCTAssertEqual(snapshot.state(of: date(5)), .tooFew)
        XCTAssertNotNil(snapshot.state(of: date(1)).band)
        // VoiceOver: today in the medication schedule's word, a figure with its band.
        XCTAssertEqual(DayRhythmContent.DateState.today.spoken, "medication.day_today".l)
        XCTAssertEqual(DayRhythmContent.DateState.notFull.spoken, "rhythm.day_rhythm.state_not_full".l)
        if case .figure(let figure) = snapshot.state(of: date(1)) {
            XCTAssertEqual(snapshot.state(of: date(1)).spoken,
                           String(format: "rhythm.day_rhythm.a11y_value_fmt".l, figure.band.words, figure.value))
        } else {
            XCTFail("date 1 has no figure")
        }
    }

    // MARK: - The reach and the month

    func testTheReachRunsFromTheFirstRecordsMonthAtMostTheOneHolding120Dates() {
        XCTAssertEqual(DayRhythmContent.months(firstRecord: nil, today: today, calendar: appCalendar),
                       [day(2026, 12, 1)])
        XCTAssertEqual(DayRhythmContent.months(firstRecord: day(2026, 11, 28), today: today, calendar: appCalendar),
                       [day(2026, 11, 1), day(2026, 12, 1)])
        // 120 dates through 9 December begin on 12 August.
        let far = DayRhythmContent.months(firstRecord: day(2026, 1, 3), today: today, calendar: appCalendar)
        XCTAssertEqual(far.first, day(2026, 8, 1))
        XCTAssertEqual(far.count, 5)
        XCTAssertEqual(DayRhythmContent.months(firstRecord: day(2026, 8, 12), today: day(2026, 12, 9),
                                               calendar: appCalendar).first, day(2026, 8, 1))
    }

    /// Monday first in every language: December 2026 begins on a Tuesday,
    /// February 2027 on a Monday and fills four rows.
    func testTheGridStartsOnMonday() {
        XCTAssertEqual(DayRhythmContent.leadingPlaces(of: day(2026, 12, 1), calendar: appCalendar), 1)
        XCTAssertEqual(DayRhythmContent.leadingPlaces(of: day(2027, 2, 1), calendar: appCalendar), 0)
        XCTAssertEqual(DayRhythmContent.dates(of: day(2027, 2, 1), calendar: appCalendar).count, 28)
        XCTAssertEqual(DayRhythmContent.weekdaySymbols(calendar: appCalendar), ["M", "T", "W", "T", "F", "S", "S"])
    }

    /// A month the clocks change in still has one date per day, each at its
    /// own midnight.
    func testAMonthTheClocksChangeInHasEachDateOnce() {
        var berlin = appCalendar
        berlin.timeZone = TimeZone(identifier: "Europe/Berlin")!
        let march = berlin.date(from: DateComponents(year: 2027, month: 3, day: 1))!
        let dates = DayRhythmContent.dates(of: march, calendar: berlin)
        XCTAssertEqual(dates.count, 31)
        XCTAssertTrue(dates.allSatisfy { berlin.startOfDay(for: $0) == $0 })
        XCTAssertEqual(Set(dates.map { berlin.component(.day, from: $0) }).count, 31)
    }

    /// A corridor of 590.5…630.5 (four reference days) shows 591–630: 631,
    /// which the engine calls longer, is past the range shown, and 591 inside it.
    func testTheRangeShownIsTheCorridorInwardToWholeMinutes() throws {
        let corridor = DayRhythm.corridor([600, 601, 620, 640])
        XCTAssertEqual(corridor.low, 590.5)
        XCTAssertEqual(corridor.high, 630.5)
        let metrics = [631, 591, 1].enumerated().map { index, value in
            DayRhythm.MetricReading(metric: DayRhythm.Metric.allCases[index], value: value, corridor: corridor,
                                    position: corridor.position(value))
        }
        let reading = DayRhythm.DateReading(date: today, referenceDays: 4,
                                            verdict: .figure(.init(value: 70, band: .littleDifferent, metrics: metrics)))
        let rows = try XCTUnwrap(DayRhythmContent.review(reading)).rows
        XCTAssertEqual(rows.map(\.low), [591, 591, 591])
        XCTAssertEqual(rows.map(\.high), [630, 630, 630])
        XCTAssertEqual(rows.map(\.position), [.longer, .within, .shorter])
        for row in rows {
            XCTAssertEqual(row.position == .within, (row.low ... row.high).contains(row.value))
        }
    }

    /// Where the clocks change at midnight (Santiago, 6 September 2026), the
    /// date begins at 01:00; the month still has each date once, at its midnight.
    func testAMonthWhoseClocksChangeAtMidnightHasEachDateOnce() {
        var santiago = appCalendar
        santiago.timeZone = TimeZone(identifier: "America/Santiago")!
        let september = santiago.date(from: DateComponents(year: 2026, month: 9, day: 1))!
        let dates = DayRhythmContent.dates(of: september, calendar: santiago)
        XCTAssertEqual(dates.count, 30)
        XCTAssertTrue(dates.allSatisfy { santiago.startOfDay(for: $0) == $0 })
        XCTAssertEqual(dates.map { santiago.component(.day, from: $0) }, Array(1 ... 30))
        XCTAssertEqual(santiago.component(.hour, from: dates[5]), 1)
        XCTAssertEqual(DayRhythmContent.leadingPlaces(of: september, calendar: santiago), 1)
        let late = santiago.date(from: DateComponents(year: 2026, month: 9, day: 6, hour: 15))!
        XCTAssertEqual(DayRhythmContent.monthStart(late, calendar: santiago), september)
    }

    func testTheListFormIsTheMonthsDatesNewestFirstUpToToday() {
        let dates = DayRhythmContent.listDates(of: day(2026, 12, 1), today: today, calendar: appCalendar)
        XCTAssertEqual(dates.count, 9)
        XCTAssertEqual(dates.first, today)
        XCTAssertEqual(dates.last, day(2026, 12, 1))
    }
}
