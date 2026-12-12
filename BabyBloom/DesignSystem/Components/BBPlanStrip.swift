import SwiftUI

/// How much the fitted plan knows: three segments, one per full day counted,
/// and a text that says the same. Not a button. A counted day is filled and
/// one not yet counted is outlined, so the step does not rest on colour; the
/// segments keep their size at every text size and VoiceOver reads the text.
struct BBPlanStrip: View {
    static let segments = 3

    let filled: Int
    let texts: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
            HStack(spacing: BBTheme.Spacing.xs) {
                ForEach(0 ..< Self.segments, id: \.self) { index in
                    Group {
                        if index < filled {
                            Capsule().fill(BBTheme.Colors.primary)
                        } else {
                            Capsule().strokeBorder(BBTheme.Colors.primary, lineWidth: 1.5)
                        }
                    }
                    .frame(width: 24, height: 6)
                }
            }
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
                ForEach(Array(texts.enumerated()), id: \.offset) { index, text in
                    Text(text)
                        .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded))
                        .foregroundStyle(index == 0 ? BBTheme.Colors.textPrimary : BBTheme.Colors.textSecondary)
                        .wordFitTypesetting()
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .bbCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(texts.joined(separator: " "))
    }
}
