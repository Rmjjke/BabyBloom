import XCTest
@testable import BabyBloom

/// Sleep trends (`SleepTrends`): each period's points on the real calendar,
/// full days only with a gap never 0, the thresholds, the period's average,
/// the usual range by the corrected age per date, the same figure Days and
/// Day rhythm show, and the time the read takes.
final class SleepTrendsTests: XCTestCase {

    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }()

    /// Wednesday 9 December 2026.
    private var today: Date { day(2026, 12, 9) }
    private var now: Date { at(today, 14 * 60) }

    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }
    private func date(_ back: Int, from today: Date? = nil) -> Date {
        calendar.date(byAdding: .day, value: -back, to: today ?? self.today)!
    }
    private func at(_ date: Date, _ minutes: Int) -> Date { calendar.date(byAdding: .minute, value: minutes, to: date)! }

    private func full(_ date: Date, night: Int = 600, day: Int = 180, naps: Int = 3, awake: Int = 570,
                      month: Int = 6, isFull: Bool = true) -> DayRhythm.Day {
        DayRhythm.Day(date: date, isFull: isFull, month: month, night: night, day: day, napCount: naps,
                      bedtimeOffset: 0, awake: awake)
    }

    private func read(_ history: [DayRhythm.Day], _ period: SleepTrends.Period, today: Date? = nil,
                      month: Int = 6) -> SleepTrends.Reading {
        SleepTrends.read(history, period: period, today: today ?? self.today, calendar: calendar) { _ in month }
    }

    private func cards(_ reading: SleepTrends.Reading, file: StaticString = #filePath,
                       line: UInt = #line) -> [SleepTrends.Card] {
        guard case .cards(let cards) = reading else {
            XCTFail("expected cards, got \(reading)", file: file, line: line)
            return []
        }
        return cards
    }

    private func card(_ reading: SleepTrends.Reading, _ metric: SleepTrends.Metric) -> SleepTrends.Card? {
        cards(reading).first { $0.metric == metric }
    }

    private func baby(months: Int = 8, gestationalWeeks: Int? = nil) -> SleepBabyTerms {
        SleepBabyTerms(birthDate: calendar.date(byAdding: .month, value: -months, to: today)!,
                       gestationalWeeks: gestationalWeeks, wakeMinutes: 420, bedtimeMinutes: nil, napCountManual: nil)
    }

    /// Dates `back`…1 woken at `wake`, with naps every `window` minutes awake
    /// and the night starting at `nightStart` minutes after the date's
    /// midnight (over 1440 after it), plus the night filed on today.
    private func records(back: Int, wake: Int = 420, nightStart: Int = 19 * 60 + 30,
                         window: Int = 150) -> [SleepPiece] {
        var pieces: [SleepPiece] = []
        for back in (1...back).reversed() {
            let morning = date(back)
            pieces.append(SleepPiece(start: at(date(back + 1), nightStart), end: at(morning, wake), type: .night))
            var clock = wake
            while nightStart - clock > window + 60 {
                clock += window
                pieces.append(SleepPiece(start: at(morning, clock), end: at(morning, clock + 60), type: .nap))
                clock += 60
            }
        }
        pieces.append(SleepPiece(start: at(date(1), nightStart), end: at(today, wake), type: .night))
        return pieces
    }

    // MARK: - The periods on the calendar

    func testWeekAndMonthAreTheDatesEndingYesterday() {
        let history = (1...30).map { full(date($0)) }
        let week = cards(read(history, .week))[0].points
        XCTAssertEqual(week.map(\.start), (1...7).reversed().map { date($0) })
        XCTAssertTrue(week.allSatisfy { $0.span == .day && $0.start == $0.last })
        let month = cards(read(history, .month))[0].points
        XCTAssertEqual(month.map(\.start), (1...30).reversed().map { date($0) })
    }

    func testSixMonthsIsTwentySixMondayWeeksEndingWithYesterdaysWeek() {
        let points = cards(read((1...200).map { full(date($0)) }, .sixMonths))[0].points
        XCTAssertEqual(points.count, 26)
        XCTAssertTrue(points.allSatisfy { calendar.component(.weekday, from: $0.start) == 2 && $0.span == .week })
        // Yesterday is Tuesday 8 December: its week runs 7–13 December.
        XCTAssertEqual(points.last?.start, day(2026, 12, 7))
        XCTAssertEqual(points.last?.last, day(2026, 12, 13))
        XCTAssertEqual(points.first?.start, day(2026, 6, 15))
    }

    func testTheLastWeekHoldsOnlyTheDatesUpToYesterday() {
        // Today Monday 14 December: yesterday is Sunday, its week is whole.
        let monday = day(2026, 12, 14)
        let sunday = cards(read((1...60).map { full(date($0, from: monday)) }, .sixMonths, today: monday))[0]
        XCTAssertEqual(sunday.points.last?.start, day(2026, 12, 7))
        XCTAssertEqual(sunday.points.last?.fullDays, 7)
        // Today Tuesday 8 December: yesterday's week holds Monday alone, too thin to show.
        let tuesday = day(2026, 12, 8)
        let thin = cards(read((1...60).map { full(date($0, from: tuesday)) }, .sixMonths, today: tuesday))[0]
        XCTAssertEqual(thin.points.last?.start, day(2026, 12, 7))
        XCTAssertEqual(thin.points.last?.fullDays, 1)
        XCTAssertNil(thin.points.last?.value)
    }

    func testYearIsTwelveMonthsEndingThisMonthAcrossTheYear() {
        let january = day(2027, 1, 15)
        let points = cards(read((1...400).map { full(date($0, from: january)) }, .year, today: january))[0].points
        XCTAssertEqual(points.count, 12)
        XCTAssertEqual(points.first?.start, day(2026, 2, 1))
        XCTAssertEqual(points.first?.last, day(2026, 2, 28))
        XCTAssertEqual(points.last?.start, day(2027, 1, 1))
        XCTAssertEqual(points.last?.last, day(2027, 1, 31))
        // December has 31 full days; this January has 14 up to yesterday.
        XCTAssertEqual(points[10].fullDays, 31)
        XCTAssertEqual(points[11].fullDays, 14)
        XCTAssertTrue(points.allSatisfy { $0.span == .month })
    }

    func testADaylightSavingDateIsOnePoint() {
        // Europe's 2026 changes (29 March, 25 October) and the US's (8 March, 1 November), each in its own zone.
        let cases: [(zone: String, days: [(Int, Int)])] = [
            ("Europe/Berlin", [(3, 31), (10, 27)]),
            ("America/New_York", [(3, 10), (11, 3)]),
        ]
        for (zone, days) in cases {
            var zoned = Calendar(identifier: .gregorian)
            zoned.timeZone = TimeZone(identifier: zone)!
            for (month, dayOfMonth) in days {
                let today = zoned.date(from: DateComponents(year: 2026, month: month, day: dayOfMonth))!
                let history = (1...30).map { back in
                    full(zoned.date(byAdding: .day, value: -back, to: today)!)
                }
                guard case .cards(let cards) = SleepTrends.read(history, period: .week, today: today,
                                                                calendar: zoned, month: { _ in 6 }) else {
                    return XCTFail("\(zone) \(month)/\(dayOfMonth): no cards")
                }
                let points = cards[0].points
                XCTAssertEqual(points.count, 7, "\(zone)")
                XCTAssertEqual(Set(points.map(\.start)).count, 7, "\(zone)")
                XCTAssertTrue(points.allSatisfy { $0.start == zoned.startOfDay(for: $0.start) }, "\(zone)")
                XCTAssertTrue(points.allSatisfy { $0.value != nil }, "\(zone): a clock change left a gap")
            }
        }
    }

    func testTheFirstDateIsTheYearViewsFirstMonth() {
        XCTAssertEqual(SleepTrends.firstDate(today: today, calendar: calendar), day(2026, 1, 1))
        XCTAssertEqual(SleepTrends.fetchStart(now: now, calendar: calendar),
                       day(2026, 1, 1).addingTimeInterval(-SleepDays.lookBack))
    }

    // MARK: - Full days only

    /// The source's fault: a day not logged in full read as 0 and pulled the
    /// average down. It is a gap, and no average holds it.
    func testADayNotFullIsAGapNeverZeroAndLeftOutOfTheAverage() {
        let history = [full(date(5), night: 600), full(date(4), night: 120, isFull: false),
                       full(date(3), night: 660), full(date(2), night: 0, day: 0, naps: 0, awake: 0, isFull: false),
                       full(date(1), night: 540)]
        let night = card(read(history, .week), .night)!
        XCTAssertEqual(night.points.map(\.value), [nil, nil, 600, nil, 660, nil, 540])
        XCTAssertEqual(night.average, 600)
        XCTAssertEqual(night.fullDays, 3)
    }

    func testUnderThreeFullDaysInThePeriodIsNotEnough() {
        XCTAssertEqual(read([full(date(1)), full(date(3))], .week), .notEnough(fullDays: 2))
        XCTAssertEqual(read([], .year), .notEnough(fullDays: 0))
        XCTAssertEqual(cards(read([full(date(1)), full(date(3)), full(date(7))], .week)).count, 5)
        // An eighth date back is outside the week.
        XCTAssertEqual(read([full(date(1)), full(date(3)), full(date(8))], .week), .notEnough(fullDays: 2))
        XCTAssertEqual(SleepTrends.minFullDaysPerPeriod, 3)
    }

    func testAWeekShowsWithThreeFullDays() {
        // Week of 23–29 November: two full days; 30 November – 6 December: three.
        let history = [full(day(2026, 11, 23)), full(day(2026, 11, 25)),
                       full(day(2026, 11, 30), night: 500), full(day(2026, 12, 2), night: 600),
                       full(day(2026, 12, 4), night: 700)]
        let night = card(read(history, .sixMonths), .night)!
        let thin = night.points.first { $0.start == day(2026, 11, 23) }!
        let shown = night.points.first { $0.start == day(2026, 11, 30) }!
        XCTAssertNil(thin.value)
        XCTAssertEqual(thin.fullDays, 2)
        XCTAssertEqual(shown.value, 600)
        // The average holds all five full days, the thin week's two included.
        XCTAssertEqual(night.fullDays, 5)
        XCTAssertEqual(night.average, (600 + 600 + 500 + 600 + 700) / 5)
        XCTAssertEqual(SleepTrends.minFullDaysPerWeek, 3)
    }

    func testAMonthShowsWithTenFullDays() {
        let october = (1...9).map { full(day(2026, 10, $0)) }
        let november = (1...10).map { full(day(2026, 11, $0)) }
        let points = card(read(october + november, .year), .total)!.points
        XCTAssertNil(points.first { $0.start == day(2026, 10, 1) }!.value)
        XCTAssertEqual(points.first { $0.start == day(2026, 11, 1) }!.value, 780)
        XCTAssertEqual(SleepTrends.minFullDaysPerMonth, 10)
    }

    // MARK: - The five metrics

    func testEachMetricReadsItsFigureFromTheDay() {
        let history = (1...3).map { full(date($0), night: 600, day: 150, naps: 2, awake: 600) }
        let byMetric = Dictionary(uniqueKeysWithValues: cards(read(history, .week)).map { ($0.metric, $0.average) })
        XCTAssertEqual(byMetric, [.total: 750, .night: 600, .day: 150, .naps: 2, .awake: 600])
        XCTAssertEqual(cards(read(history, .week)).map(\.metric), [.total, .night, .day, .naps, .awake])
    }

    func testANapAverageKeepsItsFraction() {
        let history = [full(date(1), naps: 2), full(date(2), naps: 3), full(date(3), naps: 2)]
        XCTAssertEqual(card(read(history, .week), .naps)!.average, 7.0 / 3, accuracy: 1e-9)
    }

    /// Time awake: from the morning wake to the night start, the naps out.
    func testTimeAwakeIsTheSumOfTheDaysWindows() {
        let history = SleepTrends.history(records(back: 10), baby: baby(), now: now, calendar: calendar)
        let yesterday = history.first { $0.date == date(1) }!
        XCTAssertTrue(yesterday.isFull)
        // 07:00 to 19:30 is 750 minutes; three naps of an hour.
        XCTAssertEqual(yesterday.awake, 750 - 180)
        XCTAssertEqual(yesterday.day, 180)
    }

    func testTheUsualRangeOfTimeAwakeIsADayLessTheTotalSleepRange() {
        let row = DayRhythm.row(month: 6)
        XCTAssertEqual(SleepTrends.Metric.awake.usualRange(row),
                       Double(1440 - row.totalHours.upperBound * 60)...Double(1440 - row.totalHours.lowerBound * 60))
        for month in 0...SleepUsualTable.lastMonth {
            guard let row = SleepUsualTable.row(month: month) else { continue }
            XCTAssertGreaterThanOrEqual(SleepTrends.Metric.awake.usualRange(row).lowerBound, 0, "month \(month)")
        }
    }

    /// Repeating days woken at 07:00 with `naps` naps of 45 min and `awake`
    /// minutes of windows (the first window takes the remainder), the night
    /// running to the next 07:00 with no waking.
    private func days(back: Int, awake: Int, naps: Int) -> [SleepPiece] {
        let wake = 420, nap = 45, window = awake / (naps + 1)
        let nightStart = wake + awake + naps * nap
        var pieces: [SleepPiece] = []
        for back in (1...back).reversed() {
            let morning = date(back)
            pieces.append(SleepPiece(start: at(date(back + 1), nightStart), end: at(morning, wake), type: .night))
            var clock = wake + awake - window * naps
            for _ in 0..<naps {
                pieces.append(SleepPiece(start: at(morning, clock), end: at(morning, clock + nap), type: .nap))
                clock += nap + window
            }
        }
        pieces.append(SleepPiece(start: at(date(1), nightStart), end: at(today, wake), type: .night))
        return pieces
    }

    /// A full day with its total on either edge of the total band and no night
    /// waking sits on the matching edge of the time-awake band: the two cards
    /// never disagree about the same day.
    func testADayOnTheTotalBandsEdgesIsInsideTheAwakeBand() throws {
        let baby = baby()
        let row = DayRhythm.row(month: baby.month(on: date(1)))
        for total in [row.totalHours.lowerBound * 60, row.totalHours.upperBound * 60] {
            let history = SleepTrends.history(days(back: 10, awake: 1440 - total, naps: row.naps.lowerBound),
                                              baby: baby, now: now, calendar: calendar)
            let yesterday = try XCTUnwrap(history.first { $0.date == date(1) })
            XCTAssertTrue(yesterday.isFull, "total \(total)")
            XCTAssertEqual(yesterday.total, total)
            XCTAssertEqual(yesterday.awake, 1440 - total)
            XCTAssertTrue(SleepTrends.Metric.total.usualRange(row).contains(Double(yesterday.total)), "total \(total)")
            XCTAssertTrue(SleepTrends.Metric.awake.usualRange(row).contains(Double(yesterday.awake)), "total \(total)")
        }
    }

    // MARK: - The usual range by the age

    func testADayPointReadsItsOwnDatesAge() {
        let history = [full(date(3), month: 5), full(date(2), month: 6), full(date(1), month: 6)]
        let night = card(read(history, .week), .night)!
        XCTAssertEqual(night.points.first { $0.start == date(3) }!.usual,
                       SleepTrends.Metric.night.usualRange(DayRhythm.row(month: 5)))
        XCTAssertEqual(night.points.first { $0.start == date(1) }!.usual,
                       SleepTrends.Metric.night.usualRange(DayRhythm.row(month: 6)))
        XCTAssertNotEqual(DayRhythm.row(month: 5).night, DayRhythm.row(month: 6).night)
    }

    func testAWeekPointReadsItsMiddleDatesAgeHeldToYesterday() {
        // 30 November – 6 December: Monday to Wednesday at 3 months, Thursday (the middle) at 4,
        // Friday on at 6, so neither the first nor the last date passes.
        let history = (0..<7).map { offset in
            full(calendar.date(byAdding: .day, value: offset, to: day(2026, 11, 30))!,
                 month: offset < 3 ? 3 : offset == 3 ? 4 : 6)
        }
        let week = card(read(history, .sixMonths, month: 9), .day)!.points.first { $0.start == day(2026, 11, 30) }!
        XCTAssertEqual(week.usual, SleepTrends.Metric.day.usualRange(DayRhythm.row(month: 4)))
        // Today Tuesday 8 December: yesterday's week, 7–13 December, holds Monday alone, so its band reads Monday's age.
        let tuesday = day(2026, 12, 8)
        let last = card(read(history + [full(day(2026, 12, 7), month: 5)], .sixMonths, today: tuesday, month: 9),
                        .day)!.points.last!
        XCTAssertEqual(last.usual, SleepTrends.Metric.day.usualRange(DayRhythm.row(month: 5)))
    }

    func testAMonthPointReadsItsMiddleDatesAge() {
        // November 2026: the 1st–14th at 3 months, the 15th (the middle of 30 dates) at 4, the rest at 6.
        let history = (1...30).map { dayOfMonth in
            full(day(2026, 11, dayOfMonth), month: dayOfMonth < 15 ? 3 : dayOfMonth == 15 ? 4 : 6)
        }
        let november = card(read(history, .year, month: 9), .day)!.points.first { $0.start == day(2026, 11, 1) }!
        XCTAssertEqual(november.usual, SleepTrends.Metric.day.usualRange(DayRhythm.row(month: 4)))
        XCTAssertNotEqual(DayRhythm.row(month: 4).daySleep, DayRhythm.row(month: 6).daySleep)
    }

    /// The source's fault: a label by the age from birth for a baby born early.
    func testAPretermBabyReadsTheCorrectedAge() {
        let preterm = baby(months: 8, gestationalWeeks: 32)
        let history = SleepTrends.history(records(back: 10), baby: preterm, now: now, calendar: calendar)
        let corrected = preterm.month(on: date(1))
        XCTAssertLessThan(corrected, 8)
        XCTAssertEqual(history.first { $0.date == date(1) }?.month, corrected)
        let reading = SleepTrends.read(history, period: .week, today: today, calendar: calendar) { preterm.month(on: $0) }
        XCTAssertEqual(card(reading, .total)!.points.last!.usual,
                       SleepTrends.Metric.total.usualRange(DayRhythm.row(month: corrected)))
    }

    // MARK: - One figure on three surfaces

    /// The source's fault: a night after midnight counted on two dates.
    func testANightAfterMidnightIsCountedOnceOnItsMorningsDate() {
        // Every night 00:30 to 07:00: 390 minutes, filed on its own date.
        let history = SleepTrends.history(records(back: 10, nightStart: 24 * 60 + 30), baby: baby(), now: now,
                                          calendar: calendar)
        let night = card(SleepTrends.read(history, period: .week, today: today, calendar: calendar) { _ in 8 },
                         .night)!
        XCTAssertEqual(night.points.map(\.value), Array(repeating: 390, count: 7))
    }

    func testTheSameDayGivesTheSameFigureInDaysDayRhythmAndTrends() {
        let pieces = records(back: 20)
        let target = date(1)
        let feed = SleepDayFeed.read(pieces, firstRecord: pieces.map(\.start).min(), baby: baby(), access: .premium,
                                     now: now, calendar: calendar)
        guard case .full(let feedDay)? = feed.rows.first(where: { $0.date == target })?.kind else {
            return XCTFail("the feed reads the date as full")
        }
        let rhythm = DayRhythm.read(pieces, baby: baby(), from: target, through: target, now: now, calendar: calendar)
        guard case .figure(let figure)? = rhythm.dates.first?.verdict else {
            return XCTFail("Day rhythm gives the date a figure")
        }
        let rhythmValue = { (metric: DayRhythm.Metric) in figure.metrics.first { $0.metric == metric }!.value }
        let history = SleepTrends.history(pieces, baby: baby(), now: now, calendar: calendar)
        let trends = cards(SleepTrends.read(history, period: .week, today: today, calendar: calendar) { _ in 8 })
        let trend = { (metric: SleepTrends.Metric) in
            trends.first { $0.metric == metric }!.points.first { $0.start == target }!.value.map { Int($0) }
        }
        XCTAssertEqual(feedDay.total, rhythmValue(.total))
        XCTAssertEqual(trend(.total), feedDay.total)
        XCTAssertEqual(feedDay.night, rhythmValue(.night))
        XCTAssertEqual(trend(.night), feedDay.night)
        XCTAssertEqual(feedDay.day, rhythmValue(.day))
        XCTAssertEqual(trend(.day), feedDay.day)
        XCTAssertEqual(feedDay.total, 690 + 180)
        // The day review shows the same date's values and the same figure.
        let review = DayRhythmContent.review(rhythm.dates[0])!
        XCTAssertEqual(review.figure, figure.value)
        XCTAssertEqual(review.rows.map(\.value), [feedDay.night, feedDay.day, feedDay.total])
    }

    // MARK: - The time

    /// One reading of the history for all four periods, nothing stored: 120
    /// and 365 dates of records both read in time.
    func testTheReadOfEveryPeriodStaysInTime() {
        for back in [120, 365] {
            let pieces = records(back: back)
            let babyTerms = baby()
            func readAll() -> [SleepTrends.Reading] {
                let history = SleepTrends.history(pieces, baby: babyTerms, now: now, calendar: calendar)
                return SleepTrends.Period.allCases.map {
                    SleepTrends.read(history, period: $0, today: today, calendar: calendar) { babyTerms.month(on: $0) }
                }
            }
            _ = readAll()
            let clock = ContinuousClock()
            var readings: [SleepTrends.Reading] = []
            let elapsed = clock.measure { readings = readAll() }
            let ms = Double(elapsed.components.attoseconds) / 1e15 + Double(elapsed.components.seconds) * 1000
            print("SleepTrends \(back) dates of records: \(Int(ms.rounded())) ms")
            XCTAssertEqual(readings.count, 4)
            XCTAssertTrue(readings.allSatisfy { if case .cards = $0 { true } else { false } })
            // A Debug build on a simulator; the limit leaves room for a slow Mac.
            XCTAssertLessThan(ms, 250, "\(back) dates")
        }
    }

    func testTheFirstPeriodIsMonth() {
        XCTAssertEqual(SleepTrends.Period.initial, .month)
        XCTAssertEqual(SleepTrends.Period.allCases, [.week, .month, .sixMonths, .year])
    }
}
