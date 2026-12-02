import SwiftUI

/// A sleep of the day plan: its type, when, and how long. On one line while
/// all of it fits there, else on three; always on three at the accessibility
/// sizes. `time` is held together so that it can break only after its dash.
/// A footer, when given, is a value row under all of it.
struct BBPlanRow: View {
    /// A label and its value under the row, such as the time a moved bedtime
    /// had in the parent's schedule.
    struct Footer: Equatable {
        let label: String
        let value: SpokenText
    }

    let type: String
    let time: SpokenText
    var duration: SpokenText?
    var footer: Footer?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if dynamicTypeSize.isAccessibilitySize {
                lines
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        VStack(alignment: .leading, spacing: 2) {
                            typeText
                            durationText
                        }
                        Spacer(minLength: BBTheme.Spacing.sm)
                        timeText
                    }
                    lines
                }
            }
            if let footer { footerText(footer) }
        }
        .planRowBox()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([type, time.spoken, duration?.spoken, footer.map { "\($0.label), \($0.value.spoken)" }]
            .compactMap { $0 }.joined(separator: ", "))
    }

    /// Label and value wrap as one text, so neither is cut at large sizes.
    /// A value row as on the notices: the label over the value at every size.
    private func footerText(_ footer: Footer) -> some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
            Text(footer.label)
                .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded))
                .foregroundStyle(BBTheme.Colors.textSecondary)
                .wordFitTypesetting()
            BBTheme.Typography.metricSmall(footer.value.shown)
                .foregroundStyle(BBTheme.Colors.textPrimary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var lines: some View {
        VStack(alignment: .leading, spacing: 2) {
            typeText
            timeText
            durationText
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var typeText: some View {
        Text(type)
            .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .semibold, design: .rounded))
            .foregroundStyle(BBTheme.Colors.textPrimary)
    }

    private var timeText: some View {
        BBTheme.Typography.metricSmall(time.shown)
            .foregroundStyle(BBTheme.Colors.textPrimary)
    }

    @ViewBuilder
    private var durationText: some View {
        if let duration {
            Text(duration.shown)
                .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded))
                .foregroundStyle(BBTheme.Colors.textSecondary)
        }
    }
}

/// A stretch awake between two sleeps of the plan, quieter than a sleep. The
/// schedule's preview draws its wake time the same way.
struct BBPlanAwakeRow: View {
    let label: String
    let value: SpokenText

    var body: some View {
        BBValueRow(shape: .byFit) {
            Text(label)
                .foregroundStyle(BBTheme.Colors.textSecondary)
        } value: {
            Text(value.shown)
                .foregroundStyle(BBTheme.Colors.textPrimary)
        }
        .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded))
        .planRowBox()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(value.spoken)")
    }
}

private extension View {
    func planRowBox() -> some View {
        bbBareRow().frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }
}
