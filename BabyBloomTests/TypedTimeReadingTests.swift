import XCTest
@testable import BabyBloom

/// The typed time field's reading of its digits, its 5-minute grid and its
/// days with a clock change, apart from any view.
final class TypedTimeReadingTests: XCTestCase {

    private func read(_ digits: String, twelveHour: Bool = false, half: TypedTimeHalf = .am,
                      value: Int = 9 * 60) -> TypedTimeReading.Read {
        TypedTimeReading.read(digits, twelveHour: twelveHour, half: half, value: value)
    }

    private func time(_ hour: Int, _ minute: Int) -> TypedTimeReading.Read {
        .time(minutes: hour * 60 + minute)
    }

    // MARK: Reading the digits

    func testTheReadingTable() {
        XCTAssertEqual(read(""), .empty)
        XCTAssertEqual(read("9"), time(9, 0))
        XCTAssertEqual(read("21"), time(21, 0))
        XCTAssertEqual(read("07"), time(7, 0))
        XCTAssertEqual(read("23"), time(23, 0))
        XCTAssertEqual(read("75"), time(7, 50))
        XCTAssertEqual(read("930"), time(9, 30))
        XCTAssertEqual(read("123"), time(1, 23))
        XCTAssertEqual(read("2145"), time(21, 45))
        XCTAssertEqual(read("0905"), time(9, 5))
        XCTAssertEqual(read("0000"), time(0, 0))
        XCTAssertEqual(read("2359"), time(23, 59))
    }

    /// Two digits from 24 to 99 are the hour and the tens of minutes, so 24
    /// is a time; 96 is not (9:60).
    func testTwentyFourReadsTwoForty() {
        XCTAssertEqual(read("24"), time(2, 40))
        XCTAssertEqual(read("99"), .notATime)
        XCTAssertEqual(read("96"), .notATime)
        XCTAssertEqual(read("95"), time(9, 50))
    }

    func testNotATime() {
        for digits in ["2400", "1260", "960", "3000", "199"] {
            XCTAssertEqual(read(digits), .notATime, digits)
        }
    }

    func testTheTwelveHourClock() {
        XCTAssertEqual(read("0", twelveHour: true, half: .pm), time(0, 0), "0 is 12 AM")
        XCTAssertEqual(read("12", twelveHour: true, half: .am), time(0, 0), "12 AM is midnight")
        XCTAssertEqual(read("12", twelveHour: true, half: .pm), time(12, 0), "12 PM is noon")
        XCTAssertEqual(read("1430", twelveHour: true, half: .am), time(14, 30))
        XCTAssertEqual(read("930", twelveHour: true, half: .pm), time(21, 30))
        XCTAssertEqual(read("930", twelveHour: true, half: .am), time(9, 30))
        XCTAssertEqual(TypedTimeReading.half(for: "0", current: .pm), .am)
        XCTAssertEqual(TypedTimeReading.half(for: "1430", current: .am), .pm)
        XCTAssertEqual(TypedTimeReading.half(for: "930", current: .pm), .pm)
    }

    /// A changed half with nothing typed is an entry of its own; the same
    /// half with nothing typed is no change.
    func testAHalfAloneIsAnEntry() {
        XCTAssertEqual(read("", twelveHour: true, half: .pm, value: 9 * 60), time(21, 0))
        XCTAssertEqual(read("", twelveHour: true, half: .am, value: 21 * 60 + 15), time(9, 15))
        XCTAssertEqual(read("", twelveHour: true, half: .am, value: 9 * 60), .empty)
        XCTAssertEqual(read("", twelveHour: false, half: .pm, value: 9 * 60), .empty)
    }

    // MARK: The digits typed

    func testTheTakenValueIsReplacedOrEmptied() {
        var digits = TypedTimeDigits()
        digits.append("7")
        XCTAssertEqual(digits.text, "7")
        for digit in "3045" { digits.append(digit) }
        XCTAssertEqual(digits.text, "7304", "a fifth digit does nothing")
        digits.append("x")
        XCTAssertEqual(digits.text, "7304")
        digits.deleteLast()
        XCTAssertEqual(digits.text, "730")

        digits.take()
        digits.append("1")
        XCTAssertEqual(digits.text, "1", "after a wrong end the next digit starts again")

        var fresh = TypedTimeDigits()
        fresh.deleteLast()
        XCTAssertTrue(fresh.isEmpty)
        XCTAssertFalse(fresh.taken, "Delete on the taken value empties the entry")
    }

