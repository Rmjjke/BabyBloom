import XCTest
@testable import BabyBloom

/// The times Add Sleep opens with when nothing was handed in.
final class SleepAddDefaultsTests: XCTestCase {

    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func minutesBeforeNow(_ date: Date) -> Int { Int(now.timeIntervalSince(date) / 60) }

    func testTwoMonthsOpenWithTheUsualNapBeforeNow() {
        // The 2-month row: 5 h 45 over 5 naps is 69 min, down to 65.
        let times = SleepAddDefaults.times(now: now, month: 2, lastSleepEnd: nil, stillAsleep: false)
        XCTAssertEqual(times.end, now)
        XCTAssertEqual(minutesBeforeNow(times.start), 65)
    }

    func testNineMonthsOpenWithTheUsualNapBeforeNow() {
        // 2 h 45 over 2 naps is 82 min, down to 80.
        let times = SleepAddDefaults.times(now: now, month: 9, lastSleepEnd: nil, stillAsleep: false)
        XCTAssertEqual(minutesBeforeNow(times.start), 80)
    }

    func testAnAgeWithNoNapInItsRowTakesTheOldestRowThatHasOne() {
        // Past the table's last month there is no row; 36 months is the oldest
        // with a nap: 1 h 30 over 1 nap.
        XCTAssertEqual(SleepAddDefaults.napMinutes(month: 40), 90)
        XCTAssertEqual(SleepAddDefaults.napMinutes(month: 40), SleepAddDefaults.napMinutes(month: 36))
    }

    func testFellAsleepIsNeverBeforeTheLastSleepEnded() {
        let lastEnd = now.addingTimeInterval(-20 * 60)
        let times = SleepAddDefaults.times(now: now, month: 9, lastSleepEnd: lastEnd, stillAsleep: false)
        XCTAssertEqual(times.start, lastEnd)
        // An older one leaves the nap length as it is.
        let old = SleepAddDefaults.times(now: now, month: 9, lastSleepEnd: now.addingTimeInterval(-3 * 3600),
                                         stillAsleep: false)
        XCTAssertEqual(minutesBeforeNow(old.start), 80)
    }

    func testStillAsleepStartsNow() {
        let times = SleepAddDefaults.times(now: now, month: 2, lastSleepEnd: nil, stillAsleep: true)
        XCTAssertEqual(times.start, now)
    }

    func testATimeHandedInStands() {
        let handed = now.addingTimeInterval(-7 * 60)
        let times = SleepAddDefaults.times(now: now, month: 2, lastSleepEnd: now.addingTimeInterval(-2 * 60),
                                           stillAsleep: false, handedStart: handed)
        XCTAssertEqual(times.start, handed)
        XCTAssertEqual(times.end, now)
        let ended = SleepAddDefaults.times(now: now, month: 2, lastSleepEnd: nil, stillAsleep: false,
                                           handedEnd: handed)
        XCTAssertEqual(ended.end, handed)
    }
}
