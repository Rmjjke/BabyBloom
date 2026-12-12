import XCTest
@testable import BabyBloom

/// A running timer reads as the Live Activity and the system Clock draw it.
final class BBElapsedTimerTests: XCTestCase {

    func testNoLeadingZeroUnderAnHour() {
        XCTAssertEqual(BBElapsedTimer.formatted(0), "0:00")
        XCTAssertEqual(BBElapsedTimer.formatted(45), "0:45")
        XCTAssertEqual(BBElapsedTimer.formatted(60), "1:00")
        XCTAssertEqual(BBElapsedTimer.formatted(30 * 60), "30:00")
        XCTAssertEqual(BBElapsedTimer.formatted(59 * 60 + 59), "59:59")
    }

    func testHoursFromAnHourOnWithTwoDigitMinutes() {
        XCTAssertEqual(BBElapsedTimer.formatted(3600), "1:00:00")
        XCTAssertEqual(BBElapsedTimer.formatted(3600 + 10 * 60), "1:10:00")
        XCTAssertEqual(BBElapsedTimer.formatted(10 * 3600), "10:00:00")
    }
}
