import XCTest
@testable import BabyBloom

/// The full day every 1.6 reader counts (`SleepFullDay`) and the plan's
/// history window (`SleepHistory`), each date read by its own corrected age.
final class SleepFullDayTests: XCTestCase {

    /// The calendar ages are counted in (Gregorian, the device's zone), so a
    /// birth date N months before a midnight is N months old at it.
    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }()

    /// The day under test: Wednesday 9 December 2026.
    private var day: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 9))! }

    private func at(_ date: Date, _ minutes: Int) -> Date {
        calendar.date(byAdding: .minute, value: minutes, to: date)!
    }

    private func next(_ date: Date, _ days: Int = 1) -> Date { calendar.date(byAdding: .day, value: days, to: date)! }

    private func terms(months: Int, on date: Date? = nil, napCount: Int? = nil) -> SleepBabyTerms {
        SleepBabyTerms(birthDate: calendar.date(byAdding: .month, value: -months, to: date ?? day)!,
                       gestationalWeeks: nil, wakeMinutes: nil, bedtimeMinutes: nil, napCountManual: napCount)
    }

    /// A day woken at 07:00 after the night filed on it; `awake` holds each
    /// stretch awake in minutes, from the wake to the night start, with a
    /// 60-minute nap between two stretches.
    private func sleeps(on date: Date, awake: [Int]) -> [SleepPiece] {
        var pieces = [SleepPiece(start: at(next(date, -1), 19 * 60 + 30), end: at(date, 7 * 60), type: .night)]
        var clock = 7 * 60
        for (index, stretch) in awake.enumerated() {
            clock += stretch
            if index < awake.count - 1 {
                pieces.append(SleepPiece(start: at(date, clock), end: at(date, clock + 60), type: .nap))
                clock += 60
            }
        }
        // The night start is filed on the next date only from noon on.
        precondition(clock >= 12 * 60, "the night would start before noon")
        pieces.append(SleepPiece(start: at(date, clock), end: at(next(date), 6 * 60), type: .night))
        return pieces
    }

    private func isFull(_ pieces: [SleepPiece], baby: SleepBabyTerms, on date: Date? = nil, now: Date? = nil) -> Bool {
        let date = date ?? day
        return SleepFullDay.days(pieces, from: date, through: date, baby: baby, now: now ?? next(date, 2),
                                 calendar: calendar).first!.isFull
    }

    private let ages = [0, 4, 6, 12, 24]

    // MARK: Time awake

    /// Each stretch awake, the first and the last included, may reach the
    /// cap + 90 min and not a minute more.
    func testEveryStretchAwakeStopsAtTheCapPlusNinetyMinutes() {
        for months in ages {
            let baby = terms(months: months)
            let terms = baby.terms(on: day)
            let limit = terms.windowCap + SleepFullDay.overCapMinutes
            let naps = max(terms.planNaps, 2)
            for edge in 0...naps {
                for (extra, expected) in [(-1, true), (0, true), (1, false)] {
                    var awake = Array(repeating: 60, count: naps + 1)
                    awake[edge] = limit + extra
                    XCTAssertEqual(isFull(sleeps(on: day, awake: awake), baby: baby), expected,
                                   "\(months) months, stretch \(edge) of \(naps), cap + 90 \(extra >= 0 ? "+" : "")\(extra) min")
                }
            }
        }
    }

    /// With no nap the whole day is one stretch.
    func testADayWithNoNapIsOneStretchAwake() {
        let baby = terms(months: 24)
        let limit = baby.terms(on: day).windowCap + SleepFullDay.overCapMinutes
        XCTAssertEqual(baby.terms(on: day).planNaps, 1)
        XCTAssertTrue(isFull(sleeps(on: day, awake: [limit]), baby: baby))
        XCTAssertFalse(isFull(sleeps(on: day, awake: [limit + 1]), baby: baby))
    }

    /// Two naps with no time awake between them are one nap: a record split
    /// in two does not make up a missing nap.
    func testNapsThatTouchAreOneNap() {
        let baby = terms(months: 6, napCount: 3)
        let limit = baby.terms(on: day).windowCap + SleepFullDay.overCapMinutes
        var record = sleeps(on: day, awake: [60, limit])
        XCTAssertFalse(isFull(record, baby: baby), "1 of 3")
        record.append(SleepPiece(start: at(day, 9 * 60), end: at(day, 9 * 60 + 40), type: .nap))
        XCTAssertFalse(isFull(record, baby: baby), "1 of 3, the nap in two records")
        record.append(SleepPiece(start: at(day, 10 * 60), end: at(day, 10 * 60 + 30), type: .nap))
        XCTAssertTrue(isFull(record, baby: baby), "2 of 3")
    }

    // MARK: The nap count

    /// "The plan's naps minus 1": at a plan of 1 a day with no nap counts, at
    /// a plan of 4 three naps do and two do not.
    func testANapShortOfThePlanStillCounts() {
        let one = terms(months: 6, napCount: 1)
        XCTAssertEqual(one.terms(on: day).planNaps, 1)
        let oneLimit = one.terms(on: day).windowCap + SleepFullDay.overCapMinutes
        XCTAssertTrue(isFull(sleeps(on: day, awake: [oneLimit]), baby: one), "0 of 1")

        let four = terms(months: 3, napCount: 4)
        XCTAssertEqual(four.terms(on: day).planNaps, 4)
        XCTAssertTrue(isFull(sleeps(on: day, awake: [60, 60, 60, 60]), baby: four), "3 of 4")
        XCTAssertFalse(isFull(sleeps(on: day, awake: [60, 60, 120]), baby: four), "2 of 4")
    }

    /// The parent's count is the plan's; without it, the table's.
    func testThePlansNapsAreTheParentsCountWhenSet() {
        XCTAssertEqual(terms(months: 6, napCount: 2).terms(on: day).planNaps, 2)
        let auto = terms(months: 6).terms(on: day)
        let schedule = SleepSchedule.resolve(wakeMinutes: nil, bedtimeMinutes: nil, napCountManual: nil, hintsOn: nil,
                                             correctedAgeMonths: 6)
        XCTAssertEqual(auto.planNaps, SleepBasePlan.make(row: SleepUsualTable.row(month: 6), schedule: schedule).napCount)
        XCTAssertEqual(auto.windowCap, SleepUsualTable.row(month: 6)!.windowCap)
    }

    // MARK: The two ends of the day

    func testADayNeedsItsMorningWakeAndItsNightStart() {
        let baby = terms(months: 6)
        let usual = sleeps(on: day, awake: Array(repeating: 60, count: baby.terms(on: day).planNaps + 1))
        XCTAssertTrue(isFull(usual, baby: baby))
        XCTAssertFalse(isFull(Array(usual.dropLast()), baby: baby), "no night start")
        XCTAssertFalse(isFull(Array(usual.dropFirst()), baby: baby), "no morning wake")
    }

    /// Today is never full, even at 23:59 with its night begun; from
    /// midnight on it is yesterday and full.
    func testTodayIsNeverFull() {
        let baby = terms(months: 6)
        let usual = sleeps(on: day, awake: Array(repeating: 60, count: baby.terms(on: day).planNaps + 1))
        XCTAssertLessThan(usual.last!.start, at(day, 23 * 60 + 59))
        XCTAssertFalse(isFull(usual, baby: baby, now: at(day, 23 * 60 + 59)))
        XCTAssertFalse(isFull(usual, baby: baby, now: at(day, 23 * 60 + 59) + 59))
        XCTAssertTrue(isFull(usual, baby: baby, now: next(day)))
    }

    // MARK: Each date by its own age

    /// A morning top-up 30 min after the night joins only where the date's
    /// own age allows a gap that long: across 120 days from birth the join
    /// changes with the age, and today's age would join every one.
    func testEachNightJoinsByItsOwnDatesAge() {
        let birth = calendar.date(from: DateComponents(year: 2026, month: 3, day: 1))!
        let baby = SleepBabyTerms(birthDate: birth, gestationalWeeks: nil, wakeMinutes: 7 * 60, bedtimeMinutes: nil,
                                  napCountManual: nil)
        let first = next(birth, 1), last = next(birth, 120)
        var pieces: [SleepPiece] = []
        var date = first
        while date <= last {
            pieces.append(SleepPiece(start: at(next(date, -1), 20 * 60), end: at(date, 6 * 60 + 30), type: .night))
            pieces.append(SleepPiece(start: at(date, 7 * 60), end: at(date, 7 * 60 + 40), type: .night))
            date = next(date)
        }
        let days = SleepFullDay.days(pieces, from: first, through: last, baby: baby, now: next(last, 2),
                                     calendar: calendar)
        XCTAssertEqual(days.count, 120)
        var outcomes: Set<Bool> = []
        for read in days {
            let joins = read.terms.rule.joinGap > 30 * 60
            outcomes.insert(joins)
            XCTAssertEqual(read.day.nights.first?.pieces.count, joins ? 2 : 1, "\(read.day.date), \(read.terms.month) months")
            XCTAssertEqual(read.day.naps.count, joins ? 0 : 1)
        }
        XCTAssertEqual(outcomes, [true, false], "the span must cross a change of the join")
        XCTAssertEqual(Set(days.map(\.terms.month)).count, 4, "months 0 to 3")
        // The baby's rule joins a past night by that night's date, not by today's.
        var rule = baby.terms(on: last).rule
        rule.byDate = baby
        XCTAssertEqual(rule.on(first), baby.terms(on: first).rule)
        XCTAssertEqual(baby.rule(on: last), baby.terms(on: last).rule)
        XCTAssertNotEqual(rule.on(first).joinGap, rule.joinGap)
    }

    /// The age turns at the date's midnight for a baby born at midnight.
    func testADateIsReadByTheAgeItBeginsWith() {
        let baby = terms(months: 4)
        XCTAssertEqual(baby.month(on: day), 4)
        XCTAssertEqual(baby.month(on: next(day, -1)), 3)
    }

    // MARK: The history window

    func testTheWindowHoldsAtMostSevenFullDaysBeforeToday() {
        let today = next(day, 10)
        let baby = terms(months: 6, on: today)
        let awake = Array(repeating: 60, count: baby.terms(on: today).planNaps + 1)
        var pieces: [SleepPiece] = []
        for back in 1...10 { pieces += sleeps(on: next(today, -back), awake: awake) }
        pieces += sleeps(on: today, awake: awake)
        // A day in the window that is not full: no nap and a long stretch.
        let gap = next(today, -3)
        pieces.removeAll { $0.type == .nap && calendar.isDate($0.start, inSameDayAs: gap) }

        let window = SleepHistory.window(pieces, baby: baby, now: at(today, 23 * 60 + 59), calendar: calendar)
        XCTAssertEqual(window.map(\.day.date), (1...7).reversed().filter { $0 != 3 }.map { next(today, -$0) })
        XCTAssertTrue(window.allSatisfy(\.isFull))
        XCTAssertLessThanOrEqual(window.count, SleepHistory.windowDays)
        XCTAssertEqual(SleepHistory.fetchStart(now: at(today, 600), calendar: calendar),
                       next(today, -7).addingTimeInterval(-SleepDays.lookBack))
    }

    /// The window's clock is `AppClock.now` unless a reader passes its own.
    func testTheWindowReadsTheAppClock() {
        let today = calendar.startOfDay(for: AppClock.now)
        let baby = terms(months: 6, on: today)
        let awake = Array(repeating: 60, count: baby.terms(on: today).planNaps + 1)
        let pieces = (1...8).flatMap { sleeps(on: next(today, -$0), awake: awake) }
        let byDefault = SleepHistory.window(pieces, baby: baby, calendar: calendar)
        XCTAssertEqual(byDefault, SleepHistory.window(pieces, baby: baby, now: AppClock.now, calendar: calendar))
        XCTAssertEqual(byDefault.count, 7)
        // A later record is not there yet: read the day before, the window moves back one day.
        let earlier = SleepHistory.window(pieces, baby: baby, now: next(today, -1), calendar: calendar)
        XCTAssertEqual(earlier.last?.day.date, next(today, -2))
    }

    // MARK: The day's shape

    /// The fit reads a day as its windows from the wake to the night start
    /// and its naps, two touching naps as one; a day with no night start has none.
    func testADaysShapeIsItsWindowsAndItsJoinedNaps() {
        var pieces = sleeps(on: day, awake: [120, 150, 180])
        // A second record that starts as the first nap ends: one nap of 90 minutes.
        pieces.append(SleepPiece(start: at(day, 10 * 60), end: at(day, 10 * 60 + 30), type: .nap))
        let read = SleepFullDay.days(pieces, from: day, through: day, baby: terms(months: 6), now: next(day, 2),
                                     calendar: calendar).first!
        XCTAssertEqual(read.shape, SleepDayShape(windows: [120, 120, 180], naps: [90, 60]))

        pieces.removeAll { $0.type == .night && $0.start > at(day, 12 * 60) }
        XCTAssertNil(SleepFullDay.days(pieces, from: day, through: day, baby: terms(months: 6), now: next(day, 2),
                                       calendar: calendar).first!.shape)
    }
}
