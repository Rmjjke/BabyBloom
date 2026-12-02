import SwiftUI

/// Home's sleep card: the state, the logging block, and the state's own
/// action. It is not one tap target. It draws what `SleepCardContent` says
/// and computes nothing.
///
/// One stack for every state, so the block stays the same view (and its
/// button keeps VoiceOver's focus) as the baby falls asleep or wakes.
struct BBNextSleepCard<Block: View>: View {
    let card: SleepCardContent
    /// How full the bar is; nil: this state has none.
    let progress: Double?
    /// nil while awake, and for a sleep whose end is ahead of the clock: that
    /// one has no timer.
    let running: SleepPiece?
    var isTitleFocused: AccessibilityFocusState<Bool>.Binding
    let onTypeChange: (SleepEntry.SleepType) -> Void
    let onAction: (SleepCardContent.Action) -> Void
    /// The plan row's push; nil leaves the row out.
    var onOpenPlan: (() -> Void)?
    @ViewBuilder let block: () -> Block

    var body: some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.md) {
            VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) { state }
            block()
            if let action = card.action { own(action) }
            if let onOpenPlan {
                VStack(spacing: 0) {
                    Divider()
                    DayPlanLinkRow(identifier: "home.day_plan", action: onOpenPlan)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The same in every state, so the block never moves sideways.
        .padding(BBTheme.Spacing.md)
        .background { SleepCardBox(isAsleep: card.layout == .asleep) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.next_sleep")
    }

    @ViewBuilder
    private var state: some View {
        if card.layout == .asleep, let running {
            SleepTimerHeading(title: card.title, start: running.start, isFocused: isTitleFocused,
                              identifier: Self.titleID)
            SleepTypeControl(type: running.type, onChange: onTypeChange)
        } else {
            BBSteppedText(card.title)
                .foregroundStyle(BBTheme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused(isTitleFocused)
                .accessibilityIdentifier(Self.titleID)
        }
        if let hero = card.hero { self.hero(hero) }
        if let progress { BBSleepPlanBar(progress: progress) }
        if let line = card.line {
            Text(line.shown)
                .font(Self.textFont)
                .foregroundStyle(isLineMain ? BBTheme.Colors.textPrimary : BBTheme.Colors.textSecondary)
                .wordFitTypesetting()
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(line.spoken)
                .accessibilityIdentifier("home.next_sleep.line")
        }
        ForEach(card.rows, id: \.label) { row in
            BBValueRow(shape: .byFit) {
                Text(row.label)
                    .font(Self.textFont)
                    .foregroundStyle(BBTheme.Colors.textSecondary)
            } value: {
                BBTheme.Typography.metricSmall(row.value.shown)
                    .foregroundStyle(BBTheme.Colors.textPrimary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(row.label), \(row.value.spoken)")
        }
    }

    /// Where no large time says it, the line is what there is to read.
    private var isLineMain: Bool { card.layout == .asleep || card.layout == .settle }

    private func hero(_ hero: SleepCardContent.Value) -> some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
            Text(hero.label)
                .font(BBTheme.Typography.scaled(13, relativeTo: .body, weight: .medium, design: .rounded))
                .foregroundStyle(BBTheme.Colors.textSecondary)
                .wordFitTypesetting()
                .fixedSize(horizontal: false, vertical: true)
            BBTheme.Typography.metric(hero.value.shown)
                .foregroundStyle(BBTheme.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(hero.label), \(hero.value.spoken)")
        .accessibilityIdentifier("home.next_sleep.hero")
    }

    private func own(_ action: SleepCardContent.Action) -> some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
            if let explanation = action.explanation {
                Text(explanation)
                    .font(Self.textFont)
                    .foregroundStyle(BBTheme.Colors.textSecondary)
                    .wordFitTypesetting()
                    .fixedSize(horizontal: false, vertical: true)
            }
            BBSecondaryButton(action.title) { onAction(action) }
                .accessibilityIdentifier("home.next_sleep.action")
        }
    }

    private static var titleID: String { "home.next_sleep.title" }

    private static var textFont: Font {
        BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded)
    }
}

/// How much of a planned sleep or time awake has passed. It never turns red:
/// being past the plan is not an error. VoiceOver reads the texts around it.
struct BBSleepPlanBar: View {
    let progress: Double
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                RoundedRectangle(cornerRadius: 6)
                    .fill(BBTheme.Colors.primary.opacity(0.12))
                RoundedRectangle(cornerRadius: 6)
                    .fill(BBTheme.Colors.primary)
                    .frame(width: geometry.size.width * progress)
                    .animation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.8), value: progress)
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}
