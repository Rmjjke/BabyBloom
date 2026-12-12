import SwiftUI

/// The one notice under Home's sleep card: a title, texts, value rows and at
/// most one action, each only where the notice has it. A × or a hint's menu
/// is in the corner. Nothing is cut or collapsed: Home scrolls.
struct BBNoticeCard: View {
    let notice: SleepNoticeContent
    var isFocused: AccessibilityFocusState<Bool>.Binding
    let onAction: (SleepNoticeContent.Action) -> Void
    let onClose: () -> Void
    let onHideForToday: (SleepHint.Kind) -> Void
    let onTurnOff: (SleepHint.Kind) -> Void
    var onDecline: () -> Void = {}

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        ZStack(alignment: .topTrailing) {
            content
            control.bbCardCorner()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.notice")
    }

    private var content: some View {
        BBCornerClearStack(spacing: BBTheme.Spacing.sm,
                           clearance: notice.control == nil ? 0 : BBCardCorner.clearance) {
            if let title = notice.title {
                // Steps down only where a word misses the column the stack
                // gives it: 220 pt beside the corner control on 320, else 256.
                BBSteppedText(title, face: .noticeTitle)
                    .foregroundStyle(BBTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused(isFocused)
            }
            ForEach(Array(notice.texts.enumerated()), id: \.offset) { index, text in
                if notice.title == nil, index == 0 {
                    paragraph(text).accessibilityFocused(isFocused)
                } else {
                    paragraph(text)
                }
            }
            ForEach(notice.rows, id: \.label) { row($0) }
            buttons
        }
        .bbCard()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.notice.\(notice.id)")
        // Before the control, which is drawn over it.
        .accessibilitySortPriority(1)
    }

    /// The action, and a week hint's "no" beside it while both fit on one
    /// line; under it otherwise, and always at the accessibility sizes.
    @ViewBuilder
    private var buttons: some View {
        if let action = notice.action, let decline = notice.decline {
            let stacked = VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
                actionButton(action)
                declineButton(decline)
            }
            if typeSize.isAccessibilitySize {
                stacked
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: BBTheme.Spacing.md) {
                        actionButton(action)
                        declineButton(decline)
                    }
                    stacked
                }
            }
        } else if let action = notice.action {
            actionButton(action)
        }
    }

    private func actionButton(_ action: SleepNoticeContent.Action) -> some View {
        Button { onAction(action) } label: { BBActionLabel(action.title) }
            .buttonStyle(.plain)
            .accessibilityIdentifier("home.notice.action")
    }

    private func declineButton(_ title: String) -> some View {
        Button(action: onDecline) {
            Text(title)
                .font(Self.textFont)
                .foregroundStyle(BBTheme.Colors.primary)
                .multilineTextAlignment(.leading)
                .wordFitTypesetting()
                .fixedSize(horizontal: false, vertical: true)
                .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("home.notice.decline")
    }

    private func paragraph(_ text: String) -> some View {
        BBSteppedText(text, face: .noticeText)
            .foregroundStyle(notice.title == nil ? BBTheme.Colors.textPrimary : BBTheme.Colors.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// The label over the value at every size, so that the rows line up in
    /// every language.
    private func row(_ row: SleepNoticeContent.Row) -> some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
            Text(row.label)
                .font(Self.textFont)
                .foregroundStyle(BBTheme.Colors.textSecondary)
                .wordFitTypesetting()
            switch row.value {
            case .figure(let value):
                BBTheme.Typography.metricSmall(value.shown)
                    .foregroundStyle(BBTheme.Colors.textPrimary)
            case .change(let before, let now, _):
                // A line breaks only between the two sentences while each
                // fits on its own.
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: BBTheme.Spacing.xs) {
                        Text(before)
                        Text(now)
                    }
                    .lineLimit(1)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(before)
                        Text(now)
                    }
                }
                .font(Self.textFont)
                .foregroundStyle(BBTheme.Colors.textPrimary)
                .wordFitTypesetting()
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.spoken(row))
    }

    private static func spoken(_ row: SleepNoticeContent.Row) -> String {
        switch row.value {
        case .figure(let value): "\(row.label), \(value.spoken)"
        case .change(_, _, let spoken): spoken
        }
    }

    @ViewBuilder
    private var control: some View {
        switch notice.control {
        case .close(let label)?:
            BBCardCloseButton(label: label, action: onClose)
                .accessibilityIdentifier("home.notice.close")
        case .hintMenu(let kind)?:
            // Two choices, so each has a name; a × would be only one of them.
            Menu {
                Button("planhint.hide_today".l) { onHideForToday(kind) }
                Button("planhint.turn_off_kind".l) { onTurnOff(kind) }
            } label: {
                BBMoreIcon()
            }
            .accessibilityLabel("planhint.a11y_options".l)
            .accessibilityIdentifier("home.notice.menu")
        case nil:
            EmptyView()
        }
    }

    private static var textFont: Font {
        BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded)
    }
}

/// A leading column that stays clear of a control in its top trailing corner.
/// The first part always does. The second one does when the first has one
/// line: the control's 44 pt reach below it. It fills the width it is given.
struct BBCornerClearStack: Layout {
    let spacing: CGFloat
    let clearance: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let parts = parts(width: proposal.width, subviews)
        let gaps = spacing * CGFloat(max(parts.count - 1, 0))
        // All of it, so the parts are placed at the widths they were measured
        // at: in a narrower one a text could take one more line.
        let given = proposal.width.flatMap { $0.isFinite ? $0 : nil }
        return CGSize(width: given ?? parts.map { $0.size.width + $0.inset }.max() ?? 0,
                      height: parts.reduce(gaps) { $0 + $1.size.height })
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for (subview, part) in zip(subviews, parts(width: bounds.width, subviews)) {
            subview.place(at: CGPoint(x: bounds.minX, y: y), proposal: part.offer)
            y += part.size.height + spacing
        }
    }

    private struct Part {
        let inset: CGFloat
        let offer: ProposedViewSize
        let size: CGSize
    }

    private func parts(width: CGFloat?, _ subviews: Subviews) -> [Part] {
        var parts: [Part] = []
        for subview in subviews {
            let isClear = parts.isEmpty || (parts.count == 1 && hasOneLine(parts[0], subviews[0]))
            let inset = isClear ? clearance : 0
            let offer = ProposedViewSize(width: width.map { max($0 - inset, 0) }, height: nil)
            parts.append(Part(inset: inset, offer: offer, size: subview.sizeThatFits(offer)))
        }
        return parts
    }

    /// Against the part's height on one unbounded line: a stepped text's
    /// ideal is its widest word's width, one word a line, as tall as it gets.
    private func hasOneLine(_ part: Part, _ subview: LayoutSubview) -> Bool {
        part.size.height < subview.sizeThatFits(ProposedViewSize(width: .infinity, height: nil)).height + 0.5
    }
}
