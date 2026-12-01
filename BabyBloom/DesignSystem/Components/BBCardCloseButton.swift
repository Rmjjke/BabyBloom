import SwiftUI

/// A card's ×. It sits outside the card's other buttons (`bbCardCorner`), so
/// a tap on it can never do what they do.
struct BBCardCloseButton: View {
    /// Names the card it closes: focus can land on × first, and a screen can
    /// have several.
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(BBTheme.Colors.textSecondary)
                .frame(width: 28, height: 28)
                .background(Circle().fill(BBTheme.Colors.background))
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

extension View {
    /// Where a 44 pt control floats over a card's top trailing corner: 8 pt
    /// into the padding, so the title, not the control, sets the row's height.
    func bbCardCorner() -> some View {
        padding(.top, BBTheme.Spacing.md - 8)
            .padding(.trailing, BBTheme.Spacing.md - 8)
    }
}