    // MARK: The grid

    func testTheFiveMinuteGrid() {
        let cases: [(Int, Int)] = [(7 * 60 + 1, 7 * 60), (7 * 60 + 2, 7 * 60), (7 * 60 + 3, 7 * 60 + 5),
                                   (7 * 60 + 4, 7 * 60 + 5), (7 * 60 + 58, 8 * 60), (7 * 60 + 59, 8 * 60),
                                   (23 * 60 + 58, 23 * 60 + 55), (23 * 60 + 59, 23 * 60 + 55), (0, 0)]
        for (typed, rounded) in cases {
            XCTAssertEqual(TypedTimeReading.round(typed, step: 5), rounded, "\(typed)")
        }
        XCTAssertEqual(TypedTimeReading.round(7 * 60 + 3, step: 1), 7 * 60 + 3)
    }

    // MARK: The preview

    private func previewText(_ digits: String, twelveHour: Bool, half: TypedTimeHalf = .am,
                             _ identifier: String) -> (String, String) {
        var components = Locale.Components(identifier: identifier)
        components.hourCycle = twelveHour ? .oneToTwelve : .zeroToTwentyThree
        let runs = TypedTimeReading.preview(digits, twelveHour: twelveHour, half: half,
                                            locale: Locale(components: components))
        return (runs.map(\.text).joined(), runs.filter(\.typed).map(\.text).joined())
    }

    func testThePreviewMarksWhatWasTyped() {
        let nine = previewText("9", twelveHour: false, "ru")
        XCTAssertEqual(nine.0, "09:00")
        XCTAssertEqual(nine.1, "9")

        let late = previewText("2145", twelveHour: false, "en")
        XCTAssertEqual(late.0, "21:45")
        XCTAssertEqual(late.1, "2145")

        let twelve = previewText("930", twelveHour: true, half: .pm, "en")
        XCTAssertTrue(twelve.0.hasPrefix("9:30"), twelve.0)
        XCTAssertTrue(twelve.0.contains("PM"), twelve.0)
        XCTAssertEqual(twelve.1, "930")
    }

    /// Digits that are no time yet show as typed, in the same pattern.
    func testDigitsOnTheWayShowAsTyped() {
        let partial = previewText("193", twelveHour: false, "en")
        XCTAssertEqual(partial.0, "01:93")
        XCTAssertEqual(partial.1, "193")
    }

    // MARK: Days with a clock change

    private func berlin() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Berlin")!
        return calendar
    }

    func testASkippedTimeHasNoDate() {
        let calendar = berlin()
        // 2026-03-29: the clocks jump from 02:00 to 03:00.
        let day = calendar.date(from: DateComponents(year: 2026, month: 3, day: 29, hour: 12))!
        XCTAssertNil(TypedTimeDay.date(on: day, minutes: 2 * 60 + 30, calendar: calendar))
        XCTAssertNotNil(TypedTimeDay.date(on: day, minutes: 3 * 60 + 30, calendar: calendar))
        XCTAssertNotNil(TypedTimeDay.date(on: day, minutes: 1 * 60 + 59, calendar: calendar))
    }

    func testATimeShownTwiceIsTheFirst() {
        let calendar = berlin()
        // 2026-10-25: the clocks fall back from 03:00 to 02:00.
        let day = calendar.date(from: DateComponents(year: 2026, month: 10, day: 25, hour: 12))!
        let found = TypedTimeDay.date(on: day, minutes: 2 * 60 + 30, calendar: calendar)!
        XCTAssertEqual(calendar.timeZone.secondsFromGMT(for: found), 2 * 3600, "summer time, the first pass")
        XCTAssertEqual(TypedTimeDay.minutes(of: found, calendar: calendar), 2 * 60 + 30)
    }
}
