import SwiftUI

/// The readable column's width: the system's readable width at the default
/// text size.
private let readableColumnWidth: CGFloat = 672

extension View {
    /// The readable column: at most 672 pt wide with its side padding, centred,
    /// so a line of text and a row stay a readable length on iPad and in phone
    /// landscape. Narrower than that (a phone in portrait) it changes nothing,
    /// so the size classes need no check. Goes on a scroll view's CONTENT,
    /// outside the content's own side padding: the scroll gesture, the
    /// indicator and the background keep the full width.
    func bbReadableColumn() -> some View {
        frame(maxWidth: readableColumnWidth).frame(maxWidth: .infinity)
    }

    /// The same column for a `List` or `Form`, whose rows draw themselves the
    /// full width: the content margin takes up what the column leaves on each
    /// side, so the rows stand in it while the list's background and scroll
    /// indicator stay full-bleed.
    func bbReadableList() -> some View {
        modifier(ReadableListColumn())
    }
}

private struct ReadableListColumn: ViewModifier {
    @State private var width: CGFloat = 0

    func body(content: Content) -> some View {
        // Read beside the list, not by wrapping it in a GeometryReader, so the
        // list stays the navigation's scroll view and its large title collapses.
        content
            .contentMargins(.horizontal, sideMargin, for: .scrollContent)
            .onGeometryChange(for: CGFloat.self, of: \.size.width) { width = $0 }
    }

    /// A set margin replaces the grouped list's own side inset, so a 0 would
    /// put a phone's rows against the screen edge. Where the column leaves no
    /// more than that inset (at most 20 pt), `nil` keeps the system's. One
    /// modifier for both keeps the list's identity, and its scroll position,
    /// through a rotation.
    private var sideMargin: CGFloat? {
        let side = (width - readableColumnWidth) / 2
        return side > BBTheme.Spacing.lg ? side : nil
    }
}
