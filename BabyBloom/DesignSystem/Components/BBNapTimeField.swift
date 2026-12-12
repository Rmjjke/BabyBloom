import SwiftUI
import UIKit

/// A compact time field in 5-minute steps: SwiftUI's picker has no minute
/// interval, so this is UIKit's own. Counted in GMT on one fixed day, as the
/// schedule's times are (`sleepWallClock`), in the app's language.
struct BBNapTimeField: UIViewRepresentable {
    let minutes: Int
    let range: ClosedRange<Int>
    let identifier: String
    let onChange: (Int) -> Void

    func makeUIView(context: Context) -> UIDatePicker {
        let picker = UIDatePicker()
        picker.datePickerMode = .time
        picker.preferredDatePickerStyle = .compact
        picker.minuteInterval = 5
        picker.timeZone = SleepWallTime.gmt
        picker.tintColor = UIColor(BBTheme.Colors.primary)
        picker.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)
        picker.setContentHuggingPriority(.required, for: .horizontal)
        picker.setContentCompressionResistancePriority(.required, for: .horizontal)
        return picker
    }

    func updateUIView(_ picker: UIDatePicker, context: Context) {
        context.coordinator.onChange = onChange
        var calendar = context.environment.calendar
        calendar.timeZone = SleepWallTime.gmt
        if picker.locale != context.environment.locale { picker.locale = context.environment.locale }
        if picker.calendar != calendar { picker.calendar = calendar }
        let low = Self.date(range.lowerBound), high = Self.date(range.upperBound)
        if picker.minimumDate != low { picker.minimumDate = low }
        if picker.maximumDate != high { picker.maximumDate = high }
        // Set only on a change: setting it while the wheel turns stops the wheel.
        let date = Self.date(minutes)
        if picker.date != date { picker.setDate(date, animated: false) }
        picker.accessibilityIdentifier = identifier
    }

    /// A compact picker has no intrinsic size (it measured 1 × 1 in a row);
    /// its own constraints give the width of its time button.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: UIDatePicker, context: Context) -> CGSize? {
        uiView.systemLayoutSizeFitting(UIView.layoutFittingCompressedSize)
    }

    func makeCoordinator() -> Coordinator { Coordinator(onChange: onChange) }

    final class Coordinator: NSObject {
        var onChange: (Int) -> Void

        init(onChange: @escaping (Int) -> Void) {
            self.onChange = onChange
        }

        @objc func changed(_ picker: UIDatePicker) {
            onChange(BBNapTimeField.minutes(picker.date))
        }
    }

    /// Minutes after midnight on one fixed GMT day, as `BBScheduleTimes` counts.
    static func date(_ minutes: Int) -> Date {
        Date(timeIntervalSinceReferenceDate: TimeInterval(minutes * 60))
    }

    static func minutes(_ date: Date) -> Int {
        Int(date.timeIntervalSinceReferenceDate / 60)
    }
}
