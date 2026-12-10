import SwiftUI
import UIKit

// MARK: - Screen title

extension View {
    /// A screen's title, in the bar while it fits there and otherwise the
    /// content's first lines, `BBScreenHeading`, which the screen puts first
    /// in its scroll content. The two go together: the modifier alone leaves
    /// no title where the bar has none, the heading alone shows nothing (it
    /// draws only where this modifier says the bar cannot hold the title).
    ///
    /// The bar sets a large title on one line and cuts its tail («For the
    /// pediatr…» on a 320-pt phone at Large, «Medica…» in es there at AX1),
    /// so a title that misses the bar's line leaves it: the bar turns inline
    /// and holds a 17-pt title of its own, shown once the heading has
    /// scrolled away under it. The navigation title stays set throughout, so
    /// the next screen's back button and the app switcher still name it.
    func bbScreenTitle(_ title: String) -> some View {
        modifier(BBScreenTitle(title: title))
    }
}

/// Whether a screen's title fits the bar's large-title line, and in which
/// style the heading sets it where it does not. Pure, so the tests can walk
/// every width, size and language without a navigation bar.
enum BBScreenTitleFit {
    /// The heading's styles, largest first; each a step down when the
    /// widest word misses the heading's width.
    enum Style: CaseIterable {
        case largeTitle, title1, title2, title3

        var textStyle: UIFont.TextStyle {
            switch self {
            case .largeTitle: .largeTitle
            case .title1: .title1
            case .title2: .title2
            case .title3: .title3
            }
        }

        /// The SwiftUI face of `BBScreenTitleFit.font(self, …)`.
        var font: Font {
            switch self {
            case .largeTitle: .largeTitle.bold()
            case .title1: .title.bold()
            case .title2: .title2.bold()
            case .title3: .title3.bold()
            }
        }
    }

    /// What the heading keeps free beside its widest word: a measuring error,
    /// Bold Text and a later word are absorbed by it.
    static let spare = BBTheme.Spacing.sm

    /// The bar's room for its large title: the bar insets it 16 pt a side
    /// below 414 pt and 20 pt a side from there.
    static func barRoom(width: CGFloat) -> CGFloat {
        width - (width < 414 ? 32 : 40)
    }

    /// The face the bar sets a large title in (`.largeTitle`, bold) or the
    /// heading one of its steps in, at `size` capped at the app's ceiling.
    @MainActor
    static func font(_ style: Style, size: DynamicTypeSize, boldText: Bool) -> UIFont {
        let capped = min(size, BBTheme.Typography.maxDynamicTypeSize)
        let traits = UITraitCollection { traits in
            traits.preferredContentSizeCategory = UIContentSizeCategory(capped)
            traits.legibilityWeight = boldText ? .bold : .regular
        }
        let base = UIFont.preferredFont(forTextStyle: style.textStyle, compatibleWith: traits)
        let bold = base.fontDescriptor.withSymbolicTraits(.traitBold) ?? base.fontDescriptor
        return UIFont(descriptor: bold, size: 0)
    }

    /// One line's width at the font's own tracking, as CoreText sets it.
    static func width(of text: String, in font: UIFont) -> CGFloat {
        (text as NSString).size(withAttributes: [.font: font]).width
    }

    /// The title fits the bar while its one line at the bar's font is no
    /// wider than the bar's room. The bar draws the title a little narrower
    /// than CoreText measures it (0.969 of it), so on a few titles this goes
    /// to the heading one size before the bar would cut: the safe side.
    /// No width yet (a first layout pass) keeps the bar's title.
    @MainActor
    static func fitsBar(_ title: String, width: CGFloat, size: DynamicTypeSize, boldText: Bool) -> Bool {
        guard width > 0 else { return true }
        return Self.width(of: title, in: font(.largeTitle, size: size, boldText: boldText)) <= barRoom(width: width)
    }

    /// The largest style whose widest word fits `width` with `spare` free;
    /// the smallest when none does. `BBScreenHeading` makes the same choice
    /// by layout, at its real width; this is that choice by arithmetic.
    @MainActor
    static func headingStyle(_ title: String, width: CGFloat, size: DynamicTypeSize, boldText: Bool) -> Style {
        let words = title.lineBreakUnits
        return Style.allCases.first { style in
            let font = font(style, size: size, boldText: boldText)
            let widest = words.map { Self.width(of: $0, in: font) }.max() ?? 0
            return widest + spare <= width
        } ?? .title3
    }
}

