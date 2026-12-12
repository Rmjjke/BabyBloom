import SwiftUI

/// The day review: the date's label, then its figure in smaller type, the
/// days it was compared with, and the three sleeps against the baby's own
/// usual range. No points, weights or bars: the rows say what the day was,
/// never what each cost.
struct DayRhythmReviewSheet: View {
    let review: DayRhythmContent.Review

    @Environment(\.dismiss) private var dismiss
    @State private var showsAbout = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BBTheme.Spacing.md) {
                    labelCard
                    rows
                    DayRhythmAboutRow { showsAbout = true }
                        .accessibilityIdentifier("rhythm.review.about")
                }
                .padding(.horizontal, BBTheme.Spacing.md)
                .padding(.top, BBTheme.Spacing.md)
                .padding(.bottom, BBTheme.Spacing.xl)
            }
            .background(BBTheme.Colors.background.ignoresSafeArea())
            .navigationTitle(RhythmDayText.fullDate(review.date))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    BBBarButton(.close) { dismiss() }
                        .accessibilityIdentifier("rhythm.review.close")
                }
            }
            .navigationDestination(isPresented: $showsAbout) { DayRhythmAboutContent() }
        }
        .accessibilityIdentifier("rhythm.review")
        .presentationDetents([.large])
    }

    private var labelCard: some View {
        HStack(alignment: .firstTextBaseline, spacing: BBTheme.Spacing.sm) {
            BBRhythmSwatch(band: review.band, size: 28)
                .bbCentredOnFirstLine(size: 20, relativeTo: .title3, weight: .semibold)
            VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
                BBSteppedText(review.band.words, face: .reviewLabel)
                    .foregroundStyle(BBTheme.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                figureLine
                    .accessibilityIdentifier("rhythm.review.figure")
                Text(PluralFamily.rhythmReviewBasis.text(review.referenceDays))
                    .font(DayRhythmText.label)
                    .foregroundStyle(BBTheme.Colors.textSecondary)
                    .wordFitTypesetting()
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .bbCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("rhythm.review.label")
    }

    /// "Day Rhythm 74": the name, then the figure in semibold, in the
    /// language's own order; nothing after the figure.
    private var figureLine: Text {
        let format = "rhythm.day_rhythm.figure_fmt".l
        let number = Text(verbatim: "\(review.figure)")
            .font(BBTheme.Typography.scaled(13, relativeTo: .footnote, weight: .semibold).monospacedDigit())
        let parts = format.replacingOccurrences(of: "%1$d", with: "%d").components(separatedBy: "%d")
        guard parts.count == 2 else { return Text(String(format: format, review.figure)).font(DayRhythmText.label) }
        return (Text(parts[0]).font(DayRhythmText.label) + number + Text(parts[1]).font(DayRhythmText.label))
            .foregroundColor(BBTheme.Colors.textSecondary)
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(Array(review.rows.enumerated()), id: \.offset) { offset, row in
                if offset > 0 { Divider() }
                metricRow(row)
            }
        }
        .bbCard()
    }

    private func metricRow(_ row: DayRhythmContent.Review.Row) -> some View {
        let name = Text(row.metric.name)
            .font(DayRhythmText.text)
            .foregroundStyle(BBTheme.Colors.textPrimary)
        let value = Text(DurationText.minutes(row.value))
            .font(BBTheme.Typography.scaled(17, relativeTo: .body, weight: .semibold).monospacedDigit())
            .foregroundStyle(BBTheme.Colors.textPrimary)
        return VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
            // The value beside the name while both fit, under it otherwise.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: BBTheme.Spacing.sm) {
                    name.fixedSize()
                    Spacer(minLength: 0)
                    value.fixedSize()
                }
                VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
                    name.fixedSize(horizontal: false, vertical: true)
                    value.fixedSize(horizontal: false, vertical: true)
                }
            }
            Group {
                Text(row.position.words)
                Text(String(format: "rhythm.review.range_fmt".l,
                            DurationText.minutes(row.low), DurationText.minutes(row.high)))
            }
            .font(DayRhythmText.label)
            .foregroundStyle(BBTheme.Colors.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .wordFitTypesetting()
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, BBTheme.Spacing.sm)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("rhythm.review.\(row.metric.identifier)")
    }
}

extension BBSteppedText.Face {
    /// The day review's label: 20 semibold rounded relative to `.title3`.
    static let reviewLabel = BBSteppedText.Face(size: 20, style: .title3, weight: .semibold, design: .rounded)
}

// MARK: - About Day Rhythm

/// "About Day Rhythm" on its own, from the part.
struct DayRhythmAboutSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            DayRhythmAboutContent()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        BBBarButton(.close) { dismiss() }
                            .accessibilityIdentifier("rhythm.about.close")
                    }
                }
        }
        .presentationDetents([.large])
    }
}

/// The steps of "How the Plan Works"' shape: what the figure compares, when
/// a day has none, what the words mean, what the note and the cards compare
/// with; the guide line last. Pushed inside the day review's stack too.
struct DayRhythmAboutContent: View {
    private static let steps = ["compare", "none", "words", "age"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BBTheme.Spacing.lg) {
                ForEach(Self.steps, id: \.self) { step in
                    VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
                        Text("rhythm.day_rhythm.how.\(step)_title".l)
                            .font(DayRhythmText.action)
                            .accessibilityAddTraits(.isHeader)
                        Text("rhythm.day_rhythm.how.\(step)_body".l)
                            .font(DayRhythmText.text)
                    }
                    .accessibilityElement(children: .contain)
                }
                Text("rhythm.day_rhythm.how.guide_body".l)
                    .font(DayRhythmText.text)
            }
            .foregroundStyle(BBTheme.Colors.textPrimary)
            .wordFitTypesetting()
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, BBTheme.Spacing.md)
            .padding(.top, BBTheme.Spacing.md)
            .padding(.bottom, BBTheme.Spacing.xl)
        }
        .background(BBTheme.Colors.background.ignoresSafeArea())
        .navigationTitle("rhythm.day_rhythm.how_title".l)
        .navigationBarTitleDisplayMode(.inline)
        .accessibilityIdentifier("rhythm.about")
    }
}
