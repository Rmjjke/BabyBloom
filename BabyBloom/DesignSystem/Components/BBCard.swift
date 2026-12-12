import SwiftUI

// MARK: - Stat Card
struct BBStatCard: View {
    let title: String
    /// The figure with its unit words inside («3,40 кг», «1 ч 15 мин»); a
    /// count has none.
    let value: String
    let icon: String
    let color: Color
    var trend: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        if let action {
            Button(action: action) {
                cardContent
            }
            // Whole card (min 110pt) is the tap target — the 36pt icon is
            // decorative; contentShape guarantees the full frame is hittable.
            .contentShape(Rectangle())
            .buttonStyle(BBScaleButtonStyle())
        } else {
            cardContent
        }
    }

    private var cardContent: some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
            if let trend {
                // The trend («59 мин назад») stands beside the plate while it fits
                // there whole on one line; else it takes the tile's width under
                // the plate, wrapping between words. Wrapped beside the chevron,
                // «hace / 17 h 25 min» read as two capsules, and in two columns on
                // a 320-pt screen «59 мин» and «назад» broke inside a word.
                ViewThatFits(in: .horizontal) {
                    HStack {
                        plate
                        Spacer()
                        trendCapsule(Text(verbatim: trend).lineLimit(1).fixedSize())
                        marks
                    }
                    VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
                        HStack {
                            plate
                            Spacer()
                            marks
                        }
                        trendCapsule(WordWrappingText(text: trend))
                    }
                }
            } else {
                HStack {
                    plate
                    Spacer()
                    marks
                }
            }

            Spacer()

            VStack(alignment: .leading, spacing: 2) {
                Text(Self.valueText(value))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(title.l)
                    .font(BBTheme.Typography.scaled(13, relativeTo: .body, weight: .regular, design: .rounded))
                    .foregroundStyle(BBTheme.Colors.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 110, alignment: .leading)
        .bbCardTonal(color)
    }

    private var plate: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10)
                .fill(color.opacity(0.22))
                .frame(width: 36, height: 36)
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(color)
                .accessibilityHidden(true)
        }
    }

    private func trendCapsule(_ words: some View) -> some View {
        words
            .font(BBTheme.Typography.scaled(12, relativeTo: .body, weight: .medium, design: .rounded))
            .foregroundStyle(BBTheme.Colors.primary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(BBTheme.Colors.success.opacity(0.12))
            .cornerRadius(8)
    }

    @ViewBuilder
    private var marks: some View {
        if action != nil {
            Image(systemName: "chevron.forward")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(BBTheme.Colors.textSecondary.opacity(0.5))
                .accessibilityHidden(true)
        }
    }

    private static var wordFont: Font {
        BBTheme.Typography.scaled(13, relativeTo: .body, weight: .medium, design: .rounded)
    }

    struct ValueRun: Equatable {
        let text: String
        let isWord: Bool
    }

    /// The value cut into figures (digits, separators, a dash) and the words
    /// between them; letters and spaces are words.
    static func valueRuns(_ value: String) -> [ValueRun] {
        var runs: [ValueRun] = []
        for character in value {
            let isWord = character.isLetter || character.isWhitespace
            if let last = runs.last, last.isWord == isWord {
                runs[runs.count - 1] = ValueRun(text: last.text + String(character), isWord: isWord)
            } else {
                runs.append(ValueRun(text: String(character), isWord: isWord))
            }
        }
        return runs
    }

    /// Figures at the metric size, words at the unit's size. One Text, so a
    /// long «10 ч 45 мин» scales down as one line instead of wrapping.
    static func valueText(_ value: String) -> AttributedString {
        valueRuns(value).reduce(into: AttributedString()) { text, run in
            var part = AttributedString(run.text)
            part.font = run.isWord
                ? wordFont
                : BBTheme.Typography.scaled(28, relativeTo: .title2, weight: .semibold, design: .rounded).monospacedDigit()
            part.foregroundColor = run.isWord ? BBTheme.Colors.textSecondary : BBTheme.Colors.textPrimary
            text += part
        }
    }
}

/// Text whose ideal width is its widest word. Offered less than its one line,
/// it wraps as any text does, and `ViewThatFits` keeps a row only while every
/// word fits it, so the text breaks between words and never inside one. Words
/// part at plain spaces; a no-break space keeps a number with its unit.
/// Drawn with no hyphenation (`wordFitTypesetting`), so a word that fits
/// its line stays whole.
struct WordWrappingText: View {
    let text: String

    var body: some View {
        WidestWordIdeal {
            Text(text.oneWordALine).hidden()
            Text(text)
        }
        .wordFitTypesetting()
    }
}

