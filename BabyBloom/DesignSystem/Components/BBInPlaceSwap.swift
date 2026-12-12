import SwiftUI

/// Content replaced in place: the old one fades out, then the new one fades
/// in, never both at once. Two texts drawn over each other for a quarter of a
/// second read as a double exposure. With Reduce Motion the swap is at once.
///
/// `key` says what counts as a replacement. A change that keeps the key (a
/// countdown's minutes) lands at once, as a label update does: fading the
/// whole card out for it would blink it every few minutes.
struct BBInPlaceSwap<Value: Equatable, Key: Equatable, Content: View>: View {
    static var fadeOut: Animation { .easeIn(duration: 0.12) }
    static var fadeIn: Animation { .easeOut(duration: 0.12) }
    /// The new content's size settles while nothing shows, so what stands
    /// below slides instead of jumping.
    static var resize: Animation { .easeInOut(duration: 0.12) }

    let value: Value
    let key: (Value) -> Key
    @ViewBuilder let content: (Value) -> Content

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown: Value
    /// The latest value: a change that lands during a swap is the one that
    /// fades in.
    @State private var pending: Value
    @State private var visible = true
    @State private var swapping = false

    init(value: Value, key: @escaping (Value) -> Key, @ViewBuilder content: @escaping (Value) -> Content) {
        self.value = value
        self.key = key
        self.content = content
        _shown = State(initialValue: value)
        _pending = State(initialValue: value)
    }

    var body: some View {
        content(shown)
            .opacity(visible ? 1 : 0)
            .onChange(of: value) { _, new in
                pending = new
                // A swap under way already shows `pending` when it ends; a
                // second fade-out would change nothing and end at once.
                guard !swapping else { return }
                advance()
            }
    }

    private func advance() {
        guard pending != shown else { return }
        guard !reduceMotion, key(pending) != key(shown) else {
            showPending()
            return
        }
        swapping = true
        withAnimation(Self.fadeOut) { visible = false } completion: {
            withAnimation(Self.resize) { shown = pending } completion: {
                withAnimation(Self.fadeIn) { visible = true } completion: {
                    swapping = false
                    // A change that came while the new content faded in.
                    advance()
                }
            }
        }
    }

    /// Without animation: an enclosing `.animation` would cross-fade the texts.
    private func showPending() {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) { shown = pending }
    }
}

extension BBInPlaceSwap where Key == Value {
    /// Every change of the value is a replacement.
    init(value: Value, @ViewBuilder content: @escaping (Value) -> Content) {
        self.init(value: value, key: { $0 }, content: content)
    }
}
