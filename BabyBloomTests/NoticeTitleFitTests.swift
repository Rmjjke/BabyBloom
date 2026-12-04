import XCTest
import SwiftUI
import UIKit
@testable import BabyBloom

/// A notice's title steps down as `BBSteppedText` does: only where its widest
/// word misses its column, to the first of AX1's, xxxLarge's … Large's sizes
/// at which every word fits, never above the reader's. The column is the
/// 220 pt a title has beside the card's corner control on a 320-pt phone.
@MainActor
final class NoticeTitleFitTests: XCTestCase {

    private let column: CGFloat = 220
    private let reader = UIContentSizeCategory.accessibilityLarge
    private let key = "planhint.early_bedtime_offer_title"

    override func tearDown() {
        FitLanguage.restore()
        super.tearDown()
    }

    /// fi «Nukkumaanmenon» is wider than 220 pt at AX2 and broke inside the
    /// word; the title takes the first smaller size at which it fits.
    func testAWordWiderThanTheColumnStepsTheTitleDown() throws {
        let language = FitLanguage.real(.fi)
        language.apply()
        let title = key.l
        let heading = BBSteppedText(title, face: .noticeTitle, category: reader)
        XCTAssertGreaterThan(widestWord(title, size: heading.naturalSize, language), column,
                             "«\(title)» fits \(column) at AX2: nothing to step")
        let step = try XCTUnwrap(PercentileLabel.steps.first {
            widestWord(title, size: heading.steppedSize($0), language) <= column
        }, "no step fits «\(title)» in \(column)")

        let drawn = fitted(heading, language)
        let atStep = fitted(BBSteppedText(title, face: .noticeTitle, stepping: false, category: step), language)
        let atReader = fitted(BBSteppedText(title, face: .noticeTitle, stepping: false, category: reader), language)
        XCTAssertEqual(drawn.height, atStep.height, accuracy: 0.5, "not set at \(step.rawValue)'s size")
        XCTAssertLessThan(drawn.height, atReader.height, "set at the reader's size, broken inside a word")
        XCTAssertLessThanOrEqual(drawn.width, column + 0.5)
    }

    /// en «Bedtime can be earlier today» has no word wider than 220 pt at
    /// AX2, so it wraps between words at the reader's size.
    func testAShortTitleKeepsTheReadersSize() {
        let language = FitLanguage.real(.en)
        language.apply()
        let title = key.l
        let heading = BBSteppedText(title, face: .noticeTitle, category: reader)
        XCTAssertLessThanOrEqual(widestWord(title, size: heading.naturalSize, language), column,
                                 "«\(title)» misses \(column) at AX2")

        let drawn = fitted(heading, language)
        let atReader = fitted(BBSteppedText(title, face: .noticeTitle, stepping: false, category: reader), language)
        let atAX1 = fitted(BBSteppedText(title, face: .noticeTitle, stepping: false,
                                         category: .accessibilityMedium), language)
        XCTAssertEqual(drawn.height, atReader.height, accuracy: 0.5, "stepped down")
        XCTAssertGreaterThan(abs(atReader.height - atAX1.height), 4, "the sizes are too close to tell apart")
    }

    // MARK: - Measuring

    private func widestWord(_ text: String, size: CGFloat, _ language: FitLanguage) -> CGFloat {
        FitMeasure.widestUnit(text, font: BBSteppedText.Face.noticeTitle.font(size),
                              locale: language.environmentLocale)
    }

    /// The title's own size when the card leaves it the column.
    private func fitted(_ heading: BBSteppedText, _ language: FitLanguage) -> CGSize {
        UIHostingController(rootView: heading
            .environment(\.legibilityWeight, .regular)
            .environment(\.locale, language.environmentLocale))
            .sizeThatFits(in: CGSize(width: column, height: 4000))
    }
}
