import XCTest
import SwiftUI
@testable import BabyBloom

#if targetEnvironment(simulator)
/// A week hint's "no" on Home's notice card: a button of its own after the
/// action, a full tap target, and absent where the notice has none.
@MainActor
final class NoticeDeclineTests: XCTestCase {

    private let accessibility = HostedAccessibility()

    override func tearDown() {
        accessibility.close()
        super.tearDown()
    }

    private struct Card: View {
        let notice: SleepNoticeContent
        @AccessibilityFocusState private var focused: Bool

        var body: some View {
            BBNoticeCard(notice: notice, isFocused: $focused, onAction: { _ in }, onClose: {},
                         onHideForToday: { _ in }, onTurnOff: { _ in }, onDecline: {})
        }
    }

    private func content(_ hint: SleepHint) -> SleepNoticeContent {
        let schedule = SleepSchedule(wakeMinutes: 427, bedtimeMinutes: 1173, napCount: nil, hintsOn: true,
                                     wakeIsSet: true, bedtimeIsSet: true)
        let plan = SleepDayPlan.make(row: SleepUsualTable.row(month: 6), schedule: schedule,
                                     fit: nil, facts: .init(wakeMinutes: 427), now: 480)
        return SleepNoticeContent(notice: .hint(hint), plan: plan, schedule: schedule,
                                  age: .init(month: 6, isCorrected: false), weakEvidence: false)
    }

    private func elements(_ hint: SleepHint, width: CGFloat = 320) throws -> [HostedAccessibility.Element] {
        let root = try accessibility.host(Card(notice: content(hint)).padding(16).frame(width: width),
                                          size: CGSize(width: width, height: 900))
        return accessibility.elements(root, automation: true)
    }

    func testTheNoIsAButtonAfterTheAction() throws {
        let shift = SleepWeekShift.BedtimeShift(direction: .later, gapMinutes: 50, bedtimeMinutes: 1410,
                                                scheduleBedtimeMinutes: 1380)
        let elements = try elements(.weekBedtime(shift))
        let action = try XCTUnwrap(elements.first { $0.identifier == "home.notice.action" }, "\(elements)")
        let decline = try XCTUnwrap(elements.first { $0.identifier == "home.notice.decline" }, "\(elements)")
        XCTAssertEqual(decline.label, content(.weekBedtime(shift)).decline)
        for button in [action, decline] {
            XCTAssertTrue(button.traits.contains(.button), "\(button)")
            XCTAssertGreaterThanOrEqual(button.frame.height, 43.5, "\(button)")
            XCTAssertGreaterThanOrEqual(button.frame.width, 43.5, "\(button)")
        }
        let order = elements.map(\.identifier)
        XCTAssertLessThan(try XCTUnwrap(order.firstIndex(of: "home.notice.action")),
                          try XCTUnwrap(order.firstIndex(of: "home.notice.decline")))
        // Beside it on one line, or under it, never above or before it.
        XCTAssertTrue(decline.frame.minY >= action.frame.maxY - 0.5 || abs(decline.frame.midY - action.frame.midY) < 1
                      && decline.frame.minX >= action.frame.maxX, "\(action) \(decline)")
    }

    func testAVariedWakeHasNeitherButton() throws {
        let ids = try elements(.weekWake(.spread(minutes: 75))).map(\.identifier)
        XCTAssertFalse(ids.contains("home.notice.action"), "\(ids)")
        XCTAssertFalse(ids.contains("home.notice.decline"), "\(ids)")
    }

    func testAHintOfTheDayHasNoNo() throws {
        let ids = try elements(.napCountMisfit).map(\.identifier)
        XCTAssertTrue(ids.contains("home.notice.action"), "\(ids)")
        XCTAssertFalse(ids.contains("home.notice.decline"), "\(ids)")
    }
}
#endif
