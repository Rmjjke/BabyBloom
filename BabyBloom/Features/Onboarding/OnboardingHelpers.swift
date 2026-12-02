import SwiftUI

// MARK: - Typed step

enum OnboardingStep: Int, CaseIterable {
    case welcome
    case name
    case birth
    /// With the day plan only. Right after Birth: its defaults need the birth
    /// date and the weeks of pregnancy.
    case schedule
    case feeding
    case growth
    case fact
    case growthShowcase
    case notifications
    case widgets

    /// The pages a parent walks, in order: ten with the day plan, the nine of
    /// 1.4.0 without it.
    static func flow(dayPlanOn: Bool = DayPlanFlag.isOn) -> [OnboardingStep] {
        allCases.filter { dayPlanOn || $0 != .schedule }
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

    /// Goal Gradient Effect: front-loaded progress across the quiz pages. With
    /// one more page the bar starts lower, and no step is longer than the
    /// longest of the four-page bar (0.28).
    func quizProgress(dayPlanOn: Bool = DayPlanFlag.isOn) -> Double {
        switch (self, dayPlanOn) {
        case (.name, false):     return 0.22
        case (.birth, false):    return 0.50
        case (.feeding, false):  return 0.78
        case (.name, true):      return 0.18
        case (.birth, true):     return 0.40
        case (.schedule, true):  return 0.62
        case (.feeding, true):   return 0.82
        case (.growth, _):       return 1.0
        default:                 return 0
        }
    }

    func next(dayPlanOn: Bool = DayPlanFlag.isOn) -> OnboardingStep? {
        neighbour(by: 1, dayPlanOn: dayPlanOn)
    }

    func previous(dayPlanOn: Bool = DayPlanFlag.isOn) -> OnboardingStep? {
        neighbour(by: -1, dayPlanOn: dayPlanOn)
    }

    private func neighbour(by offset: Int, dayPlanOn: Bool) -> OnboardingStep? {
        let flow = Self.flow(dayPlanOn: dayPlanOn)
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
                if stacked {
                    VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
                        icon
                        styled(Text(bullet.text))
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
func onboardingCenteredScroll<Content: View>(@ViewBuilder _ content: @escaping () -> Content) -> some View {
    GeometryReader { geo in
        ScrollView(showsIndicators: false) {
            content()
                .frame(maxWidth: .infinity, minHeight: geo.size.height)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

func backButton(action: @escaping () -> Void) -> some View {
    HStack {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 14, weight: .semibold))
                Text("button.back".l)
                    .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .medium, design: .rounded))
            }
            .foregroundStyle(BBTheme.Colors.textSecondary)
        }
        .padding(.leading, BBTheme.Spacing.lg)
        .padding(.top, 12)
        Spacer()
    }
}