/// Lays out its second subview; the first, one word a line, only sets the
/// ideal width, plus `spare`. Every other proposal reaches the text
/// unchanged, so a stack still sizes it as plain text. With `holdsIdeal`
/// the ideal is that width itself rather than the text's own at it, so a
/// text that changes (a month title) keeps one ideal width for all it shows.
struct WidestWordIdeal: Layout {
    var spare: CGFloat = 0
    var holdsIdeal = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? subviews[0].sizeThatFits(.unspecified).width + spare
        let size = subviews[1].sizeThatFits(ProposedViewSize(width: width, height: proposal.height))
        guard holdsIdeal, proposal.width == nil else { return size }
        return CGSize(width: max(width, size.width), height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: .zero)
        subviews[1].place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }

    /// The drawn text's baselines, so a row aligned by first baseline sets a
    /// glyph beside its first line; the probe, placed at zero size, has none
    /// worth merging.
    func explicitAlignment(of guide: VerticalAlignment, in bounds: CGRect, proposal: ProposedViewSize,
                           subviews: Subviews, cache: inout ()) -> CGFloat? {
        bounds.minY + subviews[1].dimensions(in: ProposedViewSize(bounds.size))[guide]
    }
}

// MARK: - Tile Columns
/// A tile or grid row's column count at each text size, stated in one place.
///
/// A row keeps a count only while its widest en, ru or es word fits the
/// column (the tile less its side padding) at a 320-pt width with 8 pt to
/// spare, checked at every text size; from the first size where it misses,
/// the row takes fewer. 320 pt is Display Zoom on the smaller phones and iPad
/// Slide Over, and a word never breaks at any width. The spare absorbs a
/// measuring error, a later word and Bold Text.
///
/// One shape per text size at every width, never a count that follows the
/// width: `ViewThatFits` compares a row's whole width, not its narrowest
/// column, and one sheet would take two shapes at one text size. Home's
/// quick actions, the one exception, measure theirs in `DashboardView`.
struct BBTileColumns {
    /// `.large` and every smaller size.
    let large: Int
    let xLarge: Int
    let xxLarge: Int
    let xxxLarge: Int
    /// Every accessibility size; scaled type stops growing at AX2.
    let accessibility: Int

    func count(at size: DynamicTypeSize) -> Int {
        if size.isAccessibilitySize { return accessibility }
        switch size {
        case .xLarge: return xLarge
        case .xxLarge: return xxLarge
        case .xxxLarge: return xxxLarge
        default: return large
        }
    }
}

// MARK: - Stat Grid
/// Two stat cards a row; one from xxLarge, where in half a 320-pt screen the
/// grown title «Measurements» keeps 7.2 pt (100.8 in 108), under the 8-pt
/// spare. The icon plate stays 36 pt.
struct BBStatGrid<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private let columns = BBTileColumns(large: 2, xLarge: 2, xxLarge: 1, xxxLarge: 1, accessibility: 1)

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()),
                                 count: columns.count(at: dynamicTypeSize)),
                  spacing: BBTheme.Spacing.md) {
            content()
        }
    }
}

