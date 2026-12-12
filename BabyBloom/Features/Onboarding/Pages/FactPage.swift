import SwiftUI

// MARK: - Fact / delight (page 7 of 10)

struct FactPage: View {
    let babyName: String
    let birthDate: Date
    let feedingType: Baby.FeedingType
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appear = false
    @State private var shownNumber = 0
    @State private var drift = false
    /// Picked ONCE in onAppear and held as state. A computed property here was
    /// a real bug: its time-based seed changed between body evaluations, so
    /// the counter animated one fact's number while the text showed another's.
    @State private var fact: OnboardingFacts.Fact = OnboardingFacts.pool[0]
    @State private var countTask: Task<Void, Never>?

    var body: some View {
        VStack(spacing: 0) {
            // Centred while it fits; at the accessibility sizes on a small
            // phone the content scrolls and the button under it stays put.
            onboardingCenteredScroll {
            VStack(spacing: BBTheme.Spacing.xl) {
                illustration
                    .padding(.horizontal, BBTheme.Spacing.lg)
                    .scaleEffect(appear ? 1 : 0.9)
                    .opacity(appear ? 1 : 0)

                VStack(spacing: BBTheme.Spacing.md) {
                    Text("onboarding.fact.title".l)
                        .font(BBTheme.Typography.scaled(14, relativeTo: .body, weight: .semibold, design: .rounded))
                        .foregroundStyle(BBTheme.Colors.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4)
                        .background(BBTheme.Colors.primary.opacity(0.1))
                        .background(BBTheme.Colors.surface)
                        .cornerRadius(BBTheme.Radius.pill)

                    Text(OnboardingFacts.body(for: fact, name: babyName))
                        .font(BBTheme.Typography.scaled(17, relativeTo: .body, weight: .medium, design: .rounded))
                        .foregroundStyle(BBTheme.Colors.textPrimary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, BBTheme.Spacing.lg)
                        .fixedSize(horizontal: false, vertical: true)

                    // Guideline 1.4.1: health information cites its source,
                    // and the citation is easy for the user to find — right
                    // under the claim, as a tappable link.
                    // `primary` tint and a 44pt floor, matching the growth
                    // screen's citations — one affordance for one concept.
                    // The arrow rides inside the Text so it scales with type.
                    Link(destination: fact.source) {
                        Text("\(SourceLine.text(fact.sourceKey.l)) \(Image(systemName: "arrow.up.right"))")
                            // The arrow inside a Text cannot be hidden: the label
                            // leaves it unspoken.
                            .accessibilityLabel(SourceLine.text(fact.sourceKey.l))
                            .multilineTextAlignment(.center)
                            .font(BBTheme.Typography.scaled(12, relativeTo: .caption1, weight: .medium, design: .rounded))
                            .foregroundStyle(BBTheme.Colors.primary)
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .padding(.horizontal, BBTheme.Spacing.lg)
                }
                .offset(y: appear ? 0 : 20)
                .opacity(appear ? 1 : 0)
            }
            .padding(.vertical, BBTheme.Spacing.lg)
            }

            // A plain "Next": the commitment CTA now lives on the widget page,
            // the last page before the loader it kicks off.
            BBPrimaryButton("button.next".l, icon: "arrow.right") {
                onContinue()
            }
            .accessibilityIdentifier("onboarding.next")
            .padding(.horizontal, BBTheme.Spacing.lg)
            .bbReadableColumn()
            .padding(.bottom, 40)
            .opacity(appear ? 1 : 0)
        }
        .onAppear {
            // Seed from seconds-of-day: varied across launches, fixed within one.
            fact = OnboardingFacts.pick(
                ageMonths: Baby.months(from: birthDate),
                feedingType: feedingType,
                seed: Calendar.current.component(.second, from: Date())
                    + 60 * Calendar.current.component(.minute, from: Date())
            )
            withAnimation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.1)) {
                appear = true
            }
            // A range fact shows no figure, so nothing counts up.
            if fact.captionKey != nil { startCounting(to: fact.number) }
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 6).repeatForever(autoreverses: true)) {
                drift = true
            }
        }
        .onDisappear { countTask?.cancel() }
    }

    // MARK: - Illustration

    /// The card stays alive after the entrance: the fact's number counts up
    /// and the brand symbols drift slowly — both stop under Reduce Motion
    /// (the number then just appears).
    private var illustration: some View {
        VStack(spacing: BBTheme.Spacing.sm) {
            Image(systemName: "leaf.fill")
                .font(.system(size: 40))
                .foregroundStyle(BBTheme.Colors.primary)
                .accessibilityHidden(true)
            if let captionKey = fact.captionKey {
                figure(caption: captionKey.l)
            }
        }
        .padding(.vertical, BBTheme.Spacing.lg)
        // At least 200 tall; a caption at the large text sizes grows the card.
        .frame(maxWidth: .infinity, minHeight: 200)
        .background {
            ZStack {
                RoundedRectangle(cornerRadius: BBTheme.Radius.xl)
                    .fill(
                        LinearGradient(
                            colors: [BBTheme.Colors.primary.opacity(drift ? 0.20 : 0.14),
                                     BBTheme.Colors.accent.opacity(drift ? 0.16 : 0.22)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                driftingSymbol("heart.fill",  tint: BBTheme.Colors.feeding, x: -110, size: 16, phase: 0)
                driftingSymbol("moon.fill",   tint: BBTheme.Colors.sleep,   x: 116,  size: 18, phase: 1)
                driftingSymbol("drop.fill",   tint: BBTheme.Colors.diaper,  x: -60,  size: 13, phase: 2)
                driftingSymbol("sparkles",    tint: BBTheme.Colors.accent,  x: 70,   size: 14, phase: 3)
            }
            .accessibilityHidden(true)
        }
    }

    /// A figure says what it counts, and VoiceOver reads the two as one.
    private func figure(caption: String) -> some View {
        VStack(spacing: BBTheme.Spacing.xs) {
            Text("\(shownNumber)")
                .font(BBTheme.Typography.scaled(44, relativeTo: .largeTitle, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(BBTheme.Colors.primary)
                .contentTransition(.numericText())
            Text(caption)
                .font(BBTheme.Typography.scaled(13, relativeTo: .footnote, weight: .medium, design: .rounded))
                .foregroundStyle(BBTheme.Colors.textPrimary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, BBTheme.Spacing.lg)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(fact.number) \(caption)"))
    }

    private func driftingSymbol(_ name: String, tint: Color, x: CGFloat, size: CGFloat, phase: Double) -> some View {
        Image(systemName: name)
            .font(.system(size: size))
            .foregroundStyle(tint.opacity(0.55))
            .offset(x: x, y: drift ? -18 - phase * 4 : 14 + phase * 3)
            .animation(reduceMotion ? nil
                       : .easeInOut(duration: 5 + phase).repeatForever(autoreverses: true).delay(phase * 0.4),
                       value: drift)
    }

    /// Steps the number up roughly within a second, whatever its size.
    private func startCounting(to target: Int) {
        guard !reduceMotion else { shownNumber = target; return }
        shownNumber = 0
        countTask = Task { @MainActor in
            for value in 1...max(1, target) {
                try? await Task.sleep(nanoseconds: UInt64(900_000_000 / UInt64(max(1, target))))
                withAnimation(.snappy) { shownNumber = value }
            }
        }
    }
}