private struct BBScreenTitle: ViewModifier {
    let title: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.legibilityWeight) private var legibilityWeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var headingScrolledAway = false

    func body(content: Content) -> some View {
        // The width arrives in the same pass as the content, so the bar never
        // shows one shape for a frame and then the other.
        GeometryReader { proxy in
            let inBar = BBScreenTitleFit.fitsBar(title, width: proxy.size.width,
                                                 size: dynamicTypeSize,
                                                 boldText: legibilityWeight == .bold)
            content
                .environment(\.bbScreenTitleInBar, inBar)
                .environment(\.bbScreenBarBottom, proxy.frame(in: .global).minY)
                .environment(\.bbScreenHeadingScrolledAway, { headingScrolledAway = $0 })
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(inBar ? .large : .inline)
                .toolbar {
                    if !inBar {
                        ToolbarItem(placement: .principal) { principal }
                    }
                }
        }
    }

    /// Kept in the bar while hidden: an empty principal item let the system
    /// draw the navigation title there, cut. A fixed 17 pt, as the system's
    /// inline title, shrinking to 13 pt before its tail is cut.
    private var principal: some View {
        Text(title)
            .font(.system(size: 17, weight: .semibold))
            .lineLimit(1)
            .minimumScaleFactor(13.0 / 17.0)
            .truncationMode(.tail)
            .accessibilityAddTraits(.isHeader)
            .opacity(headingScrolledAway ? 1 : 0)
            .accessibilityHidden(!headingScrolledAway)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: headingScrolledAway)
    }
}

/// The screen's title as its content's first lines wherever the bar cannot
/// hold it (`bbScreenTitle`); nothing, and no stack spacing, where it can.
/// Wraps between words, never inside one: it steps from `.largeTitle` down
/// to `.title1`, `.title2` and `.title3`, then `.title3` at smaller text
/// sizes, while its widest word misses the width. The system's Bold Text
/// sets these faces heavier than a measure can ask for (es «Medicamentos» in `.title2` at AX2: 290 pt against 288 on a
/// 320-pt screen), so `.title3` is the step the layout lands on there.
struct BBScreenHeading: View {
    let title: String
    /// sm below the bar on the screens whose content starts flush at the top;
    /// 0 where the content's own padding already stands there.
    var topPadding: CGFloat = BBTheme.Spacing.sm
    /// md on the screens that pad each block rather than the whole stack.
    var horizontalPadding: CGFloat = 0

    @Environment(\.bbScreenTitleInBar) private var inBar
    @Environment(\.bbScreenHeadingScrolledAway) private var reportScrolledAway
    @Environment(\.bbScreenBarBottom) private var barBottom
    @State private var scrolledAway = false

    var body: some View {
        if !inBar {
            ViewThatFits(in: .horizontal) {
                styled(.largeTitle)
                styled(.title1)
                styled(.title2)
                styled(.title3)
                // Past the last face the text size steps down while the
                // widest word still misses (sv «Sömnpåminnelser» on a 320-pt
                // screen at AX2), the steps `PercentileLabel` takes.
                styled(.title3).dynamicTypeSize(...DynamicTypeSize.accessibility1)
                styled(.title3).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                styled(.title3).dynamicTypeSize(...DynamicTypeSize.xxLarge)
                styled(.title3).dynamicTypeSize(...DynamicTypeSize.xLarge)
                styled(.title3).dynamicTypeSize(...DynamicTypeSize.large)
            }
            .wordFitTypesetting()
            .foregroundStyle(BBTheme.Colors.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
            // Window coordinates on both sides: inside a List row a named space
            // of the screen's resolves as the window, so its zero was the
            // screen's top and the List dropped the row before it got there.
            .onGeometryChange(for: Bool.self) { proxy in
                proxy.frame(in: .global).maxY <= barBottom
            } action: { gone in
                scrolledAway = gone
                reportScrolledAway?(gone)
            }
            // A List takes the row out when a fast scroll carries it past the
            // screen's top between two frames, with no last report; a heading
            // that has left the screen is under the bar. Back on screen it
            // says where it is again.
            .onDisappear { reportScrolledAway?(true) }
            .onAppear { reportScrolledAway?(scrolledAway) }
            .padding(.top, topPadding)
            .padding(.horizontal, horizontalPadding)
        }
    }

    /// Ideal width: the widest word with `spare` free, so `ViewThatFits`
    /// takes the first style whose words all fit; a width it gets reaches
    /// the text untouched.
    private func styled(_ style: BBScreenTitleFit.Style) -> some View {
        WidestWordIdeal(spare: BBScreenTitleFit.spare) {
            Text(title.oneWordALine).font(style.font).hidden().accessibilityHidden(true)
            Text(title).font(style.font)
        }
    }
}

/// A page's own title in the theme's faces: `BBTheme.Typography.title1`,
/// stepping to `title2` and `title3` while its widest word misses the width,
/// the rule `BBScreenHeading` follows with the system's faces, and past
/// `title3` a size smaller as `BBSteppedText` does. Where every word fits at
/// `title1` it draws exactly as a plain `title1` does; it never breaks inside
/// a word (de «Geburtsdatum» on a 320-pt screen at AX2). The caller sets
/// colour, alignment and `fixedSize`.
struct BBSteppedTitle: View {
    let text: String