// MARK: - Event Row Card
struct BBEventRow: View {
    let icon: String
    let iconColor: Color
    let title: String
    let subtitle: String
    let time: String
    var trailing: String? = nil
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The time goes under the texts wherever a word of the title or the
    /// subtitle would miss the room beside it, and at every accessibility size.
    /// Beside a grown time a long word (a medication's name, «вскармливание»
    /// on a 320-pt screen) had room for a few letters and broke mid-word.
    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                under
            } else {
                ViewThatFits(in: .horizontal) {
                    beside
                    under
                }
            }
        }
        .padding(BBTheme.Spacing.md)
        .background(BBTheme.Colors.surface)
        .cornerRadius(BBTheme.Radius.md)
        .bbShadow(BBTheme.Shadow.card)
    }

    /// The time on the right. Its ideal width holds the texts at their widest
    /// word, so `ViewThatFits` keeps it only while no word breaks; a width it
    /// does get reaches the texts untouched, and a row that fits draws as the
    /// bare stack.
    var beside: some View {
        HStack(spacing: BBTheme.Spacing.md) {
            badge
            WidestWordIdeal {
                VStack(alignment: .leading, spacing: 2) {
                    texts(title.oneWordALine, subtitle.oneWordALine)
                }
                .hidden()
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    texts(title, subtitle)
                }
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                timeText
                if trailing != nil { trailingText }
            }
        }
    }

    /// The time on a line of its own under the texts, which take the row's
    /// whole width and break between words like prose.
    var under: some View {
        HStack(spacing: BBTheme.Spacing.md) {
            badge
            VStack(alignment: .leading, spacing: 2) {
                texts(title, subtitle)
                (timeText + Text(verbatim: "  ") + trailingText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var badge: some View {
        ZStack {
            Circle()
                .fill(iconColor.opacity(0.22))
                .frame(width: 44, height: 44)
            Image(systemName: icon)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(iconColor)
                .accessibilityHidden(true)
        }
    }

    // Verbatim: every caller passes text already localized, and a note or a
    // medication name is shown as typed, never looked up. The second line and
    // the time scale too, so a name and dose do not stay small under a grown
    // title.
    @ViewBuilder
    private func texts(_ title: String, _ subtitle: String) -> some View {
        Text(verbatim: title)
            .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .semibold, design: .rounded))
            .foregroundStyle(BBTheme.Colors.textPrimary)
        if !subtitle.isEmpty {
            Text(verbatim: subtitle)
                .font(BBTheme.Typography.scaled(13, relativeTo: .footnote, weight: .regular, design: .rounded))
                .foregroundStyle(BBTheme.Colors.textSecondary)
        }
    }

    private var timeText: Text {
        Text(verbatim: time)
            .font(BBTheme.Typography.scaled(13, relativeTo: .footnote, weight: .medium, design: .rounded))
            .foregroundStyle(BBTheme.Colors.textSecondary)
    }

    private var trailingText: Text {
        Text(verbatim: trailing ?? "")
            .font(BBTheme.Typography.scaled(12, relativeTo: .caption1, weight: .regular, design: .rounded))
            .foregroundStyle(BBTheme.Colors.textSecondary)
    }
}

// MARK: - Progress Card
/// A count against its target, in the category's colour at every count. There
/// is no over-the-target state: a count above its reference is never styled
/// as an alarm (DECISIONS 2026-09-05), and red stays on deletes.
struct BBProgressCard: View {
    let title: String
    let current: Double
    let target: Double
    var measure: Measure = .count
    let color: Color
    let icon: String

    /// A count reads «0 of 6». Hours are a span of time, so both sides go
    /// through the duration writer: «2 h 55 min of 14 h», the same total the
    /// Sleep tile shows, where whole hours read «2 of 14 h».
    enum Measure { case count, hours }

    private var progress: Double { min(current / max(target, 1), 1.0) }

    /// Not glued between the two sides: each duration keeps the writer's glue,
    /// and the word between them may wrap at the accessibility sizes.
    static func valueText(current: Double, target: Double, measure: Measure) -> String {
        switch measure {
        case .count:
            return String(format: "progress.of_fmt".l, Int(current), Int(target))
        case .hours:
            // As the Sleep tile writes it, so 2.9999… h reads «3 h» on both.
            let done = DurationText.elapsed(current * 3600)
            return String(format: "progress.of_duration_fmt".l, done, DurationText.minutes(Int(target) * 60))
        }
    }

    /// The card's faces, all relative to `.body`: the figure keeps 13 : 14
    /// with its title at every size, and the glyph grows with the word it
    /// stands beside. `category` sets the size in a test; nil reads the device.
    enum Face {
        case icon, title, figure

        // The glyph keeps the symbol's own design, so at Large it is the one it was.
        private var face: (size: CGFloat, weight: Font.Weight, design: Font.Design) {
            switch self {
            case .icon: (14, .semibold, .default)
            case .title: (14, .semibold, .rounded)
            case .figure: (13, .medium, .rounded)
            }
        }

        func font(for category: UIContentSizeCategory? = nil) -> Font {
            BBTheme.Typography.scaled(face.size, relativeTo: .body, weight: face.weight,
                                      design: face.design, for: category)
        }

        func pointSize(for category: UIContentSizeCategory? = nil) -> CGFloat {
            BBTheme.Typography.scaledPointSize(face.size, relativeTo: .body, for: category)
        }
    }

    /// The glyph and the title make the title side, the figure its value.
    /// The figure grows with the text, so a size alone cannot say whether a
    /// word of the title still fits beside it (on 320 pt es «Sueño» beside its
    /// widest sleep line at xxxLarge with Bold Text keeps 2.3 pt): the row
    /// stands beside only while every word does, else
    /// the figure goes under the title's text, as at the accessibility sizes.
    struct Row: View {
        let icon: String
        let color: Color
        let title: String
        let figure: String
        var category: UIContentSizeCategory? = nil

        var body: some View {
            BBValueRow(shape: .byWords) {
                HStack {
                    Image(systemName: icon)
                        .font(Face.icon.font(for: category))
                        .foregroundStyle(color)
                        .accessibilityHidden(true)
                    WordWrappingText(text: title)
                        .font(Face.title.font(for: category))
                        .foregroundStyle(BBTheme.Colors.textPrimary)
                        .alignmentGuide(.bbValueRowTitle) { $0[.leading] }
                }
            } value: {
                Text(figure)
                    .font(Face.figure.font(for: category))
                    .foregroundStyle(BBTheme.Colors.textSecondary)
            }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
            Row(icon: icon, color: color, title: title.l,
                figure: Self.valueText(current: current, target: target, measure: measure))

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 6)
                        .fill(color.opacity(0.22))
                        .frame(height: 8)
                    RoundedRectangle(cornerRadius: 6)
                        .fill(
                            LinearGradient(
                                colors: [color, color.opacity(0.7)],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: geo.size.width * progress, height: 8)
                        .animation(.spring(response: 0.6, dampingFraction: 0.8), value: progress)
                }
            }
            .frame(height: 8)
        }
        .padding(BBTheme.Spacing.md)
        .background(BBTheme.Colors.surface)
        .cornerRadius(BBTheme.Radius.md)
        .bbShadow(BBTheme.Shadow.card)
    }
}

