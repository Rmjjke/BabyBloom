import XCTest
import UIKit
@testable import BabyBloom

/// The part picker's form, by measuring the words, and the day strip's bars.
@MainActor
final class BBPartPickerTests: XCTestCase {

    override func tearDown() {
        FitLanguage.restore()
        super.tearDown()
    }

    /// One segment less its insets: 84 pt in a 320 pt phone's 288 column,
    /// 201.3 in the iPad's 640.
    func testTheSegmentsHoldAWordNoWiderThanOneSegmentLessEight() {
        XCTAssertTrue(BBPartPicker<Part>.usesSegments(widestWord: 84, column: 288))
        XCTAssertFalse(BBPartPicker<Part>.usesSegments(widestWord: 84.5, column: 288))
        XCTAssertTrue(BBPartPicker<Part>.usesSegments(widestWord: 201.3, column: 640))
        XCTAssertFalse(BBPartPicker<Part>.usesSegments(widestWord: 201.4, column: 640))
    }

    /// Measured, not by language: at Large on a 320 pt phone the English
    /// words take the segments and the German ones the menu; at AX2 English
    /// takes the menu too.
    func testTheFormFollowsTheMeasuredWords() {
        func widest(_ language: SupportedLanguage, _ category: UIContentSizeCategory) -> CGFloat {
            FitLanguage.real(language).apply()
            return ["rhythm.part.days", "rhythm.part.trends", "rhythm.part.day_rhythm"]
                .map { BBPartPicker<Part>.wordWidth($0.l, category: category) }.max() ?? 0
        }
        XCTAssertTrue(BBPartPicker<Part>.usesSegments(widestWord: widest(.en, .large), column: 288))
        XCTAssertFalse(BBPartPicker<Part>.usesSegments(widestWord: widest(.de, .large), column: 288))
        XCTAssertFalse(BBPartPicker<Part>.usesSegments(widestWord: widest(.en, .accessibilityLarge), column: 288))
    }

    // MARK: - The strip

    private func segment(_ start: Double, _ end: Double, night: Bool = true) -> SleepDayFeed.Segment {
        SleepDayFeed.Segment(start: start, end: end, isNight: night)
    }

    func testAPieceAndAGapNarrowerThanTwoPointsAreDrawnTwoWide() {
        // 240 pt: a minute is a sixth of a point.
        let minute = 1.0 / 1440
        let bars = BBDayStrip.bars([segment(0, 120 * minute), segment(125 * minute, 360 * minute),
                                    segment(600 * minute, 601 * minute, night: false)], width: 240)
        XCTAssertEqual(bars.count, 3)
        XCTAssertEqual(bars[1].x - (bars[0].x + bars[0].width), 2, accuracy: 1e-9)
        XCTAssertEqual(bars[2].width, 2, accuracy: 1e-9)
        XCTAssertFalse(bars[2].isNight)
    }

    func testPiecesThatTouchAreOneBarAndNoneLeavesTheTrack() {
        let bars = BBDayStrip.bars([segment(0.5, 0.6), segment(0.6, 0.7), segment(0.9999, 1)], width: 240)
        XCTAssertEqual(bars.count, 2)
        XCTAssertEqual(bars[0].width, 48, accuracy: 1e-9)
        XCTAssertEqual(bars[1].x + bars[1].width, 240, accuracy: 1e-9)
        XCTAssertEqual(bars[1].width, 2, accuracy: 1e-9)
    }

    /// A piece widened at the trailing edge is pulled back; landing on the
    /// bar before, it joins it rather than hiding the gap.
    func testAPiecePulledBackFromTheEndJoinsTheBarBefore() {
        let bars = BBDayStrip.bars([segment(236.0 / 240, 237.0 / 240), segment(239.0 / 240, 1)], width: 240)
        XCTAssertEqual(bars, [BBDayStrip.Bar(x: 236, width: 4, isNight: true)])
    }

    func testANapInsideANightMovesNeither() {
        let bars = BBDayStrip.bars([segment(0, 0.25), segment(0.1, 0.2, night: false)], width: 240)
        XCTAssertEqual(bars, [BBDayStrip.Bar(x: 0, width: 60, isNight: true),
                              BBDayStrip.Bar(x: 24, width: 24, isNight: false)])
    }

    private struct Part: BBPickerPart {
        var word: String
        var identifier: String
    }
}
