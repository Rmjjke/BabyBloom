import SwiftUI

/// "Fitted to your baby": a caption for the whole plan, with no card and no
/// tap. Its glyph is the one the fit switch carries, and nothing else.
struct BBPlanMark: View {
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: BBTheme.Spacing.xs) {
            Image(systemName: "sparkles")
                .font(BBTheme.Typography.scaled(13, relativeTo: .footnote, weight: .regular, design: .default))
                .foregroundStyle(BBTheme.Colors.primary)
                .accessibilityHidden(true)
            Text(text)
                .font(BBTheme.Typography.scaled(13, relativeTo: .footnote, weight: .regular, design: .rounded))
                .foregroundStyle(BBTheme.Colors.textSecondary)
                .wordFitTypesetting()
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}