// MARK: - Section Header
// A title alone: a screen's add lives in its bar, so no header carries a
// second door to the same sheet.
struct BBSectionHeader: View {
    private let text: String

    /// - Parameter title: the localisation key.
    init(title: String) { text = title.l }

    /// A title made in code, such as a month and its year: it is no key.
    init(verbatim text: String) { self.text = text }

    var body: some View {
        HStack {
            BBTheme.Typography.title3(text)
                .foregroundStyle(BBTheme.Colors.textPrimary)
            Spacer()
        }
        // A rotor stop: VoiceOver reaches the section by its header.
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Swipe to Delete Row
struct SwipeToDeleteRow<Content: View>: View {
    let onDelete: () -> Void
    // Defaults keep every history list as it was; the doctor report reuses
    // the row with its own action («Back to the list»).
    var title: String = "button.delete"
    var systemImage: String = "trash.fill"
    var tint: Color = .red
    /// Sleep rows only: their delete can ask first and keep the row, so the
    /// row closes as its button is tapped. VoiceOver gets the action by name
    /// on the row, which must be one element, and not the button behind it.
    var mayKeepRow = false
    @ViewBuilder let content: () -> Content

    @State private var offset: CGFloat = 0
    private let deleteWidth: CGFloat = 76

    /// Delete button revealed on swipe
    private var button: some View {
        Button {
            withAnimation(.spring(response: 0.3)) {
                if mayKeepRow { offset = 0 }
                onDelete()
            }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.system(size: 16, weight: .semibold))
                    .accessibilityHidden(true)
                // Scales with Dynamic Type inside the fixed-width button; a
                // long label («Back to the list») shrinks before it clips.
                Text(title.l)
                    .font(BBTheme.Typography.scaled(11, relativeTo: .caption2, weight: .medium))
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(.white)
            .frame(width: deleteWidth)
            .frame(maxHeight: .infinity)
        }
        .background(
            RoundedRectangle(cornerRadius: BBTheme.Radius.md)
                .fill(tint)
        )
        .opacity(offset < -12 ? 1 : 0)
    }

    var body: some View {
        ZStack(alignment: .trailing) {
            // Branches, not `accessibilityHidden(mayKeepRow)`: an explicit
            // false is not the same as leaving the button alone.
            if mayKeepRow {
                button.accessibilityHidden(true)
            } else {
                button
            }

            Group {
                if mayKeepRow {
                    content().accessibilityAction(named: Text(title.l)) { onDelete() }
                } else {
                    content()
                }
            }
                .offset(x: offset)
                .animation(.interactiveSpring(response: 0.3, dampingFraction: 0.8), value: offset)
        }
        .clipped()
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 20, coordinateSpace: .local)
                .onChanged { value in
                    // Only respond to predominantly horizontal swipes
                    guard abs(value.translation.width) > abs(value.translation.height) else { return }
                    if value.translation.width < 0 {
                        offset = max(value.translation.width, -deleteWidth)
                    } else if offset < 0 {
                        offset = min(0, offset + value.translation.width)
                    }
                }
                .onEnded { value in
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
                        offset = value.translation.width < -(deleteWidth / 2) ? -deleteWidth : 0
                    }
                }
        )
    }
}
