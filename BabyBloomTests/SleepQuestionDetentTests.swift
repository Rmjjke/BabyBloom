import SwiftUI
import XCTest
@testable import BabyBloom

/// The question sheet opens at the large detent at the accessibility sizes
/// and in regular width (the iPad, where the medium one floats short); in
/// compact width below them it opens medium.
@MainActor
final class SleepQuestionDetentTests: XCTestCase {

    func testTheQuestionSheetOpensLargeInRegularWidthAndAtAccessibilitySizes() {
        for size in [DynamicTypeSize.large, .xxxLarge] {
            XCTAssertFalse(BBSleepQuestionSheet.opensLarge(at: size, width: .compact), "\(size), compact")
            XCTAssertFalse(BBSleepQuestionSheet.opensLarge(at: size, width: nil), "\(size), no width")
            XCTAssertTrue(BBSleepQuestionSheet.opensLarge(at: size, width: .regular), "\(size), regular")
        }
        for size in [DynamicTypeSize.accessibility1, .accessibility2] {
            XCTAssertTrue(BBSleepQuestionSheet.opensLarge(at: size, width: .compact), "\(size), compact")
            XCTAssertTrue(BBSleepQuestionSheet.opensLarge(at: size, width: .regular), "\(size), regular")
        }
    }
}
