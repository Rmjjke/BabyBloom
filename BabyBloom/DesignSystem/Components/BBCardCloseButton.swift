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
                .frame(width: BBCardCorner.controlSize, height: BBCardCorner.controlSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// The "…" that opens a card's menu.
struct BBMoreIcon: View {
    var body: some View {
        Image(systemName: "ellipsis.circle")
            .font(.system(size: 22))
            .foregroundStyle(BBTheme.Colors.primary)
            .frame(width: BBCardCorner.controlSize, height: BBCardCorner.controlSize)
            .contentShape(Rectangle())
    }
}

/// Where a control floats over a card's top trailing corner: 8 pt into the
/// padding, so the title, not the control, sets the row's height.
enum BBCardCorner {
    static let controlSize: CGFloat = 44
    static let inset = BBTheme.Spacing.md - 8
    /// How far the control reaches into a content that starts at the padding.
    static let clearance = inset + controlSize - BBTheme.Spacing.md
}

extension View {
    func bbCardCorner() -> some View {
        padding([.top, .trailing], BBCardCorner.inset)
    }
}
