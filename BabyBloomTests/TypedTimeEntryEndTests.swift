import XCTest
import SwiftUI
import UIKit
@testable import BabyBloom

/// How an entry in the typed field ends when the parent touches outside it.
/// A touch-down outside ends the entry before that touch's own action; a
/// wrong entry waits for the touch's end, so that a touch on Save is Save's
/// end (the pad stays, the value is not put back, nothing saves) and any other
/// touch puts the value back with the reason line.
@MainActor
final class TypedTimeEntryEndTests: XCTestCase {

    private var window: UIWindow?
    private var applied: [Int] = []
    private var reason: String?

    override func tearDown() {
        window?.isHidden = true
        window?.rootViewController = nil
        window = nil
        TypedTimeEntry.active = nil
        super.tearDown()
    }

    func testAWrongEntryAndATouchOnSaveKeepThePadAndSaveNothing() throws {
        let field = try typing("1930")
        field.touchedOutside()
        XCTAssertFalse(TypedTimeEntry.endForSave(), "Save found the wrong entry right")
        field.outsideTouchEnded()
        settle()
        XCTAssertTrue(field.isFirstResponder, "the pad went down")
        XCTAssertTrue(TypedTimeEntry.active === field, "the entry ended")
        XCTAssertEqual(applied, [], "a wrong entry was applied")
        XCTAssertNotNil(reason, "no reason line")
        XCTAssertEqual(field.text, "19:30", "the typed digits were put back")
    }

    func testAWrongEntryAndAnyOtherTouchPutTheValueBack() throws {
        let field = try typing("1930")
        field.touchedOutside()
        field.outsideTouchEnded()
        settle()
        XCTAssertFalse(field.isFirstResponder, "the pad stayed")
        XCTAssertNil(TypedTimeEntry.active, "the entry is still running")
        XCTAssertEqual(applied, [], "a wrong entry was applied")
        XCTAssertNotNil(reason, "no reason line")
        XCTAssertEqual(field.text, "10:00", "the value was not put back")
    }

    func testARightEntryEndsOnTheTouchDownBeforeSaveRuns() throws {
        let field = try typing("930")
        field.touchedOutside()
        XCTAssertEqual(applied, [9 * 60 + 30], "the entry was not applied on the touch-down")
        XCTAssertNil(TypedTimeEntry.active, "the entry is still running when Save reads it")
        XCTAssertTrue(TypedTimeEntry.endForSave())
        XCTAssertNil(reason)
    }

    /// A row that reads for a hidden field (My schedule's nap times) starts
    /// the entry by a new token and reads the preview as its value while it
    /// runs, the time again once it ends.
    func testATokenStartsTheEntryAndThePreviewIsReportedUntilItsEnd() throws {
        let field = try typing("")
        _ = field.resignFirstResponder()
        var previews: [String?] = []
        let target = TypedTimeTarget.minutes(value: 10 * 60, range: { 0...(10 * 60) }) { [weak self] in
            self?.applied.append($0)
        }
        field.configure(target: target, identifier: "test.clock", label: "Time",
                        locale: Locale(identifier: "en_US@hours=h23"), size: .large, enabled: true,
                        onPreview: { previews.append($0) }, onReason: { [weak self] in self?.reason = $0 })
        field.start(0)
        XCTAssertFalse(field.isFirstResponder, "the token it was made with started an entry")
        field.start(1)
        XCTAssertTrue(field.isFirstResponder, "a new token started no entry")
        _ = field.textField(field, shouldChangeCharactersIn: NSRange(location: 0, length: 0), replacementString: "93")
        XCTAssertEqual(previews.last ?? nil, "09:30")
        XCTAssertTrue(TypedTimeEntry.endForSave())
        XCTAssertEqual(applied, [9 * 60 + 30])
        XCTAssertEqual(previews.last, .some(nil), "the row still reads the preview after the end")
    }

    /// On 12 hours, a half tapped after a wrong end reads the kept digits in
    /// that half: the box shows them, and Done applies what it shows.
    func testAHalfTappedAfterAWrongEndShowsAndAppliesTheKeptDigits() throws {
        let field = try typing("4", value: 14 * 60, range: 0...(15 * 60), locale: "en_US")
        XCTAssertFalse(field.end(.confirm), "4 PM is past the range and was taken")
        field.halves.selectedSegmentIndex = 0
        field.halves.sendActions(for: .valueChanged)
        let shown = try XCTUnwrap(field.text)
        XCTAssertTrue(shown.hasPrefix("4"), "the box shows \(shown), not the kept digits")
        XCTAssertTrue(field.end(.confirm))
        XCTAssertEqual(applied, [4 * 60], "Done applied a time the box did not show")
    }

    /// A wrong entry ended again unchanged keeps its line: no second
    /// announcement, the same reason.
    func testTheSameWrongEntryEndedAgainReportsNothingNew() throws {
        let field = try typing("1930")
        XCTAssertFalse(field.end(.confirm))
        settle()
        let first = try XCTUnwrap(reason)
        reason = nil
        XCTAssertFalse(field.end(.confirm), "the wrong entry was applied")
        settle()
        XCTAssertNil(reason, "the line was reported again")
        XCTAssertEqual(applied, [])
        XCTAssertFalse(first.isEmpty)
    }

    /// A value past its bound shows the bound; a typed time reads on the
    /// bound's day, not on the value's.
    func testADateTimeReadsOnTheDayOfTheTimeShown() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "GMT"))
        let today = calendar.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 10))!
        var value = calendar.date(byAdding: .hour, value: 23, to: today)!
        let selection = Binding(get: { value }, set: { value = $0 })
        let target = TypedTimeTarget.dateTime(selection: selection, lower: { nil }, upper: { today },
                                              timeZone: calendar.timeZone)
        XCTAssertEqual(target.shown, 10 * 60)
        XCTAssertEqual(target.bounds(), 0...(10 * 60))
        XCTAssertEqual(target.evaluate(9 * 60), .accept(9 * 60), "a time before the bound was refused")
        target.apply(9 * 60)
        XCTAssertEqual(value, calendar.date(byAdding: .hour, value: -1, to: today))
    }

    /// The field at `value` with `range` on the locale's clock, its digits
    /// typed; by default 10:00 to 10:00 on 24 hours.
    private func typing(_ digits: String, value: Int = 10 * 60, range: ClosedRange<Int> = 0...(10 * 60),
                        locale: String = "en_US@hours=h23") throws -> TypedTimeTextField {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 300)
        window.rootViewController = UIViewController()
        window.makeKeyAndVisible()
        self.window = window
        let field = TypedTimeTextField()
        field.frame = CGRect(x: 20, y: 40, width: 120, height: 44)
        window.rootViewController!.view.addSubview(field)
        let target = TypedTimeTarget.minutes(value: value, range: { range }) { [weak self] in
            self?.applied.append($0)
        }
        field.configure(target: target, identifier: "test.clock", label: "Time",
                        locale: Locale(identifier: locale), size: .large, enabled: true) { [weak self] in
            self?.reason = $0
        }
        XCTAssertTrue(field.becomeFirstResponder(), "the field took no focus")
        _ = field.textField(field, shouldChangeCharactersIn: NSRange(location: 0, length: 0), replacementString: digits)
        XCTAssertTrue(TypedTimeEntry.active === field)
        return field
    }

    private func settle() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))
    }
}
