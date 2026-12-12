import XCTest
@testable import BabyBloom

/// The Rhythm screen's Days (`SleepDayFeed`): the dates and their windows,
/// each date's figure, strip and accessibility reading, and the time the
/// whole read takes.
final class SleepDayFeedTests: XCTestCase {

    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }()

    /// Wednesday 9 December 2026.
    private var today: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 9))! }
    private var now: Date { at(today, 14 * 60) }

    private func date(_ back: Int) -> Date { calendar.date(byAdding: .day, value: -back, to: today)! }
    private func at(_ date: Date, _ minutes: Int) -> Date { calendar.date(byAdding: .minute, value: minutes, to: date)! }

    private func baby(months: Int = 8) -> SleepBabyTerms {
        SleepBabyTerms(birthDate: calendar.date(byAdding: .month, value: -months, to: today)!,
                       gestationalWeeks: nil, wakeMinutes: 420, bedtimeMinutes: nil, napCountManual: nil)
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

    private func read(_ pieces: [SleepPiece], first: Date? = nil, access: SleepDayFeed.Access = .premium,
                      months: Int = 8, now: Date? = nil) -> SleepDayFeed.Reading {
        SleepDayFeed.read(pieces, firstRecord: first ?? pieces.map(\.start).min(), baby: baby(months: months),
                          access: access, now: now ?? self.now, calendar: calendar)
    }

    private func row(_ reading: SleepDayFeed.Reading, _ back: Int) -> SleepDayFeed.Row? {
        reading.rows.first { $0.date == date(back) }
    }

    private func total(_ row: SleepDayFeed.Row?) -> Int? {
        if case .full(let day)? = row?.kind { return day.total }
        return nil
    }

    // MARK: - The figure

    /// The row's figure is the day Day rhythm and Trends read, from the one function.
    func testTheFigureIsTheSleepDaysTotalDayRhythmReads() {
        let pieces = records(back: 20)
        let reading = read(pieces)
        let history = SleepFullDay.days(pieces, from: date(19), through: date(1), baby: baby(), now: now,
                                        calendar: calendar).map { DayRhythm.Day($0, calendar: calendar) }
        XCTAssertEqual(history.filter(\.isFull).count, 19)
        for day in history {
            XCTAssertEqual(total(reading.rows.first { $0.date == day.date }), day.total)
        }
        // 19:30 to 07:00 and three naps of an hour.
        XCTAssertEqual(total(row(reading, 1)), 690 + 180)
    }

    func testTodayAPartialDayAndADateWithNoSleepHaveNoFigure() {
        let pieces = [
            SleepPiece(start: at(date(6), 10 * 60), end: at(date(6), 11 * 60), type: .nap),
            SleepPiece(start: at(date(4), 13 * 60), end: at(date(4), 14 * 60 + 30), type: .nap),
            // Running since 13:00, read at 14:00.
            SleepPiece(start: at(today, 13 * 60), end: nil, type: .nap),
        ]
        let reading = read(pieces)
        XCTAssertEqual(reading.rows.map(\.date), (0...6).map(date))
        XCTAssertEqual(row(reading, 6)?.kind, .partial)
        XCTAssertEqual(row(reading, 6)?.loggedMinutes, 60)
        XCTAssertEqual(row(reading, 5)?.kind, SleepDayFeed.Kind.none)
        XCTAssertEqual(row(reading, 5)?.segments, [])
        XCTAssertEqual(row(reading, 4)?.loggedMinutes, 90)
        XCTAssertEqual(row(reading, 0)?.kind, .today)
        // Today's running sleep reaches now and no further.
        XCTAssertEqual(row(reading, 0)?.loggedMinutes, 60)
        XCTAssertEqual(row(reading, 0)?.segments.first?.end ?? 0, 14.0 / 24, accuracy: 1e-9)
    }

    func testTodayIsNeverFull() {
        let reading = read(records(back: 10), now: at(today, 23 * 60))
        XCTAssertEqual(row(reading, 0)?.kind, .today)
        XCTAssertNotNil(total(row(reading, 1)))
    }

    // MARK: - Nights and the strip

    /// A night across midnight is cut at 00:00 on the two strips and counted
    /// on its morning's date only.
    func testANightAcrossMidnightIsCutOnTwoStripsAndCountedOnItsMorning() {
        let reading = read(records(back: 10, wake: 6 * 60, nightStart: 20 * 60))
        for back in 1...8 {
            guard case .full(let day)? = row(reading, back)?.kind else { return XCTFail("date \(back) not full") }
            XCTAssertEqual(day.night, 600, "date \(back)")
            let nights = row(reading, back)?.segments.filter(\.isNight) ?? []
            XCTAssertEqual(nights.count, 2, "date \(back)")
            XCTAssertEqual(nights.first?.start, 0)
            XCTAssertEqual(nights.first?.end ?? 0, 6.0 / 24, accuracy: 1e-9)
            XCTAssertEqual(nights.last?.start ?? 0, 20.0 / 24, accuracy: 1e-9)
            XCTAssertEqual(nights.last?.end, 1)
        }
    }

    /// A night begun after midnight is that date's own, and on no other date.
    func testANightAfterMidnightCountsOnItsOwnDateOnly() {
        let reading = read(records(back: 10, wake: 6 * 60 + 30, nightStart: 24 * 60 + 30))
        for back in 1...8 {
            guard case .full(let day)? = row(reading, back)?.kind else { return XCTFail("date \(back) not full") }
            XCTAssertEqual(day.night, 360, "date \(back)")
            let nights = row(reading, back)?.segments.filter(\.isNight) ?? []
            XCTAssertEqual(nights.count, 1, "date \(back)")
            XCTAssertEqual(nights.first?.start ?? 0, 0.5 / 24, accuracy: 1e-9)
        }
    }

    func testAWakingDrawsAGapAndCounts() {
        let pieces = [
            SleepPiece(start: at(date(2), 19 * 60), end: at(date(1), 2 * 60), type: .night),
            SleepPiece(start: at(date(1), 2 * 60 + 30), end: at(date(1), 6 * 60 + 30), type: .night),
        ]
        let row = row(read(pieces), 1)
        XCTAssertEqual(row?.wakings, 1)
        XCTAssertEqual(row?.loggedMinutes, 120 + 240)
        XCTAssertEqual(row?.segments.map(\.isNight), [true, true])
        XCTAssertEqual(row?.segments.last?.start ?? 0, 2.5 / 24, accuracy: 1e-9)
        // The evening's part is on the date before, and its wakings are not.
        XCTAssertEqual(self.row(read(pieces), 2)?.wakings, 0)
        XCTAssertEqual(self.row(read(pieces), 2)?.loggedMinutes, 300)
    }

    /// This evening's night is filed on tomorrow, a date the feed does not
    /// read: it still draws full height.
    func testTonightsNightDrawsAsANight() {
        let pieces = records(back: 3) + [SleepPiece(start: at(today, 19 * 60), end: nil, type: .night)]
        let today = row(read(pieces, now: at(today, 21 * 60)), 0)
        XCTAssertEqual(today?.segments.last?.isNight, true)
        XCTAssertEqual(today?.segments.last?.end ?? 0, 21.0 / 24, accuracy: 1e-9)
    }

    /// The day the clocks go forward has 23 hours: the strip spans the date's
    /// real length, and the row is one date.
    func testTheDayTheClocksGoForwardIsOneRowOfItsRealLength() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Madrid"))
        let change = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29))!
        let eve = calendar.date(from: DateComponents(year: 2026, month: 3, day: 28, hour: 20))!
        let morning = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 8))!
        let now = calendar.date(from: DateComponents(year: 2026, month: 3, day: 30, hour: 12))!
        let reading = SleepDayFeed.read([SleepPiece(start: eve, end: morning, type: .night)], firstRecord: eve,
                                        baby: baby(), access: .premium, now: now, calendar: calendar)
        XCTAssertEqual(reading.rows.count, 3)
        let row = try XCTUnwrap(reading.rows.first { $0.date == change })
        XCTAssertEqual(row.segments.first?.end ?? 0, 7.0 / 23, accuracy: 1e-9)
        XCTAssertEqual(row.loggedMinutes, 7 * 60)
        // The ticks move with the clock, so 08:00 still reads past 06:00.
        XCTAssertEqual(row.ticks, [5.0 / 23, 11.0 / 23, 17.0 / 23])
        XCTAssertEqual(reading.rows.first { $0.date != change }?.ticks, [0.25, 0.5, 0.75])
    }

    // MARK: - The windows

    func testAFreeParentReadsFifteenDatesThenTheLock() {
        XCTAssertEqual(read([], first: at(date(14), 20 * 60), access: .free).rows.count, 15)
        XCTAssertNil(read([], first: at(date(14), 20 * 60), access: .free).footer)
        let older = read([], first: at(date(15), 20 * 60), access: .free)
        XCTAssertEqual(older.rows.count, 15)
        XCTAssertEqual(older.rows.last?.date, HistoryWindow.cutoff(now: now, calendar: calendar))
        XCTAssertEqual(older.footer, .locked)
    }

    func testAPremiumParentReadsAHundredAndTwentyDatesThenTheEndLine() {
        let within = read([], first: at(date(119), 20 * 60))
        XCTAssertEqual(within.rows.count, 120)
        XCTAssertNil(within.footer)
        let older = read([], first: at(date(120), 20 * 60))
        XCTAssertEqual(older.rows.count, 120)
        XCTAssertEqual(older.rows.last?.date, date(119))
        XCTAssertEqual(older.footer, .end)
    }

    /// While the entitlement is unresolved: the free window's dates, nothing locked.
    func testAnUnresolvedEntitlementReadsFifteenDatesAndNoFooter() {
        let reading = read([], first: at(date(40), 20 * 60), access: .unknown)
        XCTAssertEqual(reading.rows.count, 15)
        XCTAssertNil(reading.footer)
        XCTAssertEqual(SleepDayFeed.Access(rhythmPremium: nil), .unknown)
        XCTAssertEqual(SleepDayFeed.Access(rhythmPremium: false), .free)
        XCTAssertEqual(SleepDayFeed.Access(rhythmPremium: true), .premium)
    }

    func testTheDatesReachTheFirstRecordOnly() {
        XCTAssertEqual(read([], first: at(date(3), 20 * 60)).rows.map(\.date), (0...3).map(date))
        XCTAssertEqual(read([], first: nil), SleepDayFeed.Reading(rows: [], footer: nil))
    }

    func testTheFetchReachesTheNightBeforeTheOldestDate() {
        let start = SleepDayFeed.fetchStart(access: .premium, now: now, calendar: calendar)
        XCTAssertEqual(start, date(119).addingTimeInterval(-SleepDays.lookBack))
        XCTAssertEqual(SleepDayFeed.fetchStart(access: .free, now: now, calendar: calendar),
                       date(14).addingTimeInterval(-SleepDays.lookBack))
    }

    // MARK: - The time

    /// One read for the whole feed, nothing stored: 120 and 365 dates of
    /// records both read in time, and the larger store still gives 120 rows.
    func testTheWholeReadStaysInTime() {
        for back in [120, 365] {
            let pieces = records(back: back)
            _ = read(pieces)
            let clock = ContinuousClock()
            var reading: SleepDayFeed.Reading?
            let elapsed = clock.measure { reading = read(pieces) }
            let ms = Double(elapsed.components.attoseconds) / 1e15 + Double(elapsed.components.seconds) * 1000
            print("SleepDayFeed \(back) dates of records: \(Int(ms.rounded())) ms")
            XCTAssertEqual(reading?.rows.count, 120)
            XCTAssertEqual(reading?.footer, .end)
            // A Debug build on a simulator; the limit leaves room for a slow Mac.
            XCTAssertLessThan(ms, 250, "\(back) dates")
        }
    }
}
