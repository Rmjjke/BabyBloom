import SwiftUI
import UIKit
import os

/// What a place makes of a typed time at an entry's end.
enum TypedTimeVerdict: Equatable, Sendable {
    /// Inside the range; the minutes after the place's step.
    case accept(Int)
    case outside
    /// A time the clock skips on the chosen day.
    case skipped
}

/// What a place hands the typed field: its value as minutes of the day, and
/// how it checks and applies an entry. The closures run at the entry's end,
/// so a bound that moves while typing (now, another field) is read then.
struct TypedTimeTarget {
    /// Already clamped to the range, as the system chip shows it.
    var shown: Int
    /// Changes when the bound value or its day changes another way; an entry
    /// in flight then drops.
    var revision: AnyHashable
    /// The range on the chosen day for the reason line; nil, no range.
    var bounds: @MainActor () -> ClosedRange<Int>?
    var evaluate: @MainActor (Int) -> TypedTimeVerdict
    var apply: @MainActor (Int) -> Void
}

/// The field being typed in, for the screens' Save: one entry at a time.
@MainActor
enum TypedTimeEntry {
    static weak var active: TypedTimeTextField?

    /// Ends the entry in flight as Save does. False when it is wrong: the
    /// pad stays, the reason shows, and the caller saves nothing.
    static func endForSave() -> Bool {
        guard let active else { return true }
        return active.end(.confirm)
    }
}

/// Keypad's hour-and-minute field: the time typed on the number pad and
/// applied when the entry ends. UIKit's own text field, since SwiftUI's has
/// no accessory bar, no Escape and no caret placed by the app.
struct BBTypedTimeField: UIViewRepresentable {
    let target: TypedTimeTarget
    let identifier: String
    /// The time chip's VoiceOver label on the same row ("Time", "Start").
    let label: String
    /// A change starts an entry: VoiceOver's double tap on a row that reads
    /// for a field it hides.
    var start = 0
    /// What the field shows while an entry runs, nil at rest: the value of
    /// such a row.
    var onPreview: (String?) -> Void = { _ in }
    let onReason: (String?) -> Void

    init(target: TypedTimeTarget, identifier: String, label: String, start: Int = 0,
         onPreview: @escaping (String?) -> Void = { _ in }, onReason: @escaping (String?) -> Void) {
        self.target = target
        self.identifier = identifier
        self.label = label
        self.start = start
        self.onPreview = onPreview
        self.onReason = onReason
    }

    func makeUIView(context: Context) -> TypedTimeTextField { TypedTimeTextField(start: start) }

    func updateUIView(_ field: TypedTimeTextField, context: Context) {
        field.configure(target: target, identifier: identifier, label: label,
                        locale: context.environment.locale,
                        size: context.environment.dynamicTypeSize,
                        enabled: context.environment.isEnabled, onPreview: onPreview, onReason: onReason)
        field.start(start)
    }

    /// Gone mid-entry (a section collapsed, the sheet closed): nothing applies.
    static func dismantleUIView(_ field: TypedTimeTextField, coordinator: ()) {
        field.drop()
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView: TypedTimeTextField, context: Context) -> CGSize? {
        uiView.intrinsicContentSize
    }
}

/// The line under a field's row after a wrong entry.
struct BBTypedTimeReason: View {
    let text: String
    let identifier: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: BBTheme.Spacing.sm) {
            Image(systemName: "exclamationmark.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(BBTheme.Colors.alert)
                .accessibilityHidden(true)
            Text(text)
                .font(BBTheme.Typography.scaled(13, relativeTo: .footnote, weight: .regular, design: .rounded))
                .foregroundStyle(BBTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.top, BBTheme.Spacing.xs)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(identifier + ".reason")
    }
}

final class TypedTimeTextField: UITextField, UITextFieldDelegate {
    private enum End { case confirm, other, drop }
    enum Kind { case confirm, other }

    private static let log = Logger(subsystem: "com.nenita.app", category: "typedTime")
    private static let gmt = TimeZone(secondsFromGMT: 0)!

