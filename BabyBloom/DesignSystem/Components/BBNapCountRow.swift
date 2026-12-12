import SwiftUI

/// The nap count: Auto's number or the parent's, two buttons that change it,
/// and the way back to Auto. The buttons stay level with the title, so a long
/// value that wraps does not move them.
struct BBNapCountRow: View {
    /// What the row shows and reads.
    struct Content: Equatable {
        let value: String
        let isAuto: Bool
        let canDecrease: Bool
        let canIncrease: Bool
        var note: SpokenText?
        /// Off while nap times are fixed: they need the parent's count.
        var canGoBackToAuto = true

        var source: String { (isAuto ? "schedule.naps_auto" : "schedule.naps_by_hand").l }
    }

    let content: Content
    let valueFocus: AccessibilityFocusState<Bool>.Binding
    let onDecrease: () -> Void
    let onIncrease: () -> Void
    let onAuto: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
            if dynamicTypeSize.isAccessibilitySize {
                value
                buttons
            } else {
                HStack(alignment: .top, spacing: 0) {
                    value
                    Spacer(minLength: BBTheme.Spacing.sm)
                    buttons
                }
            }
            source
            if let note = content.note {
                Text(note.shown)
                    .font(Self.textFont)
                    .foregroundStyle(BBTheme.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(note.spoken)
                    .accessibilityIdentifier("schedule.naps.note")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var value: some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
            Text("schedule.naps".l)
                .font(BBTheme.Typography.scaled(17, relativeTo: .body, weight: .regular, design: .rounded))
            BBTheme.Typography.metricSmall(content.value)
        }
        .foregroundStyle(BBTheme.Colors.textPrimary)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(["schedule.naps".l, content.value, content.source].joined(separator: ", "))
        .accessibilityFocused(valueFocus)
        .accessibilityIdentifier("schedule.naps.value")
    }

    private var buttons: some View {
        HStack(spacing: BBTheme.Spacing.sm) {
            step("minus.circle", label: "schedule.a11y_naps_decrease".l, isOn: content.canDecrease,
                 identifier: "schedule.naps.decrease", action: onDecrease)
            step("plus.circle", label: "schedule.a11y_naps_increase".l, isOn: content.canIncrease,
                 identifier: "schedule.naps.increase", action: onIncrease)
        }
    }

    private func step(_ symbol: String, label: String, isOn: Bool, identifier: String,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(BBTheme.Colors.primary)
                .opacity(isOn ? 1 : 0.4)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        // Without it, a List row with several buttons takes every tap.
        .buttonStyle(.borderless)
        .disabled(!isOn)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    /// Auto's line alone, or the parent's with the way back.
    @ViewBuilder
    private var source: some View {
        if content.isAuto || !content.canGoBackToAuto {
            sourceText
        } else if dynamicTypeSize.isAccessibilitySize {
            sourceStacked
        } else {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 0) {
                    sourceText
                    Spacer(minLength: BBTheme.Spacing.sm)
                    back
                }
                sourceStacked
            }
        }
    }

    private var sourceStacked: some View {
        VStack(alignment: .leading, spacing: 0) {
            sourceText.fixedSize(horizontal: false, vertical: true)
            back
        }
    }

    /// Read with the value.
    private var sourceText: some View {
        Text(content.source)
            .font(Self.textFont)
            .foregroundStyle(BBTheme.Colors.textSecondary)
            .accessibilityHidden(true)
    }

    private var back: some View {
        Button(action: onAuto) {
            BBActionLabel("schedule.naps_back_to_auto".l)
        }
        .buttonStyle(.borderless)
        .accessibilityIdentifier("schedule.naps.auto")
    }

    private static var textFont: Font {
        BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded)
    }
}
