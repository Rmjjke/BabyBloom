import SwiftUI
import UIKit
import WidgetKit
import XCTest
@testable import BabyBloom

/// The sleep button's widgets as they draw: the refusal lines' fit in every
/// language, and what the 1.6 switch takes away.
@MainActor
final class WidgetSleepWidgetTests: XCTestCase {

    private let accessibility = HostedAccessibility()

    override func tearDown() async throws {
        accessibility.close()
        FitLanguage.restore()
    }

    /// The line's room at the 16 pt margin: on the 375 pt phone, the small's
    /// 116 pt content and the medium's right column inside its 2 pt padding
    /// and beside the 20 pt gap; and the 10.2" iPad's small, the narrowest
    /// widget the line is drawn in.
    private static let slots: [(family: String, width: CGFloat)] = [
        ("small", 148 - 32),
        ("medium", (321 - 32 - 4 - 20) / 2),
        ("10.2-inch iPad small", 141 - 32),
    ]

    /// Each refusal line fits its two lines at its smallest scale. Measured
    /// with no line limit at 0.8 of its size: a line taller than two lines
    /// there is one the widget would cut. A miss is a copy question, so it
    /// fails here with its language and key rather than being shortened.
    func testEveryRefusalLineFitsTwoLinesAtItsSmallestScale() throws {
        let size: CGFloat = 12 * 0.8
        var misses: [String] = []
        for language in SupportedLanguage.available {
            FitLanguage.real(language).apply()
            let twoLines = height(Text("A\nA").font(.system(size: size, weight: .semibold, design: .rounded)),
                                  width: .greatestFiniteMagnitude, language: language)
            for reason in [WidgetRefusal.Reason.running, .overlap, .ended] {
                for slot in Self.slots {
                    let measured = height(WidgetRefusalLine(reason: reason, fontSize: size, lineLimit: nil),
                                          width: slot.width, language: language)
                    if measured > twoLines + 0.5 {
                        misses.append("\(language.rawValue) \(WidgetRefusalLine.key(reason)) in the \(slot.family) "
                                      + "(\(Int(slot.width)) pt): \(measured) pt tall, two lines are \(twoLines)")
                    }
                }
            }
        }
        XCTAssertGreaterThanOrEqual(SupportedLanguage.available.count, 15)
        XCTAssertTrue(misses.isEmpty, "Longer than two lines at 0.8:\n" + misses.joined(separator: "\n"))
    }

    /// Off, the Sleep kind is offered in no size, a placed one draws the
    /// feeding widget, and the medium is 1.5.0's: the name, no sleep capsule.
    func testWithTheReleaseOffThereIsNoSleepButton() throws {
        forceRhythm(false)
        FitLanguage.real(.en).apply()
        XCTAssertEqual(BabyBloomSleepWidgetView.supportedFamilies, [])

        let entry = Self.entry(rhythmOn: ReleaseFlag.rhythm.isOn)
        let medium = try elements(BabyBloomMediumWidgetView(entry: entry), size: CGSize(width: 321, height: 148))
        XCTAssertTrue(medium.contains { $0.label.contains("Vlad") }, "the name line left: \(medium)")
        XCTAssertFalse(medium.contains(where: isSleepControl), "\(medium)")

        let small = try elements(BabyBloomSleepWidgetView(entry: entry), size: CGSize(width: 148, height: 148))
        XCTAssertFalse(small.contains(where: isSleepControl), "\(small)")
        XCTAssertTrue(small.contains { $0.label == "button.start_feeding".l }, "not the feeding widget: \(small)")
    }

    /// On, the kind is one small widget and the medium has its capsule row:
    /// the feeding and the sleep capsule, and no name line.
    func testWithTheReleaseOnTheMediumHasTheCapsuleRow() throws {
        forceRhythm(true)
        FitLanguage.real(.en).apply()
        XCTAssertEqual(BabyBloomSleepWidgetView.supportedFamilies, [.systemSmall])

        let entry = Self.entry(rhythmOn: ReleaseFlag.rhythm.isOn)
        let medium = try elements(BabyBloomMediumWidgetView(entry: entry), size: CGSize(width: 321, height: 148))
        XCTAssertFalse(medium.contains { $0.label.contains("Vlad") }, "the name line stayed: \(medium)")
        XCTAssertEqual(sleepControls(medium).count, 1, "\(medium)")
        XCTAssertTrue(medium.contains { $0.label == "button.start_feeding".l }, "\(medium)")

        let small = try elements(BabyBloomSleepWidgetView(entry: entry), size: CGSize(width: 148, height: 148))
        XCTAssertEqual(sleepControls(small).count, 1, "\(small)")
    }

    // MARK: -

    /// Fed an hour ago, awake since a nap ended 85 minutes ago.
    private static func entry(rhythmOn: Bool) -> BabyBloomEntry {
        let now = Date()
        return BabyBloomEntry(date: now, babyName: "Vlad", lastFeedingTime: now.addingTimeInterval(-3600),
                              sleepStartTime: now.addingTimeInterval(-148 * 60), lastSleepDuration: "1 h 3 min",
                              todayFeedingCount: 6, isAsleep: false, nextFeedingTime: now.addingTimeInterval(4320),
                              lastSleepEnd: now.addingTimeInterval(-85 * 60), hasLoggedASleep: true,
                              rhythmOn: rhythmOn)
    }

    private func isSleepControl(_ element: HostedAccessibility.Element) -> Bool {
        element.identifier == "widget.sleep_control" || element.label == "sleeplog.fell_asleep".l
    }

    /// The capsules, not their titles: the title inside a capsule reads the
    /// same label, so only the outermost of nested matches is one control.
    /// With the glyph hidden from VoiceOver the title can report the
    /// capsule's own frame: matches on one frame are one control too.
    private func sleepControls(_ elements: [HostedAccessibility.Element]) -> [HostedAccessibility.Element] {
        let matches = elements.filter(isSleepControl)
        let outermost = matches.filter { inner in
            !matches.contains { $0.frame != inner.frame && $0.frame.contains(inner.frame) }
        }
        return outermost.reduce(into: []) { controls, match in
            if !controls.contains(where: { $0.frame == match.frame }) { controls.append(match) }
        }
    }

    /// The widget inside the margin the system gives it.
    private func elements<V: View>(_ view: V, size: CGSize) throws -> [HostedAccessibility.Element] {
        let root = try accessibility.host(view.padding(16).frame(width: size.width, height: size.height), size: size)
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
        return accessibility.elements(root, automation: true)
    }

    private func height<V: View>(_ view: V, width: CGFloat, language: SupportedLanguage) -> CGFloat {
        UIHostingController(rootView: view.appLanguageEnvironment(language))
            .sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude)).height
    }
}
