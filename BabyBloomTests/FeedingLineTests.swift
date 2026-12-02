import XCTest
@testable import BabyBloom

/// Home's next-feeding line: when it shows which time, and in what words.
final class FeedingLineTests: XCTestCase {

    private func at(_ time: String) throws -> Date {
        try XCTUnwrap(AppClock.parse("2026-11-30T\(time)"))
    }

    private var approx: String { String(format: "dayplan.approx_fmt".l, "").trimmingCharacters(in: .whitespaces) }

    func testTheForecastIsTheWidgetsArithmetic() throws {
        let starts = try ["12:30:00", "09:50:00", "06:40:00"].map(at)
        let forecast = try XCTUnwrap(FeedingRhythm.forecast(newestFirst: starts, ageMonths: 4))
        XCTAssertEqual(forecast.last, starts[0])
        XCTAssertEqual(forecast.next, FeedingRhythm.nextFeed(afterLastFeedingAt: starts[0], ageMonths: 4,
                                                             recentFeedings: starts))
        // Seven feedings 150 min apart, three older ones an hour apart: only
        // the newest seven set the rhythm, so the gap is 150 min plus the grace.
        let newest = (0..<7).map { starts[0].addingTimeInterval(Double(-$0) * 9000) }
        let older = (1...3).map { newest[6].addingTimeInterval(Double(-$0) * 3600) }
        let gap = try XCTUnwrap(FeedingRhythm.forecast(newestFirst: newest + older, ageMonths: 4))
            .next.timeIntervalSince(starts[0])
        XCTAssertEqual(gap, FeedingRhythm.interval(ageMonths: 4, recentFeedings: newest))
        XCTAssertEqual(gap, 160 * 60, "not the 130 min all ten would give")
        XCTAssertNil(FeedingRhythm.forecast(newestFirst: [], ageMonths: 4))
        XCTAssertNil(FeedingRhythm.forecast(newestFirst: starts, ageMonths: 12))
    }

    func testAheadTheForecastThenTheLastFeedingForTwelveHours() throws {
        let forecast = FeedingRhythm.Forecast(last: try at("12:30:00"), next: try at("15:42:40"))
        XCTAssertEqual(FeedingLine.read(forecast, now: try at("15:42:39")), .next(forecast.next))
        XCTAssertEqual(FeedingLine.read(forecast, now: forecast.next), .last(forecast.last))
        XCTAssertEqual(FeedingLine.read(forecast, now: forecast.last.addingTimeInterval(FeedingLine.shownFor)),
                       .last(forecast.last))
        XCTAssertNil(FeedingLine.read(forecast, now: forecast.last.addingTimeInterval(FeedingLine.shownFor + 1)))
        XCTAssertNil(FeedingLine.read(nil, now: forecast.next))
    }

    /// The forecast with "≈" and rounded to 5 min; the last feeding exact.
    func testTheWords() throws {
        let next = FeedingLine.next(try at("15:42:40")).text
        XCTAssertEqual(next.label, "nextsleep.next_feeding".l)
        XCTAssertEqual(next.value, SleepPlanText.plannedTime(15 * 60 + 45))
        XCTAssertTrue(next.value.shown.contains(approx))
        XCTAssertFalse(next.value.spoken.contains(approx), "VoiceOver says the word")

        let last = FeedingLine.last(try at("13:12:00")).text
        XCTAssertEqual(last.label, "nextsleep.last_feeding".l)
        XCTAssertEqual(last.value.shown, SleepPlanText.clock(try at("13:12:00")))
        XCTAssertFalse(last.value.shown.contains(approx))
    }
}
