import SwiftUI

// MARK: - Typed step

enum OnboardingStep: Int, CaseIterable {
    case welcome
    case name
    case birth
    /// Right after Birth: its defaults need the birth date and the weeks of
    /// pregnancy.
    case schedule
    case feeding
    case growth
    case fact
    case growthShowcase
    case notifications
    case widgets

    /// The pages a parent walks, in order.
    static func flow() -> [OnboardingStep] {
        allCases
    }

    /// Quiz pages show the progress bar and bottom nav. The four info pages
    /// that follow Growth — fact, growthShowcase, notifications, widgets — are
    /// not quiz pages, so neither the bar nor `quizProgress`'s denominator
    /// moves when the flow grows or is reordered.
    var isQuiz: Bool {
        switch self {
        case .name, .birth, .schedule, .feeding, .growth: return true
        default: return false
        }
    }

    /// Goal Gradient Effect: front-loaded progress across the quiz pages. The
    /// five-page bar starts lower than the four-page one's 0.22 did, and no
    /// step is longer than that bar's longest (0.28).
    func quizProgress() -> Double {
        switch self {
        case .name:      return 0.18
        case .birth:     return 0.40
        case .schedule:  return 0.62
        case .feeding:   return 0.82
        case .growth:    return 1.0
        default:         return 0
        }
    }

    func next() -> OnboardingStep? {
        neighbour(by: 1)
    }

    func previous() -> OnboardingStep? {
        neighbour(by: -1)
    }

    private func neighbour(by offset: Int) -> OnboardingStep? {
        let flow = Self.flow()
        guard let index = flow.firstIndex(of: self), flow.indices.contains(index + offset) else { return nil }
        return flow[index + offset]
    }
}

// MARK: - Helpers

/// Onboarding page hero: a themed SF Symbol inside a soft category-colored
/// circle. Replaces the previous emoji heroes, which rendered as tofu "?"
/// squares on the simulator.
func onboardingHeroIcon(_ systemName: String, color: Color) -> some View {
    Image(systemName: systemName)
        .font(.system(size: 56, weight: .medium))
        .foregroundStyle(color)
        .frame(width: 120, height: 120)
        .background(color.opacity(0.22), in: Circle())
        .accessibilityHidden(true)
}

/// The bullet card of the info pages: one shape for all its rows, each text
/// beside its icon while every word fits there, else each text under its
/// icon, so a long word (ru «бодрствования», de «Gewichtszunahme») on a
/// 320-pt screen at the accessibility sizes is never broken.
struct OnboardingBulletList: View {
    let bullets: [(icon: String, text: String)]
    let tint: Color
    let badgeOpacity: Double

    var body: some View {
        ViewThatFits(in: .horizontal) {
            rows(stacked: false)
            rows(stacked: true)
        }
        .padding(BBTheme.Spacing.lg)
        .background(BBTheme.Colors.surface)
        .cornerRadius(BBTheme.Radius.lg)
        .bbShadow(BBTheme.Shadow.card)
    }

    /// Beside, each text's ideal width is its widest word's, so the stack's
    /// is its widest word's beside the icon: the width the ViewThatFits compares.
    private func rows(stacked: Bool) -> some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.md) {
            ForEach(Array(bullets.enumerated()), id: \.offset) { _, bullet in
                let icon = Image(systemName: bullet.icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 32, height: 32)
                    .background(tint.opacity(badgeOpacity), in: Circle())
                    .accessibilityHidden(true)
                if stacked {
                    VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
                        icon
                        // Under its icon a word can still miss the card's
                        // width (da «Søvnpåmindelserne» on 320 pt at AX2):
                        // the text then steps down a size.
                        styled(BBSteppedText(bullet.text, face: Self.textFace))
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    HStack(alignment: .top, spacing: BBTheme.Spacing.md) {
                        icon
                        styled(WordWrappingText(text: bullet.text))
                        Spacer(minLength: 0)
                    }
                }
            }
        }
    }

    private static let textFace = BBSteppedText.Face(size: 14, style: .body, weight: .medium, design: .rounded)

    private func styled(_ text: some View) -> some View {
        text
            .font(BBTheme.Typography.scaled(14, relativeTo: .body, weight: .medium, design: .rounded))
            .foregroundStyle(BBTheme.Colors.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Vertically centred content that falls back to scrolling. Pages built on
/// bare Spacers squeeze their texts at large type sizes and truncate the
/// question; a scroll view lets the title take the height it needs.
///
/// `keepsFieldInView` is for a page with a focused field, marked by
/// `onboardingKeptInView()`: where the space the keyboard leaves cannot show
/// the field whole with sm clear under it (a two-line title with Bold Text),
/// the page scrolls just that far. Where it can, nothing moves, since a
/// scroll never passes the content's top.
@MainActor func onboardingCenteredScroll<Content: View>(keepsFieldInView: Bool = false,
                                             @ViewBuilder _ content: @escaping () -> Content) -> some View {
    GeometryReader { geo in
        ScrollViewReader { proxy in
            ScrollView(showsIndicators: false) {
                content()
                    .bbReadableColumn()
                    .frame(maxWidth: .infinity, minHeight: geo.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
            // A page with no bar sits at the top edge, where a scroll view
            // would draw its text under the clock; the frame stops it there.
            .clipped()
            // The keyboard rises after the page appears and shrinks the space.
            .onChange(of: geo.size.height) {
                if keepsFieldInView { proxy.scrollTo(OnboardingKeptInView.id, anchor: .bottom) }
            }
        }
    }
}

extension View {
    /// The field `onboardingCenteredScroll(keepsFieldInView:)` keeps in view.
    /// The page scrolls to a clear shape behind it that reaches sm further
    /// down; the negative padding leaves the field's own layout as it was.
    func onboardingKeptInView() -> some View {
        background {
            Color.clear
                .id(OnboardingKeptInView.id)
                .padding(.bottom, -BBTheme.Spacing.sm)
        }
    }
}

private enum OnboardingKeptInView {
    static let id = "onboarding.kept-in-view"
}

/// The frame of a page with Back: the label, then the scroll area sm below
/// it, which ends where the page does, at the top of the Next band that
/// stands under the page. The clip keeps scrolled content inside that area.
@MainActor func onboardingBackPage<Content: View>(onBack: @escaping () -> Void,
                                       @ViewBuilder _ content: () -> Content) -> some View {
    VStack(spacing: 0) {
        backButton(action: onBack)
            .bbReadableColumn()
        content()
            .padding(.top, BBTheme.Spacing.sm)
            .clipped()
    }
}

func backButton(action: @escaping () -> Void) -> some View {
    HStack {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "chevron.backward")
                    .font(.system(size: 14, weight: .semibold))
                    .accessibilityHidden(true)
                Text("button.back".l)
                    .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .medium, design: .rounded))
            }
            .foregroundStyle(BBTheme.Colors.textSecondary)
        }
        .accessibilityIdentifier("onboarding.back")
        .padding(.leading, BBTheme.Spacing.lg)
        .padding(.top, 12)
        Spacer()
    }
}
