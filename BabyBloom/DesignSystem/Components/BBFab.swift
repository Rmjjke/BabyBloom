import SwiftUI

// MARK: - BBFab
// Floating action button. Reachable in the thumb zone (bottom-trailing)
// for one-handed "add" during night feeds. Mirrors the toolbar "+" action —
// both entry points open the same Add sheet, so the toolbar button stays.
//
// Placement contract: attach as `.overlay(alignment: .bottomTrailing)` on the
// screen's ScrollView with `.padding(.trailing/.bottom, .md)` so it floats md
// above the tab bar. Lists must keep a bottom content inset of at least
// `contentInset` (56 + md + sm = 80) so their last row can scroll to sm above
// the button — the FAB never permanently covers content.
struct BBFab: View {
    static let size: CGFloat = 56
    /// The bottom inset a list under the button keeps: the button's md lift
    /// and its height, plus sm of air between the last row and the button.
    static let contentInset: CGFloat = size + BBTheme.Spacing.md + BBTheme.Spacing.sm

    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(BBTheme.Colors.onPrimary)
                .frame(width: Self.size, height: Self.size)
                .background(BBTheme.Colors.primary)
                .clipShape(Circle())
                .bbShadow(BBTheme.Shadow.button)
        }
        .buttonStyle(BBScaleButtonStyle())
        .accessibilityLabel("action.add".l)
    }
}
