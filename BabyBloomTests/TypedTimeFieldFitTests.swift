import XCTest
import SwiftUI
import UIKit
@testable import BabyBloom

/// Keypad's typed field takes the system time chip's place, so it keeps the
/// chip's size: the height of the chip, and the width of the chip at the
/// clock's widest value, which the field keeps at rest too (a box that never
/// moves under an entry). Measured beside the chip in the same window, at
/// Large and at AX2, on 24 and 12 hours.
@MainActor
final class TypedTimeFieldFitTests: XCTestCase {

    private var windows: [UIWindow] = []
    private let gmt = TimeZone(identifier: "GMT")!

    override func tearDown() {
        for window in windows {
            window.isHidden = true
            window.rootViewController = nil
        }
        windows = []
        super.tearDown()
    }

    func testTheFieldIsTheChipsSizeAtTheWidestValue() throws {
        let locales = ["en_US@hours=h23", "ru_RU", "de_DE", "en_US"].map(Locale.init(identifier:))
        for locale in locales {
            for size in [UIContentSizeCategory.large, .extraExtraExtraLarge, .accessibilityMedium, .accessibilityLarge] {
                try assertChipSize(locale, size)
            }
        }
    }

    private func assertChipSize(_ locale: Locale, _ size: UIContentSizeCategory) throws {
        let name = "\(locale.identifier) \(size.rawValue)"
        // The four values whose digits differ in width: one-digit and two-digit
        // hours on both halves.
        var chips: [CGRect] = []
        var field: CGRect = .null
        for minutes in [0, 10 * 60, 12 * 60, 22 * 60].map({ $0 + 58 }) {
            let date = Date(timeIntervalSinceReferenceDate: TimeInterval(minutes * 60))
            let target = TypedTimeTarget.minutes(value: minutes, range: { 0...(24 * 60 - 1) }) { _ in }
            let root = try host(VStack(alignment: .leading, spacing: 20) {
                DatePicker("", selection: .constant(date), displayedComponents: .hourAndMinute)
                    .labelsHidden()
                    .fixedSize()
                BBTypedTimeField(target: target, identifier: "fit.field", label: "Time") { _ in }
                    .fixedSize()
            }
            .environment(\.locale, locale)
            .environment(\.timeZone, gmt), size: size)
            let picker = try XCTUnwrap(first(UIDatePicker.self, in: root), "\(name): no chip drawn")
            let typed = try XCTUnwrap(first(TypedTimeTextField.self, in: root), "\(name): no field drawn")
            chips.append(picker.convert(picker.bounds, to: nil))
            let frame = typed.convert(typed.bounds, to: nil)
            if !field.isNull {
                XCTAssertEqual(frame.width, field.width, accuracy: 0.5, "\(name): the field's width moves with its value")
            }
            field = frame
        }
        let widest = chips.map(\.width).max() ?? 0
        XCTAssertEqual(field.width, widest, accuracy: 1, "\(name): the field \(field.width) wide, the widest chip \(widest)")
        for chip in chips {
            XCTAssertEqual(field.height, chip.height, accuracy: 1, "\(name): the field \(field.height) high, the chip \(chip.height)")
        }
    }

    private func host<V: View>(_ view: V, size: UIContentSizeCategory) throws -> UIView {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 390, height: 400)
        // The chip reads the size from UIKit's traits, the field from
        // SwiftUI's environment: the window's trait reaches both.
        window.traitOverrides.preferredContentSizeCategory = size
        let controller = UIHostingController(rootView: view)
        window.rootViewController = controller
        window.isHidden = false
        windows.append(window)
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        return controller.view
    }

    private func first<T: UIView>(_ type: T.Type, in view: UIView) -> T? {
        if let match = view as? T { return match }
        for subview in view.subviews {
            if let match = first(type, in: subview) { return match }
        }
        return nil
    }
}