    private var target: TypedTimeTarget?
    private var identifier = ""
    private var onReason: (String?) -> Void = { _ in }
    private var onPreview: (String?) -> Void = { _ in }
    private var preview: String?
    private var started: Int
    /// The value's revision when the reason line went up: a change of it
    /// another way takes the line down.
    private var reasonRevision: AnyHashable?
    /// Inside SwiftUI's update the parent's state is not written at once.
    private var configuring = false
    private var appLocale = Locale.current
    private var size: DynamicTypeSize = .large

    private var digits = TypedTimeDigits()
    private var half = TypedTimeHalf.am
    private var chosenHalf = TypedTimeHalf.am
    private var editingRevision: AnyHashable?
    private var isWrong = false
    /// A wrong entry touched outside waits for the touch's end: a touch on
    /// Save is the confirm end, which must not find the old value put back.
    private var outsidePending = false
    private var outsideTouch: OutsideTouch?

    let halves = UISegmentedControl()
    private lazy var bar = makeBar()
    private lazy var halvesItem = UIBarButtonItem(customView: halves)
    private lazy var doneItem: UIBarButtonItem = {
        let item = UIBarButtonItem(title: "time_entry.done".l, style: .done, target: self, action: #selector(done))
        item.accessibilityIdentifier = "time_entry.done"
        item.tintColor = UIColor(BBTheme.Colors.primary)
        return item
    }()

    init(start: Int = 0) {
        started = start
        super.init(frame: .zero)
        delegate = self
        keyboardType = .numberPad
        textAlignment = .center
        backgroundColor = .tertiarySystemFill
        borderStyle = .none
        clipsToBounds = true
        accessibilityHint = "settings.time_entry.keypad_line".l
        setContentHuggingPriority(.required, for: .horizontal)
        setContentCompressionResistancePriority(.required, for: .horizontal)
        inputAccessoryView = bar
        NotificationCenter.default.addObserver(self, selector: #selector(keyboardShown),
                                               name: UIResponder.keyboardDidShowNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(leavingForeground),
                                               name: UIApplication.willResignActiveNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    // MARK: Configuration

    func configure(target: TypedTimeTarget, identifier: String, label: String, locale: Locale,
                   size: DynamicTypeSize, enabled: Bool, onPreview: @escaping (String?) -> Void = { _ in },
                   onReason: @escaping (String?) -> Void) {
        configuring = true
        defer { configuring = false }
        let resized = size != self.size || locale != appLocale
        self.target = target
        self.identifier = identifier
        self.onReason = onReason
        self.onPreview = onPreview
        self.appLocale = locale
        self.size = size
        accessibilityIdentifier = identifier
        accessibilityLabel = label
        halves.accessibilityIdentifier = "time_entry.am_pm"
        if let editingRevision, editingRevision != target.revision {
            // The value moved another way (the date chip, Clear): the entry drops.
            finish(.drop)
        }
        if let reasonRevision, reasonRevision != target.revision { report(reason: nil) }
        if !enabled, isFirstResponder { finish(.drop) }
        isEnabled = enabled
        if resized {
            font = Self.font(for: size)
            invalidateIntrinsicContentSize()
        }
        render()
    }

    /// Starts an entry when `token` moves on from the one last seen.
    func start(_ token: Int) {
        guard token != started else { return }
        started = token
        // Called from a SwiftUI update: the begin's reports wait for the next turn.
        configuring = true
        defer { configuring = false }
        if !isFirstResponder, isEnabled { _ = becomeFirstResponder() }
    }

    /// The reason line up or down, through the parent's state.
    private func report(reason: String?) {
        reasonRevision = reason == nil ? nil : target?.revision
        let onReason = onReason
        if configuring {
            DispatchQueue.main.async { onReason(reason) }
        } else {
            onReason(reason)
        }
    }

    private func report(preview shown: String?) {
        guard shown != preview else { return }
        preview = shown
        let onPreview = onPreview
        if configuring {
            DispatchQueue.main.async { onPreview(shown) }
        } else {
            onPreview(shown)
        }
    }

    private var twelveHour: Bool {
        appLocale.hourCycle == .oneToTwelve || appLocale.hourCycle == .zeroToEleven
    }

    /// The body style itself, as the system time chip uses: a 17 pt base run
    /// through UIFontMetrics lands ~2 pt smaller at the accessibility sizes.
    private static func font(for size: DynamicTypeSize) -> UIFont {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
        let body = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traits)
        let digits: [UIFontDescriptor.FeatureKey: Int] = [.type: kNumberSpacingType, .selector: kMonospacedNumbersSelector]
        return UIFont(descriptor: body.fontDescriptor.addingAttributes([.featureSettings: [digits]]), size: 0)
    }

    private func scaled(_ value: CGFloat) -> CGFloat {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(size))
        return UIFontMetrics(forTextStyle: .body).scaledValue(for: value, compatibleWith: traits)
    }

    // MARK: Size and shape

    /// The widest value on the field's clock, at rest too: typing never
    /// moves the box, and a row never changes its shape under an entry.
    /// The system time chip grows only its text with Dynamic Type; its
    /// insets stay 12 pt across and 7 pt down (measured on iOS 26.3, Large
    /// to AX2), so the field keeps them fixed to sit beside it at any size.
    override var intrinsicContentSize: CGSize {
        let font = font ?? Self.font(for: size)
        let samples = [0, 10 * 60, 12 * 60, 22 * 60].map { format($0 + 58) }
        let width = samples.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        return CGSize(width: ceil(width) + 2 * Self.inset.width, height: ceil(font.lineHeight) + 2 * Self.inset.height + 1)
    }

    private static let inset = CGSize(width: 12, height: 7)

    override func textRect(forBounds bounds: CGRect) -> CGRect { bounds.insetBy(dx: Self.inset.width, dy: 0) }
    override func editingRect(forBounds bounds: CGRect) -> CGRect { textRect(forBounds: bounds) }
    override func placeholderRect(forBounds bounds: CGRect) -> CGRect { textRect(forBounds: bounds) }

    override func layoutSubviews() {
        super.layoutSubviews()
        if #available(iOS 26.0, *) {
            layer.cornerRadius = bounds.height / 2
        } else {
            layer.cornerRadius = 8
        }
        layer.borderWidth = isWrong ? 2 : 0
        layer.borderColor = UIColor(BBTheme.Colors.alert).resolvedColor(with: traitCollection).cgColor
    }

