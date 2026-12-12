import XCTest
import UIKit
@testable import BabyBloom

/// The trends' view rules: the part picker with two parts, the period words
/// in their fixed segments, the line split at its gaps, the scale, and the
/// words a point and a card read.
@MainActor
final class RhythmTrendsViewTests: XCTestCase {

    private typealias Part = RhythmView.Part

    override func tearDown() {
        FitLanguage.restore()
        super.tearDown()
    }

    private let calendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }()

    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    private func point(_ start: Date, _ value: Double?, span: SleepTrends.Span = .day,
                       usual: ClosedRange<Double> = 600...700) -> SleepTrends.Point {
        SleepTrends.Point(start: start, last: start, span: span, fullDays: value == nil ? 0 : 1, value: value,
                          usual: usual)
    }

    // MARK: - The part picker

    func testTheScreenOffersDaysTrendsAndDayRhythm() {
        XCTAssertEqual(Part.built, [.days, .trends, .dayRhythm])
        XCTAssertEqual(Part.built.map(\.identifier),
                       ["rhythm.part.days", "rhythm.part.trends", "rhythm.part.day_rhythm"])
    }

    /// Two parts: a segment is (288 − 8 − 2) ÷ 2 = 139 on a 320 pt phone, so a word up to 131.
    func testTwoSegmentsHoldAWordNoWiderThanOneSegmentLessEight() {
        XCTAssertTrue(BBPartPicker<Part>.usesSegments(widestWord: 131, column: 288, count: 2))
        XCTAssertFalse(BBPartPicker<Part>.usesSegments(widestWord: 131.5, column: 288, count: 2))
    }

    func testEnglishTakesTheSegmentsAtLargeAndTheMenuAtAX2() {
        FitLanguage.real(.en).apply()
        let widest = { (category: UIContentSizeCategory) in
            Part.built.map { BBPartPicker<Part>.wordWidth($0.word, category: category) }.max() ?? 0
        }
        let count = Part.built.count
        XCTAssertTrue(BBPartPicker<Part>.usesSegments(widestWord: widest(.large), column: 288, count: count))
        XCTAssertFalse(BBPartPicker<Part>.usesSegments(widestWord: widest(.accessibilityLarge), column: 288,
                                                      count: count))
    }

    // MARK: - The period picker

    /// Four fixed 13 pt segments of 68.5 on a 320 pt phone: (288 − 8 − 6) ÷ 4.
    func testEveryPeriodWordFitsItsSegmentInEveryLanguage() {
        let segment: CGFloat = (288 - 8 - 6) / 4
        var font = UIFont.systemFont(ofSize: 13, weight: .semibold)
        if let rounded = font.fontDescriptor.withDesign(.rounded) { font = UIFont(descriptor: rounded, size: 13) }
        for language in SupportedLanguage.available {
            FitLanguage.real(language).apply()
            for period in SleepTrends.Period.allCases {
                let width = ceil((period.word as NSString).size(withAttributes: [.font: font]).width)
                XCTAssertLessThanOrEqual(width, segment, "\(language.rawValue) \(period.word): \(width)")
            }
        }
    }

    func testThePeriodIsKeptUnderItsKeyAsItsName() {
        XCTAssertEqual(SleepTrends.Period.storageKey, "rhythm.trends.period")
        XCTAssertEqual(SleepTrends.Period.allCases.map(\.rawValue), ["week", "month", "six_months", "year"])
        XCTAssertEqual(SleepTrends.Period.allCases.compactMap(\.identifier),
                       ["rhythm.trends.period.week", "rhythm.trends.period.month",
                        "rhythm.trends.period.six_months", "rhythm.trends.period.year"])
    }

    // MARK: - The line and the band

    func testTheLineBreaksAtEveryGapAndALonePointIsARunOfOne() {
        let start = day(2026, 12, 1)
        let points = [600, nil, 620, 630, nil, nil, 640].enumerated().map { index, value in
            point(calendar.date(byAdding: .day, value: index, to: start)!, value.map(Double.init))
        }
        let runs = TrendRuns.runs(points)
        XCTAssertEqual(runs.map { $0.points.map(\.x) }, [[0], [2, 3], [6]])
        XCTAssertEqual(runs.map(\.index), [0, 1, 2])
    }

    func testTheBandReachesHalfAStepPastBothEnds() {
        let points = [point(day(2026, 12, 1), 600, usual: 500...600), point(day(2026, 12, 2), nil, usual: 510...610)]
        let band = TrendRuns.band(points)
        XCTAssertEqual(band.map(\.x), [-0.5, 0, 1, 1.5])
        XCTAssertEqual(band.first?.low, 500)
        XCTAssertEqual(band.last?.high, 610)
    }

    func testTheScaleHoldsTheBandAndThePointsAndMissesZero() {
        let card = SleepTrends.Card(metric: .night, points: [point(day(2026, 12, 1), 560, usual: 615...705)],
                                    average: 560, fullDays: 1)
        let scale = TrendScale(card: card)
        XCTAssertLessThan(scale.domain.lowerBound, 560.0 / 60)
        XCTAssertGreaterThan(scale.domain.upperBound, 705.0 / 60)
        XCTAssertGreaterThan(scale.domain.lowerBound, 0)
        XCTAssertLessThanOrEqual(scale.ticks.count, 3)
        XCTAssertGreaterThanOrEqual(scale.ticks.count, 1)
        XCTAssertTrue(scale.ticks.allSatisfy { scale.domain.contains($0) && $0 == $0.rounded() })
    }

    func testNapsAreAWholeNumberScale() {
        let card = SleepTrends.Card(metric: .naps, points: [point(day(2026, 12, 1), 2.4, usual: 2...3)],
                                    average: 2.4, fullDays: 1)
        let scale = TrendScale(card: card)
        XCTAssertEqual(scale.y(2.4), 2.4)
        XCTAssertTrue(scale.ticks.allSatisfy { $0 == $0.rounded() })
        XCTAssertEqual(scale.label(2), "2")
    }

    // MARK: - The words

    func testAPointWithNoFigureSaysWhy() {
        FitLanguage.real(.en).apply()
        XCTAssertEqual(TrendText.pointValue(point(day(2026, 12, 1), nil), metric: .night),
                       "rhythm.trends.point_not_full_a11y".l)
        XCTAssertEqual(TrendText.pointValue(point(day(2026, 12, 1), nil, span: .week), metric: .night),
                       "rhythm.trends.point_too_few_a11y".l)
        XCTAssertEqual(TrendText.pointValue(point(day(2026, 12, 1), 645), metric: .night), DurationText.minutes(645))
    }

    func testTheNapsAverageIsLabelThenValueWithOneDecimal() {
        FitLanguage.real(.en).apply()
        let card = SleepTrends.Card(metric: .naps, points: [], average: 7.0 / 3, fullDays: 3)
        XCTAssertEqual(TrendText.average(card), String(format: "rhythm.trends.naps_value_fmt".l, (7.0 / 3).appDecimal(1)))
        XCTAssertTrue(TrendText.average(card).contains("2.3"))
        let night = SleepTrends.Card(metric: .night, points: [], average: 644.6, fullDays: 3)
        XCTAssertEqual(TrendText.average(night), DurationText.minutes(645))
    }

    func testTheXLabelsFallOnEverySeventhDayAndEachMonthsFirstWeek() {
        let days = (0..<30).map { point(calendar.date(byAdding: .day, value: $0, to: day(2026, 11, 9))!, 600) }
        XCTAssertEqual(TrendText.labelIndices(days, period: .month, calendar: calendar), [0, 7, 14, 21, 28])
        XCTAssertEqual(TrendText.labelIndices(Array(days.prefix(7)), period: .week, calendar: calendar),
                       Array(0..<7))
        // Mondays from 19 October: 2 November is the first week of November, 7 December of December.
        let weeks = (0..<8).map {
            point(calendar.date(byAdding: .day, value: 7 * $0, to: day(2026, 10, 19))!, 600, span: .week)
        }
        XCTAssertEqual(TrendText.labelIndices(weeks, period: .sixMonths, calendar: calendar), [2, 7])
    }
}
