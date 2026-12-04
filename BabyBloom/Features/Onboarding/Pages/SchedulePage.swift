import SwiftUI

// MARK: - Schedule (page 4 of 10, with the day plan)

/// The usual wake time and bedtime, asked before the baby exists: the flow
/// holds them and stores them with the baby on the last page. The defaults
/// come from the age, so a parent who agrees only taps Next. The nap count is
/// not asked; it stays on Auto.
///
/// Both pickers offer only times inside the limits, so the limits never hold
/// Next; the fit check does, and while it shows it replaces the preview, so
/// its reason and its fix are the next thing on the page.
struct SchedulePage: View {
    let edit: SleepScheduleEdit
    let onSet: (SleepScheduleEdit.Time, Int) -> Void
    let onFix: (_ bedtimeMinutes: Int) -> Void
    let onBack: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var focusedTime: SleepScheduleEdit.Time?
    /// The fit card's frame in the scroll view's visible area.
    @State private var fitFrame: CGRect = .zero
    @State private var visibleHeight: CGFloat = 0

    private static let fitID = "fit"

    var body: some View {
        let misfit = edit.misfit
        VStack(spacing: 0) {
            // sm of clear space under Back, so scrolled text never reaches it;
            // the hero gives the same sm back, so the page at rest is unchanged.
            backButton(action: onBack)
                .padding(.bottom, BBTheme.Spacing.sm)

            ScrollViewReader { proxy in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: BBTheme.Spacing.xl) {
                        onboardingHeroIcon("bed.double.fill", color: BBTheme.Colors.sleep)
                            .padding(.top, BBTheme.Spacing.md - BBTheme.Spacing.sm)

                        VStack(spacing: BBTheme.Spacing.sm) {
                            BBSteppedTitle("onboarding.plan.schedule_title".l)
                                .foregroundStyle(BBTheme.Colors.textPrimary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("onboarding.plan.schedule_body".l)
                                .font(BBTheme.Typography.scaled(14, relativeTo: .body, weight: .regular, design: .rounded))
                                .foregroundStyle(BBTheme.Colors.textSecondary)
                                .multilineTextAlignment(.center)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        VStack(alignment: .leading, spacing: 0) {
                            VStack(spacing: BBTheme.Spacing.sm) {
                                BBScheduleTimes(schedule: edit.shown, focus: $focusedTime,
                                                identifierPrefix: "onboarding.schedule", onChange: onSet)
                            }
                            .frame(maxWidth: .infinity)
                            .bbCard()

                            SleepScheduleFooter(BBScheduleTimes.limits)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.top, BBTheme.Spacing.sm)

                            if let misfit {
                                // Nothing is saved yet, so it never says "Not
                                // saved until it fits."
                                BBScheduleFit(misfit: misfit, isHeld: false,
                                              identifierPrefix: "onboarding.schedule") { bedtime in
                                    onFix(bedtime)
                                    afterVoiceOverMoves { focusedTime = .bedtime }
                                }
                                .bbCard()
                                .onGeometryChange(for: CGRect.self, of: { $0.frame(in: .scrollView) }) { fitFrame = $0 }
                                .id(Self.fitID)
                                .padding(.top, BBTheme.Spacing.md)
                            }
                        }

                        if misfit == nil {
                            preview(edit.plan)
                        }
                    }
                    .padding(.horizontal, BBTheme.Spacing.lg)
                    .padding(.bottom, 20)
                }
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { visibleHeight = $0 }
                // Also on arrival: back from Birth with an older date, the card
                // can be there from the first frame, below the fold.
                .onChange(of: misfit != nil, initial: true) { before, shows in
                    guard shows else { return }
                    if !before {
                        // Focus stays on the picker; the title is said once.
                        AccessibilityNotification.Announcement("schedule.fit_title".l).post()
                    }
                    reveal(with: proxy)
                }
            }
        }
    }

    // MARK: Fit check

    /// Its last line or button fully in view above Next; a card taller than
    /// the room shows its top first, and the button is scrolled to.
    private func reveal(with proxy: ScrollViewProxy) {
        Task { @MainActor in
            // The card is measured a pass or two after it is inserted; the
            // anchor needs its height.
            for _ in 0..<10 where fitFrame.height == 0 {
                try? await Task.sleep(for: .milliseconds(16))
            }
            guard fitFrame.height > 0 else { return }
            // Already fully in view: the page stays where the parent has it.
            guard fitFrame.minY < 0 || fitFrame.maxY > visibleHeight else { return }
            let anchor: UnitPoint = fitFrame.height > visibleHeight ? .top : .bottom
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
                proxy.scrollTo(Self.fitID, anchor: anchor)
            }
        }
    }

    /// The tapped button is gone, so VoiceOver moves by itself first and
    /// would override a focus set at once.
    private func afterVoiceOverMoves(_ setFocus: @escaping @MainActor () -> Void) {
        Task {
            try? await Task.sleep(for: .seconds(SavedRowCueModel.focusDelay))
            setFocus()
        }
    }

    // MARK: Preview

    /// Three rows, not the whole day: a newborn's naps would push the rest
    /// off the page, and the plan screen has the full day.
    private func preview(_ plan: SleepBasePlan) -> some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
            Text("schedule.preview_title".l)
                .font(BBTheme.Typography.scaled(13, relativeTo: .footnote, weight: .medium, design: .rounded))
                .foregroundStyle(BBTheme.Colors.textSecondary)
                .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading, spacing: BBTheme.Spacing.md) {
                if !plan.isNightOnly {
                    BBValueRow(shape: .byFit) {
                        Text("schedule.naps".l)
                            .font(Self.textFont)
                            .foregroundStyle(BBTheme.Colors.textSecondary)
                    } value: {
                        BBTheme.Typography.metricSmall("\(plan.napCount)")
                            .foregroundStyle(BBTheme.Colors.textPrimary)
                    }
                    .accessibilityElement(children: .combine)
                    if let first = plan.naps.first {
                        stackedValue("onboarding.plan.first_nap".l, SleepPlanText.plannedRange(first))
                    }
                }
                stackedValue("sleep.type.night".l, SleepPlanText.plannedTime(plan.bedtimeMinutes))
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .bbCard()
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("onboarding.schedule.preview")

            VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
                if plan.isNightOnly {
                    SleepScheduleFooter("nextsleep.night_only_body".l)
                } else {
                    if edit.row?.weakEvidence == true {
                        SleepScheduleFooter("dayplan.note_soft".l)
                    }
                    SleepScheduleFooter("schedule.preview_footer".l)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func stackedValue(_ label: String, _ value: SpokenText) -> some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
            Text(label)
                .font(Self.textFont)
                .foregroundStyle(BBTheme.Colors.textSecondary)
            BBTheme.Typography.metricSmall(value.shown)
                .foregroundStyle(BBTheme.Colors.textPrimary)
                .accessibilityLabel(value.spoken)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private static var textFont: Font {
        BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded)
    }
}