    // The field owns its text: no selection, no menu, no loupe.
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool { false }
    override func selectionRects(for range: UITextRange) -> [UITextSelectionRect] { [] }

    override var keyCommands: [UIKeyCommand]? {
        [UIKeyCommand(input: UIKeyCommand.inputEscape, modifierFlags: [], action: #selector(escape))]
    }

    // MARK: Text

    private func format(_ minutes: Int) -> String {
        var style = SupportedLanguage.dateFormat(locale: appLocale).hour().minute()
        style.timeZone = Self.gmt
        return Date(timeIntervalSinceReferenceDate: TimeInterval(minutes * 60)).formatted(style)
    }

    private func render() {
        guard let target else { return }
        let primary = UIColor(BBTheme.Colors.textPrimary), secondary = UIColor(BBTheme.Colors.textSecondary)
        let shown: NSAttributedString
        // Digits kept after a wrong end stay shown through a half change:
        // the end reads them, so the box never shows another time.
        if isEditing, !digits.isEmpty {
            let runs = TypedTimeReading.preview(digits.text, twelveHour: twelveHour, half: half, locale: appLocale)
            let text = NSMutableAttributedString()
            for run in runs {
                text.append(NSAttributedString(string: run.text,
                                               attributes: [.foregroundColor: run.typed ? primary : secondary]))
            }
            shown = text
        } else if isEditing {
            // The taken value, in the half the bar shows.
            let value = TypedTimeReading.read("", twelveHour: twelveHour, half: half, value: target.shown)
            let minutes = if case .time(let moved) = value { moved } else { target.shown }
            shown = NSAttributedString(string: format(minutes),
                                       attributes: [.foregroundColor: UIColor(BBTheme.Colors.primary)])
        } else {
            shown = NSAttributedString(string: format(target.shown), attributes: [.foregroundColor: primary])
        }
        if attributedText != shown { attributedText = shown }
        accessibilityValue = shown.string
        report(preview: isEditing ? shown.string : nil)
        tintColor = UIColor(BBTheme.Colors.primary)
        placeCaret()
        setNeedsLayout()
    }

    /// The caret after the last typed digit.
    private func placeCaret() {
        guard isEditing, let text = attributedText else { return }
        var offset = text.length
        if !digits.isEmpty, !digits.taken {
            var seen = 0
            text.enumerateAttribute(.foregroundColor, in: NSRange(location: 0, length: text.length)) { value, range, _ in
                if (value as? UIColor) == UIColor(BBTheme.Colors.textPrimary) { seen = range.location + range.length }
            }
            offset = seen
        }
        if let position = position(from: beginningOfDocument, offset: offset) {
            let range = textRange(from: position, to: position)
            if selectedTextRange != range { selectedTextRange = range }
        }
    }

    // MARK: Editing

    func textFieldDidBeginEditing(_ textField: UITextField) {
        guard let target else { return }
        TypedTimeEntry.active = self
        digits = TypedTimeDigits()
        half = TypedTimeHalf(minutes: target.shown)
        chosenHalf = half
        editingRevision = target.revision
        isWrong = false
        report(reason: nil)
        // On 24 hours the bar carries Done alone: a hidden segment would still
        // leave its empty glass item on iOS 26.
        bar.setItems(twelveHour ? [halvesItem, .flexibleSpace(), doneItem] : [.flexibleSpace(), doneItem],
                     animated: false)
        halves.selectedSegmentIndex = half == .am ? 0 : 1
        installOutsideTouch()
        invalidateIntrinsicContentSize()
        render()
    }

    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange,
                   replacementString string: String) -> Bool {
        if string.isEmpty {
            digits.deleteLast()
        } else if string.contains("\t") {
            end(.other)
            return false
        } else {
            for character in string { digits.append(character) }
        }
        typed()
        return false
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        end(.confirm)
        return false
    }

    /// The pad swiped away, or focus taken by another field.
    func textFieldDidEndEditing(_ textField: UITextField) {
        if TypedTimeEntry.active === self { finishEntry(.other) }
    }

    private func typed() {
        if isWrong {
            isWrong = false
            setNeedsLayout()
        }
        // A half the digits forced (19 → PM) is not kept: digits typed again
        // after a wrong end read against the value's half or the one tapped.
        half = TypedTimeReading.half(for: digits.text, current: chosenHalf)
        halves.selectedSegmentIndex = half == .am ? 0 : 1
        render()
    }

    @objc private func halfChanged() {
        chosenHalf = halves.selectedSegmentIndex == 0 ? .am : .pm
        typed()
    }

    @objc private func done() { end(.confirm) }
    @objc private func escape() { finish(.drop) }

    @objc private func leavingForeground() {
        if TypedTimeEntry.active === self { end(.other) }
    }

    /// Ends the entry. Returns false when a confirm end found it wrong and the
    /// entry stays.
    @discardableResult
    func end(_ kind: Kind) -> Bool {
        finishEntry(kind == .confirm ? .confirm : .other)
    }

    /// Drops the entry: nothing applies, no line, no haptic.
    func drop() { finish(.drop) }

    @discardableResult
    private func finishEntry(_ kind: End) -> Bool {
        guard TypedTimeEntry.active === self, let target else { return true }
        outsidePending = false
        if kind == .drop {
            finish(.drop)
            return true
        }
        // The same wrong entry ended again: its line is already up and read out.
        let repeated = isWrong
        let read = TypedTimeReading.read(digits.text, twelveHour: twelveHour, half: half, value: target.shown)
        let reason: String
        let outcome: String
        switch read {
        case .empty:
            log("empty")
            finish(.other)
            return true
        case .notATime:
            reason = rangeLine(target)
            outcome = "notATime"
        case .time(let minutes):
            switch target.evaluate(minutes) {
            case .accept(let accepted):
                log("applied")
                // A wrong entry's line never stands under the time that replaced it.
                report(reason: nil)
                finish(.other)
                // An unchanged time is not written: an edit keeps its seconds and its logged time.
                if accepted != target.shown { target.apply(accepted) }
                return true
            case .outside:
                reason = rangeLine(target)
                outcome = "outside"
            case .skipped:
                reason = "sleeprecord.clock_body".l
                outcome = "skipped"
            }
        }
        log(outcome)
        if !repeated || kind == .confirm {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
        if !repeated {
            report(reason: reason)
            UIAccessibility.post(notification: .announcement, argument: reason)
        }
        if kind == .confirm {
            isWrong = true
            digits.take()
            render()
            return false
        }
        finish(.other)
        return true
    }

    /// Leaves the entry: the field at rest, the pad down unless focus moved on.
    private func finish(_ kind: End) {
        if kind == .drop, TypedTimeEntry.active === self { log("dropped") }
        if TypedTimeEntry.active === self { TypedTimeEntry.active = nil }
        editingRevision = nil
        outsidePending = false
        isWrong = false
        digits = TypedTimeDigits()
        removeOutsideTouch()
        if isFirstResponder { resignFirstResponder() }
        render()
    }

    private func rangeLine(_ target: TypedTimeTarget) -> String {
        let bounds = target.bounds() ?? 0...(24 * 60 - 1)
        return String(format: "time_entry.range_fmt".l, format(bounds.lowerBound), format(bounds.upperBound))
    }

    private func log(_ outcome: String) {
        Self.log.debug("\(self.identifier, privacy: .public) \(outcome, privacy: .public)")
    }

    // MARK: The bar

    private func makeBar() -> UIToolbar {
        let toolbar = UIToolbar()
        halves.insertSegment(withTitle: "", at: 0, animated: false)
        halves.insertSegment(withTitle: "", at: 1, animated: false)
        halves.addTarget(self, action: #selector(halfChanged), for: .valueChanged)
        toolbar.items = [halvesItem, .flexibleSpace(), doneItem]
        toolbar.sizeToFit()
        return toolbar
    }

    override func becomeFirstResponder() -> Bool {
        // The locale's own symbols, in the app's language.
        let symbols = DateFormatter()
        symbols.locale = appLocale
        halves.setTitle(symbols.amSymbol, forSegmentAt: 0)
        halves.setTitle(symbols.pmSymbol, forSegmentAt: 1)
        return super.becomeFirstResponder()
    }

    // MARK: A touch outside

    private func installOutsideTouch() {
        guard outsideTouch == nil, let window else { return }
        let touch = OutsideTouch(field: self)
        window.addGestureRecognizer(touch)
        outsideTouch = touch
    }

    private func removeOutsideTouch() {
        if let outsideTouch { outsideTouch.view?.removeGestureRecognizer(outsideTouch) }
        outsideTouch = nil
    }

    /// The touch-down outside ends the entry before that touch's own action.
    /// A wrong entry waits for the touch's end, after the action: Save will
    /// have found it wrong and kept it; anything else puts the value back.
    func touchedOutside() {
        guard TypedTimeEntry.active === self, let target else { return }
        if wouldBeWrong(target) {
            outsidePending = true
        } else {
            end(.other)
        }
    }

    func outsideTouchEnded() {
        guard outsidePending else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.outsidePending else { return }
            self.end(.other)
        }
    }

    private func wouldBeWrong(_ target: TypedTimeTarget) -> Bool {
        switch TypedTimeReading.read(digits.text, twelveHour: twelveHour, half: half, value: target.shown) {
        case .empty: return false
        case .notATime: return true
        case .time(let minutes):
            if case .accept = target.evaluate(minutes) { return false }
            return true
        }
    }

    // MARK: Clear of the pad

    @objc private func keyboardShown() {
        guard TypedTimeEntry.active === self else { return }
        var view = superview
        while let current = view, !(current is UIScrollView) { view = current.superview }
        guard let scroll = view as? UIScrollView else { return }
        // Room for the reason line under the row.
        let rect = convert(bounds, to: scroll).insetBy(dx: 0, dy: -BBTheme.Spacing.md)
            .inset(by: UIEdgeInsets(top: 0, left: 0, bottom: -scaled(44), right: 0))
        scroll.scrollRectToVisible(rect, animated: true)
    }
}

/// Sees every touch in the window without taking it, and reports the ones
/// that start outside the field. The keyboard and its bar are another window.
private final class OutsideTouch: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private weak var field: TypedTimeTextField?

    init(field: TypedTimeTextField) {
        self.field = field
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let field, let touch = touches.first else { return }
        if !field.bounds.contains(touch.location(in: field)) { field.touchedOutside() }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        field?.outsideTouchEnded()
        state = .failed
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        field?.outsideTouchEnded()
        state = .failed
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}