    init(_ text: String) { self.text = text }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            stepped(BBTheme.Typography.title1)
            stepped(BBTheme.Typography.title2)
            // `title3`, then at smaller sizes while a word still misses (fi
            // «nukkumaanmenoajat?» on a 320-pt screen at AX2).
            BBSteppedText(text, face: .title3)
        }
        .wordFitTypesetting()
    }

    /// Ideal width: the widest word with `spare` free, so `ViewThatFits`
    /// takes the first face whose words all fit; a width it gets reaches the
    /// text untouched.
    private func stepped(_ style: (String) -> Text) -> some View {
        WidestWordIdeal(spare: BBScreenTitleFit.spare) {
            style(text.oneWordALine).hidden().accessibilityHidden(true)
            style(text)
        }
    }
}

/// `BBScreenHeading` as a List's first section: flush with the sections'
/// edges, where the bar's large title stands, on the screen's ground, and
/// lg above the next section as in a stack (the list's own section gap is
/// half as much again). Where the bar holds the title there is no section
/// at all, so the list starts where it did.
///
/// The heading is the section's header, not a row: a row is cut by the
/// cell's rounded corners, which took about 4 pt off the first glyphs of a
/// two-line heading (fr «Indications masquées» on 320 pt). A header is not
/// clipped; its own capitals and insets are turned off.
struct BBScreenListHeading: View {
    let title: String

    /// The grouped list's margin above a first section that has no header.
    /// A header with zero insets gives it up, which lifted the heading 35 pt
    /// above where its row stood; the padding puts it back (5 pt higher at
    /// Large, where the row's 44-pt minimum height centred it lower).
    static let topMargin: CGFloat = 35

    @Environment(\.bbScreenTitleInBar) private var inBar

    var body: some View {
        if !inBar {
            Section {
            } header: {
                BBScreenHeading(title: title, topPadding: Self.topMargin)
                    .textCase(nil)
                    .listRowInsets(EdgeInsets())
            }
            .listSectionSpacing(BBTheme.Spacing.lg)
        }
    }
}

/// Tells the bar's own title when the heading has scrolled under the bar.
typealias BBScreenHeadingScrolledAway = @MainActor @Sendable (Bool) -> Void

private struct BBScreenTitleInBarKey: EnvironmentKey {
    /// A heading outside `bbScreenTitle` draws nothing: the bar is assumed to
    /// hold the title.
    static let defaultValue = true
}

private struct BBScreenHeadingScrolledAwayKey: EnvironmentKey {
    static let defaultValue: BBScreenHeadingScrolledAway? = nil
}

/// The bar's bottom edge in window coordinates: the heading has gone once
/// its last line is above it.
private struct BBScreenBarBottomKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    var bbScreenTitleInBar: Bool {
        get { self[BBScreenTitleInBarKey.self] }
        set { self[BBScreenTitleInBarKey.self] = newValue }
    }

    var bbScreenHeadingScrolledAway: BBScreenHeadingScrolledAway? {
        get { self[BBScreenHeadingScrolledAwayKey.self] }
        set { self[BBScreenHeadingScrolledAwayKey.self] = newValue }
    }

    var bbScreenBarBottom: CGFloat {
        get { self[BBScreenBarBottomKey.self] }
        set { self[BBScreenBarBottomKey.self] = newValue }
    }
}
