import SwiftUI

extension View {
    /// The readable column: at most 672 pt wide with its side padding, centred,
    /// so a line of text and a row stay a readable length on iPad and in phone
    /// landscape. A phone in portrait is narrower and keeps its full width.
    func bbReadableColumn() -> some View {
        frame(maxWidth: 672).frame(maxWidth: .infinity)
    }
}
