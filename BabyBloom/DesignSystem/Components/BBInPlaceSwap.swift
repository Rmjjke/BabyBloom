import SwiftUI

/// Content replaced in place: the old one fades out, then the new one fades
/// in, never both at once. Two texts drawn over each other for a quarter of a
/// second read as a double exposure. With Reduce Motion the swap is at once.
struct BBInPlaceSwap<Value: Equatable, Content: View>: View {
    static var fadeOut: Animation { .easeIn(duration: 0.12) }
    static var fadeIn: Animation { .easeOut(duration: 0.12) }

    let value: Value
    @ViewBuilder let content: (Value) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Value
    /// The latest value: a change that lands during the fade-out is the one
    /// that fades in.
    @State private var pending: Value
    @State private var visible = true

    init(value: Value, @ViewBuilder content: @escaping (Value) -> Content) {
        self.value = value
        self.content = content
        _shown = State(initialValue: value)
        _pending = State(initialValue: value)
    }

    var body: some View {
        content(shown)
            .opacity(visible ? 1 : 0)
            .onChange(of: value) { _, new in
                pending = new
                guard !reduceMotion else {
                    swap()
                    return
                }
                withAnimation(Self.fadeOut) { visible = false } completion: {
                    swap()
                    withAnimation(Self.fadeIn) { visible = true }
                }
            }
    }

    /// Without animation: an enclosing `.animation` would cross-fade the texts.
    private func swap() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { shown = pending }
    }
}
