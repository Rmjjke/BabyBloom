import SwiftUI

/// "How the Plan Works": the steps the plan takes, each a title and a body,
/// with no numbers, icons or folding. The steps are not a sequence, and
/// folded text is easy to miss at the largest sizes. The guide line is last.
struct DayPlanHowSheet: View {
    /// The plan's mode when the sheet opened.
    let mode: SleepPlanMode
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BBTheme.Spacing.lg) {
                    ForEach(DayPlanContent.howSteps(mode: mode), id: \.id) { step in
                        VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
                            Text(step.title)
                                .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .semibold,
                                                                design: .rounded))
                                .accessibilityAddTraits(.isHeader)
                            Text(step.body.shown)
                                .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular,
                                                                design: .rounded))
                                .accessibilityLabel(step.body.spoken)
                        }
                        .foregroundStyle(BBTheme.Colors.textPrimary)
                        .wordFitTypesetting()
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("dayplan.how.\(step.id.rawValue)")
                    }
                }
                .padding(.horizontal, BBTheme.Spacing.md)
                .padding(.top, BBTheme.Spacing.md)
                .padding(.bottom, BBTheme.Spacing.xl)
            }
            .background(BBTheme.Colors.background.ignoresSafeArea())
            .navigationTitle("dayplan.how.title".l)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    BBBarButton(.close) { dismiss() }
                        .accessibilityIdentifier("dayplan.how.close")
                }
            }
        }
        .presentationDetents([.large])
    }
}
