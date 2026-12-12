import XCTest
@testable import BabyBloom

/// Day rhythm (`DayRhythm`): the figure, its corridor and bands, the dates'
/// reference days, the chronic note and the pattern cards.
final class DayRhythmTests: XCTestCase {

    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }()

    /// Wednesday 9 December 2026.
    private var today: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 9))! }

    private func date(_ back: Int) -> Date { calendar.date(byAdding: .day, value: -back, to: today)! }

    private func day(_ back: Int, full: Bool = true, night: Int = 600, day: Int = 180, naps: Int = 3,
                     month: Int = 6, bedtimeOffset: Int? = 0) -> DayRhythm.Day {
        DayRhythm.Day(date: date(back), isFull: full, month: month, night: night, day: day, napCount: naps,
                      bedtimeOffset: bedtimeOffset)
    }

    private func read(_ days: [DayRhythm.Day], from: Int = 0, through: Int = 0) -> DayRhythm.Reading {
        DayRhythm.read(days, from: date(from), through: date(through), today: today, calendar: calendar)
    }

    private func verdict(_ reading: DayRhythm.Reading, _ back: Int) -> DayRhythm.Verdict? {
        reading.dates.first { $0.date == date(back) }?.verdict
    }

    // MARK: The corridor

    func testTheHalfWidthIsOneAndAHalfSpreadsBetweenTwentyAndSeventyFiveMinutes() {
        // Identical days: no spread, the 20-minute floor.
        XCTAssertEqual(DayRhythm.corridor([600, 600, 600]), .init(median: 600, halfWidth: 20))
        // Spread 10 → 15, raised to 20.
        XCTAssertEqual(DayRhythm.corridor([600, 610, 620]).halfWidth, 20)
        // Spread 20 → 30, as it is.
        XCTAssertEqual(DayRhythm.corridor([600, 620, 640]), .init(median: 620, halfWidth: 30))
        // Spread 100 → 150, cut to 75.
        XCTAssertEqual(DayRhythm.corridor([0, 100, 200]), .init(median: 100, halfWidth: 75))
    }

    /// The spread is the median of the distances from the median, unscaled.
    func testTheSpreadIsTheUnscaledMedianAbsoluteDeviation() {
        XCTAssertEqual(DayRhythm.median([4, 1, 3, 2]), 2.5)
        XCTAssertEqual(DayRhythm.mad([1, 2, 3, 4]), 1)
        XCTAssertEqual(DayRhythm.mad([600, 640, 600, 610, 1000]), 10)
    }

    func testAValueOnTheEdgeIsWithinAndAMinuteOutIsNot() {
        let corridor = DayRhythm.Corridor(median: 600, halfWidth: 20)
        XCTAssertEqual(corridor.position(580), .within)
        XCTAssertEqual(corridor.position(620), .within)
        XCTAssertEqual(corridor.position(579), .shorter)
        XCTAssertEqual(corridor.position(621), .longer)
        XCTAssertEqual(corridor.distance(600), 0)
        XCTAssertEqual(corridor.distance(579), 1)
        XCTAssertEqual(corridor.distance(650), 30)
    }

    // MARK: Points, weights, bands

    func testThePointsFallFromAHundredToSixtyAtAnHourAndToTwentyAtTwoHours() {
        let expected: [(Double, Double)] = [(0, 100), (30, 80), (60, 60), (90, 40), (120, 20), (121, 20), (300, 20)]
        for (distance, points) in expected {
            XCTAssertEqual(DayRhythm.points(distance: distance), points, accuracy: 1e-9, "\(distance) min")
        }
    }

    /// One metric at 20 points and the others at 100 shows each weight.
    func testTheNightWeighsFortyFiveTheDayThirtyTheTotalTwentyFive() {
        XCTAssertEqual(DayRhythm.figure(night: 20, day: 100, total: 100), 64)
        XCTAssertEqual(DayRhythm.figure(night: 100, day: 20, total: 100), 76)
        XCTAssertEqual(DayRhythm.figure(night: 100, day: 100, total: 20), 80)
        XCTAssertEqual(DayRhythm.figure(night: 100, day: 100, total: 100), 100)
        XCTAssertEqual(DayRhythm.figure(night: 20, day: 20, total: 20), 20)
    }

    /// The weighted sum rounds halves up, the points unrounded before it.
    func testTheFigureRoundsHalvesUp() {
        XCTAssertEqual(DayRhythm.figure(night: 100, day: 35, total: 100), 81)  // 80.5
        XCTAssertEqual(DayRhythm.figure(night: 100, day: 100, total: 22), 81)  // 80.5
        XCTAssertEqual(DayRhythm.figure(night: 100, day: 100, total: 21), 80)  // 80.25
        // 63.5 exactly, summed in floating point as 63.4999…
        XCTAssertEqual(DayRhythm.figure(night: DayRhythm.points(distance: 1), day: DayRhythm.points(distance: 81),
                                        total: 20), 64)
    }

    func testTheThreeBands() {
        XCTAssertEqual(DayRhythm.band(100), .close)
        XCTAssertEqual(DayRhythm.band(80), .close)
        XCTAssertEqual(DayRhythm.band(79), .littleDifferent)
        XCTAssertEqual(DayRhythm.band(60), .littleDifferent)
        XCTAssertEqual(DayRhythm.band(59), .noticeablyDifferent)
        XCTAssertEqual(DayRhythm.band(20), .noticeablyDifferent)
    }

    // MARK: Dates and reference days

    func testNoFigureUnderThreeReferenceDays() {
        let reading = read((1...4).map { day($0) }, from: 4)
        XCTAssertEqual(reading.dates.map(\.referenceDays), [0, 1, 2, 3, 4])
        XCTAssertEqual(reading.dates.prefix(3).map(\.verdict), Array(repeating: .tooFewReferenceDays, count: 3))
        guard case .figure = verdict(reading, 1) else { return XCTFail("the fourth full day has three reference days") }
        XCTAssertEqual(verdict(reading, 0), .notFull, "today is never full")
        XCTAssertEqual(reading.daysToGo, 0)
    }

    func testTodaysCountIsThreeLessItsReferenceDays() {
        XCTAssertEqual(read([]).daysToGo, 3)
        XCTAssertEqual(read([day(1)]).daysToGo, 2)
        XCTAssertEqual(read([day(1), day(2)]).daysToGo, 1)
        XCTAssertEqual(read([day(1), day(2), day(3, full: false)]).daysToGo, 1)
        XCTAssertEqual(read([day(1), day(2), day(14)]).daysToGo, 0)
        XCTAssertEqual(read([day(1), day(2), day(15)]).daysToGo, 1, "15 dates back is outside the window")
    }

    /// The latest 7 full days of the 14 dates before, oldest first.
    func testTheReferenceDaysAreTheLatestSevenFullDaysOfTheFourteenDatesBefore() {
        let days = (1...12).map { day($0, full: $0 != 3) } + [day(20)]
        let byDate = Dictionary(uniqueKeysWithValues: days.map { ($0.date, $0) })
        let references = DayRhythm.references(before: today, byDate: byDate, calendar: calendar)
        XCTAssertEqual(references.map(\.date), [8, 7, 6, 5, 4, 2, 1].map(date))
    }

    func testADateNotLoggedInFullHasNoFigure() {
        let reading = read((1...8).map { day($0, full: $0 != 1) }, from: 1, through: 1)
        XCTAssertEqual(reading.dates, [.init(date: date(1), referenceDays: 7, verdict: .notFull)])
        XCTAssertEqual(read((2...8).map { day($0) }, from: 1, through: 1).dates.first?.verdict, .notFull,
                       "a date with no records")
    }

    func testTheFigureReadsEachMetricAgainstItsOwnCorridor() {
        let reading = read((2...8).map { day($0) } + [day(1, night: 600, day: 100)], from: 1, through: 1)
        guard case .figure(let figure) = verdict(reading, 1) else { return XCTFail("no figure") }
        XCTAssertEqual(figure.metrics.map(\.metric), [.night, .day, .total])
        XCTAssertEqual(figure.metrics.map(\.value), [600, 100, 700])
        XCTAssertEqual(figure.metrics.map(\.position), [.within, .shorter, .shorter])
        XCTAssertEqual(figure.metrics.map(\.corridor.median), [600, 180, 780])
        // Day 60 min under its corridor's edge (160) → 60; total 60 under 760 → 60.
        XCTAssertEqual(figure.value, 78)  // 45 + 18 + 15
        XCTAssertEqual(figure.band, .littleDifferent)
    }

    // MARK: The chronic note

    private var row6: SleepUsualRow { DayRhythm.row(month: 6) }

    /// Night under the age's range, day and total within it.
    private func shortNight(_ back: Int, full: Bool = true) -> DayRhythm.Day {
        day(back, full: full, night: row6.night.lowerBound - 30, day: row6.usualDay + 60)
    }

    private func usual(_ back: Int) -> DayRhythm.Day { day(back, night: row6.usualNight, day: row6.usualDay) }

    func testTheUsualDaysAndTheShortNightsSitWhereTheTestsNeedThem() {
        let total = DayRhythm.usualRange(.total, row: row6)
        XCTAssert(total.contains(usual(1).total))
        XCTAssert(total.contains(shortNight(1).total), "the short night's total is within the age's range")
        XCTAssert(row6.daySleep.contains(shortNight(1).day))
    }

    func testTheChronicNoteNeedsThreeFullDaysInARowEndingYesterday() {
        XCTAssertNil(read([shortNight(1), shortNight(2), usual(3)]).chronic, "two days")
        XCTAssertEqual(read([shortNight(1), shortNight(2), shortNight(3)]).chronic, .init(metric: .night, side: .below))
        XCTAssertNil(read([shortNight(1), shortNight(2, full: false), shortNight(3)]).chronic, "the middle day is not full")
        XCTAssertNil(read([shortNight(2), shortNight(3), shortNight(4)]).chronic, "yesterday has no records")
        XCTAssertEqual(read([shortNight(1), shortNight(2), shortNight(3), usual(4)]).chronic?.metric, .night)
    }

    func testTheChronicNoteChecksTheNightThenTheTotalThenTheDay() {
        let longNight = (1...3).map { day($0, night: row6.night.upperBound + 30, day: row6.daySleep.upperBound + 30) }
        XCTAssertEqual(read(longNight).chronic, .init(metric: .night, side: .above), "night and day both over")
        // The night on its range's edge, no naps: the total and the day are both under.
        let noDay = (1...3).map { day($0, night: row6.night.lowerBound, day: 0) }
        XCTAssertEqual(read(noDay).chronic, .init(metric: .total, side: .below))
        let shortDay = (1...3).map { day($0, night: row6.usualNight + 30, day: row6.daySleep.lowerBound - 10) }
        XCTAssert(DayRhythm.usualRange(.total, row: row6).contains(shortDay[0].total))
        XCTAssertEqual(read(shortDay).chronic, .init(metric: .day, side: .below))
        let mixed = [shortNight(1), shortNight(2), day(3, night: row6.night.upperBound + 30)]
        XCTAssertNil(read(mixed).chronic, "under twice and over once is no run")
    }

    /// Each date is judged by its own age: a night within the younger age's
    /// range breaks the run even though it is under yesterday's.
    func testTheChronicNoteJudgesEachDateByItsOwnAge() {
        let younger = DayRhythm.row(month: 5), older = row6
        XCTAssertLessThan(younger.night.lowerBound, older.night.lowerBound)
        func night(_ back: Int, _ minutes: Int, month: Int) -> DayRhythm.Day {
            day(back, night: minutes, day: DayRhythm.row(month: month).usualDay, month: month)
        }
        let under = older.night.lowerBound - 10
        XCTAssertEqual(read([night(1, under, month: 6), night(2, under, month: 6), night(3, under, month: 6)]).chronic,
                       .init(metric: .night, side: .below))
        XCTAssertNil(read([night(1, under, month: 6), night(2, under, month: 6),
                           night(3, younger.night.lowerBound, month: 5)]).chronic)
        XCTAssertEqual(read([night(1, under, month: 6), night(2, under, month: 6),
                             night(3, younger.night.lowerBound - 10, month: 5)]).chronic,
                       .init(metric: .night, side: .below))
        // Past the table, the last row.
        let last = DayRhythm.row(month: SleepUsualTable.lastMonth)
        XCTAssertEqual(read((1...3).map { night($0, last.night.lowerBound - 10, month: 40) }).chronic,
                       .init(metric: .night, side: .below))
    }

    func testEachChronicNoteHasItsKey() {
        let stems = [DayRhythm.Metric.night, .total, .day].flatMap { metric in
            [DayRhythm.Side.below, .above].map { DayRhythm.ChronicNote(metric: metric, side: $0).keyStem }
        }
        XCTAssertEqual(stems, ["night_short", "night_long", "total_short", "total_long", "day_short", "day_long"])
    }

    // MARK: Pattern cards

    private func patterns(_ days: [DayRhythm.Day]) -> [String] { read(days).patterns.map(\.keyStem) }

    private func week(naps: (Int) -> Int = { _ in 3 }, day daySleep: Int? = nil, bedtime: (Int) -> Int? = { _ in 0 },
                      month: Int = 6) -> [DayRhythm.Day] {
        (1...7).map {
            day($0, day: daySleep ?? DayRhythm.row(month: month).usualDay, naps: naps($0), month: month,
                bedtimeOffset: bedtime($0))
        }
    }

    func testPatternCardsNeedSevenFullDays() {
        let usualNaps = row6.naps.upperBound
        let six = week(naps: { _ in usualNaps + 2 }).filter { $0.date != date(4) }
        XCTAssertEqual(patterns(six), [])
        XCTAssertEqual(patterns(six + [day(10, naps: usualNaps + 2)]), ["naps_more"], "seven within 14 dates")
        XCTAssertEqual(patterns(six + [day(15, naps: usualNaps + 2)]), [], "the seventh is 15 dates back")
    }

    /// The mean must pass the band by half a nap: one odd day in seven is not a pattern.
    func testTheNapCardNeedsTheMeanHalfANapPastTheBand() {
        let upper = row6.naps.upperBound, lower = row6.naps.lowerBound
        XCTAssertGreaterThan(lower, 0)
        XCTAssertEqual(patterns(week(naps: { $0 == 1 ? upper + 1 : upper })), [], "one day in seven")
        XCTAssertEqual(patterns(week(naps: { $0 <= 3 ? upper + 1 : upper })), [], "mean upper + 3/7")
        XCTAssertEqual(patterns(week(naps: { $0 <= 4 ? upper + 1 : upper })), ["naps_more"], "mean upper + 4/7")
        XCTAssertEqual(patterns(week(naps: { $0 <= 3 ? lower - 1 : lower })), [], "mean lower − 3/7")
        XCTAssertEqual(patterns(week(naps: { $0 <= 4 ? lower - 1 : lower })), ["naps_fewer"], "mean lower − 4/7")
    }

    /// The mean of the 7 days against the age's usual day-sleep range: an
    /// edge raises nothing, a minute past it raises its card.
    func testTheDaySleepCardIsOutsideTheUsualRange() {
        let naps = { (_: Int) in self.row6.usualNaps }
        let range = row6.daySleep
        XCTAssertEqual(patterns(week(naps: naps, day: range.lowerBound)), [])
        XCTAssertEqual(patterns(week(naps: naps, day: range.lowerBound - 1)), ["day_less"])
        XCTAssertEqual(patterns(week(naps: naps, day: range.upperBound)), [])
        XCTAssertEqual(patterns(week(naps: naps, day: range.upperBound + 1)), ["day_more"])
        // 2 h 30 min at 6 months is inside 2 h 15 min to 4 h 30 min.
        XCTAssertEqual(patterns(week(naps: naps, day: 150)), [])
    }

    /// One date a minute past the edge puts the mean a seventh of a minute
    /// past it: compared in whole numbers, that is past.
    func testTheDaySleepEdgesHoldExactly() {
        let row5 = DayRhythm.row(month: 5)
        func cards(_ daySleep: (Int) -> Int) -> [String] {
            let days = (1...7).map { day($0, day: daySleep($0), naps: row5.usualNaps, month: 5) }
            return patterns(days).filter { $0.hasPrefix("day") }
        }
        let low = row5.daySleep.lowerBound, high = row5.daySleep.upperBound
        XCTAssertEqual(cards { _ in low }, [])
        XCTAssertEqual(cards { $0 == 1 ? low - 1 : low }, ["day_less"])
        XCTAssertEqual(cards { _ in high }, [])
        XCTAssertEqual(cards { $0 == 1 ? high + 1 : high }, ["day_more"])
    }

    /// The bedtime card reads the median of each date's night start less its
    /// schedule's bedtime; an earlier bedtime never reads as later.
    func testTheBedtimeCardIsTheMedianDifferenceOfTwentyMinutesOrMore() {
        let naps = { (_: Int) in self.row6.usualNaps }
        XCTAssertEqual(patterns(week(naps: naps, bedtime: { _ in 20 })), ["bedtime_later"])
        XCTAssertEqual(patterns(week(naps: naps, bedtime: { _ in 19 })), [])
        XCTAssertEqual(patterns(week(naps: naps, bedtime: { _ in -20 })), ["bedtime_earlier"])
        XCTAssertEqual(patterns(week(naps: naps, bedtime: { _ in -19 })), [])
        // Four nights 50 min early, three 100 min late: the mean is late, the median early.
        XCTAssertEqual(patterns(week(naps: naps, bedtime: { $0 <= 4 ? -50 : 100 })), ["bedtime_earlier"])
    }

    func testOnePatternCardOfEachKindInOrder() {
        let reading = read(week(naps: { _ in self.row6.naps.upperBound + 1 }, day: row6.usualDay * 2,
                                bedtime: { _ in 45 }))
        XCTAssertEqual(reading.patterns.map(\.keyStem), ["naps_more", "day_more", "bedtime_later"])
    }

    /// The cards read the row of yesterday's corrected age: the usual naps of
    /// one age are a pattern against an older age's row.
    func testPatternCardsReadYesterdaysCorrectedAge() throws {
        let pair = (0...20).lazy.compactMap { corrected -> (Int, Int)? in
            let usual = DayRhythm.row(month: corrected).usualNaps
            guard DayRhythm.row(month: corrected).naps.contains(usual) else { return nil }
            return (corrected + 1...corrected + 4).first {
                Double(usual) >= Double(DayRhythm.row(month: $0).naps.upperBound) + 0.5
            }.map { (corrected, $0) }
        }.first
        let (corrected, passport) = try XCTUnwrap(pair)
        let usual = DayRhythm.row(month: corrected).usualNaps
        func cards(_ month: Int) -> [String] {
            patterns((1...7).map { day($0, day: DayRhythm.row(month: corrected).usualDay, naps: usual, month: month) })
                .filter { $0.hasPrefix("naps") }
        }
        XCTAssertEqual(cards(corrected), [])
        XCTAssertEqual(cards(passport), ["naps_more"])
        // Older days at another age do not count: yesterday's age decides.
        var days = (1...7).map { day($0, day: DayRhythm.row(month: corrected).usualDay, naps: usual, month: passport) }
        days[0].month = corrected
        XCTAssertEqual(patterns(days).filter { $0.hasPrefix("naps") }, [])
    }

    func testEachPatternCardHasItsKey() {
        let stems = [DayRhythm.PatternCard.Kind.naps, .daySleep, .bedtime].flatMap { kind in
            [DayRhythm.Side.below, .above].map { DayRhythm.PatternCard(kind: kind, side: $0).keyStem }
        }
        XCTAssertEqual(stems, ["naps_fewer", "naps_more", "day_less", "day_more", "bedtime_earlier", "bedtime_later"])
    }

    // MARK: From the records

    private var now: Date { calendar.date(byAdding: .hour, value: 10, to: today)! }

    private func at(_ date: Date, _ minutes: Int) -> Date { calendar.date(byAdding: .minute, value: minutes, to: date)! }

    /// Dates `back`…1 woken at `wake`, with naps every `window` minutes awake
    /// and the night starting at `nightStart` minutes after the date's midnight
    /// (over 1440 after it), plus the night filed on the first date.
    private func records(back: Int, wake: Int = 420, nightStart: Int, window: Int) -> [SleepPiece] {
        var pieces: [SleepPiece] = []
        for back in (1...back).reversed() {
            let morning = date(back)
            // The night filed on this date, begun the evening before.
            pieces.append(SleepPiece(start: at(date(back + 1), nightStart), end: at(morning, wake), type: .night))
            // A nap only with a window and an hour left before the night.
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

    private func babyTerms(months: Int, gestationalWeeks: Int? = nil, bedtime: Int?) -> SleepBabyTerms {
        SleepBabyTerms(birthDate: calendar.date(byAdding: .month, value: -months, to: today)!,
                       gestationalWeeks: gestationalWeeks, wakeMinutes: 420, bedtimeMinutes: bedtime, napCountManual: nil)
    }

    /// A night begun after midnight is that date's bedtime, read as 24:30,
    /// and its sleep counts once, on the morning it ends.
    func testABedtimeAfterMidnightReadsLaterAndItsNightCountsOnce() {
        let baby = babyTerms(months: 12, bedtime: 23 * 60 + 30)
        let pieces = records(back: 8, nightStart: 24 * 60 + 30, window: 150)
        let reading = DayRhythm.read(pieces, baby: baby, from: date(7), through: date(1), now: now, calendar: calendar)
        XCTAssertEqual(reading.patterns.filter { $0.kind == .bedtime }, [.init(kind: .bedtime, side: .above)])
        let history = SleepFullDay.days(pieces, from: date(7), through: date(1), baby: baby, now: now, calendar: calendar)
            .map { DayRhythm.Day($0, calendar: calendar) }
        XCTAssertEqual(history.map(\.isFull), Array(repeating: true, count: 7))
        XCTAssertEqual(Set(history.map(\.bedtimeOffset)), [60])
        // 00:30 to 07:00, on each morning's date and nowhere else.
        XCTAssertEqual(Set(history.map(\.night)), [390])
    }

    func testAnEarlierBedtimeFromTheRecordsReadsEarlier() {
        let baby = babyTerms(months: 12, bedtime: 19 * 60 + 30)
        let pieces = records(back: 8, nightStart: 18 * 60 + 40, window: 150)
        let reading = DayRhythm.read(pieces, baby: baby, from: date(1), through: date(1), now: now, calendar: calendar)
        XCTAssertEqual(reading.patterns.filter { $0.kind == .bedtime }, [.init(kind: .bedtime, side: .below)])
    }

    /// On the day the clocks go back, a 19:30 bedtime still reads 19:30, and
    /// 00:30 after it reads 24:30.
    func testTheBedtimeIsTheClockTimeOnTheDayTheClocksChange() throws {
        var madrid = Calendar(identifier: .gregorian)
        madrid.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Madrid"))
        let date = try XCTUnwrap(madrid.date(from: DateComponents(year: 2026, month: 10, day: 25)))
        func offset(_ hour: Int, _ minute: Int, dayAfter: Bool = false, bedtime: Int) throws -> Int? {
            let day = try XCTUnwrap(madrid.date(byAdding: .day, value: dayAfter ? 1 : 0, to: date))
            let start = try XCTUnwrap(madrid.date(bySettingHour: hour, minute: minute, second: 0, of: day))
            let terms = SleepDateTerms(month: 6, rule: SleepJoinRule(minWakeWindow: 6300, scheduleWakeMinutes: 420),
                                       planNaps: 3, windowCap: 210, bedtimeMinutes: bedtime)
            let history = SleepHistoryDay(day: SleepDay(date: date, nights: [], naps: [], carryOverReads: false),
                                          terms: terms, isFull: true, nightStart: start)
            return DayRhythm.Day(history, calendar: madrid).bedtimeOffset
        }
        XCTAssertEqual(try offset(19, 30, bedtime: 1170), 0)
        XCTAssertEqual(try offset(0, 30, dayAfter: true, bedtime: 1410), 60)
    }

    /// Where the clocks change at midnight (Santiago, 6 September 2026) the
    /// date begins at 01:00; the dates after it are still read at midnight
    /// and keep their nights.
    func testDatesAfterAClockChangeAtMidnightKeepTheirRecords() throws {
        var santiago = Calendar(identifier: .gregorian)
        santiago.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Santiago"))
        let first = try XCTUnwrap(santiago.date(from: DateComponents(year: 2026, month: 9, day: 3)))
        func at(_ day: Int, _ hour: Int) -> Date {
            santiago.date(bySettingHour: hour, minute: 0, second: 0,
                          of: santiago.date(byAdding: .day, value: day, to: first)!)!
        }
        // Nights 20:00 to 07:00 into each of the eight dates from 3 September.
        let pieces = (0...7).map { SleepPiece(start: at($0 - 1, 20), end: at($0, 7), type: .night) }
        let days = SleepDays.make(pieces, from: first, through: at(7, 12), rule: SleepJoinRule(
            minWakeWindow: 6300, scheduleWakeMinutes: 420), expectedNaps: 0, now: at(9, 12), calendar: santiago)
        XCTAssertEqual(days.count, 8)
        XCTAssertEqual(days.map(\.date), days.map { santiago.startOfDay(for: $0.date) })
        XCTAssertEqual(days.map(\.nights.count), Array(repeating: 1, count: 8))
        let history = days.map {
            DayRhythm.Day(date: $0.date, isFull: true, month: 6, night: 660, day: 180, napCount: 3, bedtimeOffset: 0)
        }
        // From 4 September, across the change, to the 10th.
        let reading = DayRhythm.read(history, from: at(1, 12), through: at(7, 12), today: at(9, 12), calendar: santiago)
        XCTAssertEqual(reading.dates.map(\.date), (1...7).map { santiago.startOfDay(for: at($0, 12)) })
        XCTAssertEqual(reading.dates.map(\.referenceDays), [1, 2, 3, 4, 5, 6, 7])
        guard case .figure = reading.dates.last?.verdict else { return XCTFail("10 September has 7 reference days") }
    }

    /// A preterm baby's dates are read by the corrected age.
    func testAPretermBabysDatesCarryTheCorrectedAge() {
        let baby = babyTerms(months: 8, gestationalWeeks: 32, bedtime: nil)
        let pieces = records(back: 3, nightStart: 19 * 60 + 30, window: 120)
        let history = SleepFullDay.days(pieces, from: date(1), through: date(1), baby: baby, now: now, calendar: calendar)
            .map { DayRhythm.Day($0, calendar: calendar) }
        XCTAssertEqual(history.first?.month, baby.month(on: date(1)))
        XCTAssertLessThan(baby.month(on: date(1)), 8)
    }

    /// The feed reads 120 dates: one reading from the records stays quick.
    func testOneHundredTwentyDatesReadInTime() {
        let baby = babyTerms(months: 8, bedtime: nil)
        let pieces = records(back: 134, nightStart: 19 * 60 + 30, window: 150)
        _ = DayRhythm.read(pieces, baby: baby, from: date(120), through: date(1), now: now, calendar: calendar)
        let clock = ContinuousClock()
        var reading: DayRhythm.Reading?
        let elapsed = clock.measure {
            reading = DayRhythm.read(pieces, baby: baby, from: date(120), through: date(1), now: now, calendar: calendar)
        }
        // The comparison alone, on the history already read.
        let history = SleepFullDay.days(pieces, from: date(134), through: date(1), baby: baby, now: now,
                                        calendar: calendar).map { DayRhythm.Day($0, calendar: calendar) }
        let pure = clock.measure {
            _ = DayRhythm.read(history, from: date(120), through: date(1), today: today, calendar: calendar)
        }
        func ms(_ duration: Duration) -> Double {
            Double(duration.components.attoseconds) / 1e15 + Double(duration.components.seconds) * 1000
        }
        print("DayRhythm 120 dates: \(Int(ms(elapsed).rounded())) ms, the comparison \(Int(ms(pure).rounded())) ms")
        XCTAssertEqual(reading?.dates.count, 120)
        XCTAssertEqual(reading?.dates.filter { if case .figure = $0.verdict { true } else { false } }.count, 120)
        // A Debug build on a simulator; the limit leaves room for a slow Mac.
        XCTAssertLessThan(ms(elapsed), 250)
    }
}
