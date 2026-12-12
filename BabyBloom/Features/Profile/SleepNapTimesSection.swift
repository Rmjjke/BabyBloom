import SwiftUI

/// The parent's nap times on the schedule screen: a row per nap edge, free
/// (the plan's value and Set) or fixed (a 5-minute field and Clear), the
/// time to free when no plan fits, and Clear All Times.
///
/// VoiceOver reads a row as one element: its label, its value and its
/// button as an action, a fixed time adjusted in 5-minute steps. The visible
/// controls are hidden from it but keep their ids for UI tests. Under Keypad
/// a double tap on a fixed row starts the typed entry, and the row's value is
/// the field's preview while it runs.
struct SleepNapTimesSection: View {
    typealias Row = SleepNapTimesContent.Row

    let content: SleepNapTimesContent
    let focus: AccessibilityFocusState<Int?>.Binding
    let onSet: (Int) -> Void
    let onFix: (Int, Int) -> Void
    let onClear: (Int) -> Void
    let onClearAll: () -> Void
    let onFreeNamed: () -> Void
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @TimeEntryChoice private var entry
    /// Per nap edge (the row's point).
    @State private var starts: [Int: Int] = [:]
    @State private var previews: [Int: String] = [:]
    @State private var reasons: [Int: String] = [:]

    var body: some View {
        Section {
            ForEach(content.rows) { row in
                rowView(row)
            }
            if let noFit = content.noFit {
                noFitRow(noFit)
            }
            if content.showsClearAll {
                // Alone in its row, so the whole row is the button: borderless,
                // a tap beside the words did nothing.
                Button(action: onClearAll) {
                    BBActionLabel("schedule.mine.clear_all".l)
                }
                .accessibilityIdentifier("schedule.mine.clear_all")
            }
        } header: {
            Text("schedule.mine.title".l)
                .accessibilityIdentifier("schedule.mine")
        } footer: {
            VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
                ForEach(content.footer, id: \.self) { line in
                    SleepScheduleFooter(line)
                }
            }
        }
    }

    // MARK: Rows

    private func rowView(_ row: Row) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            line(row)
            if let reason = reasons[row.point], row.isFixed {
                BBTypedTimeReason(text: reason, identifier: row.identifier + ".field")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(row.identifier)
    }

    private func line(_ row: Row) -> some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                stacked(row)
            } else {
                // One field while it fits: a fixed row's is a UIDatePicker.
                BBFirstFit {
                    HStack(spacing: BBTheme.Spacing.sm) {
                        title(row)
                        controls(row).fixedSize()
                    }
                } otherwise: {
                    stacked(row)
                }
                // A fixed row may miss the width and a free one fit: a miss
                // is kept, so each kind measures afresh.
                .id(row.isFixed)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }

    private func stacked(_ row: Row) -> some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
            title(row).fixedSize(horizontal: false, vertical: true)
            controls(row).fixedSize()
        }
    }

    /// The element VoiceOver reads for the whole row.
    private func title(_ row: Row) -> some View {
        Text(row.label)
            .font(Self.textFont)
            .foregroundStyle(BBTheme.Colors.textPrimary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel(row.label)
            .accessibilityValue(previews[row.point] ?? row.shown.spoken)
            .modifier(StartsEntry(on: entry == .keypad && row.isFixed) { starts[row.point, default: 0] += 1 })
            .accessibilityActions { actions(row) }
            .modifier(Adjustable(row: row, onFix: onFix))
            .accessibilityFocused(focus, equals: row.point)
    }

    @ViewBuilder
    private func actions(_ row: Row) -> some View {
        switch row.value {
        case .free:
            if row.canSet {
                Button("schedule.mine.set".l) { onSet(row.point) }
            }
        case .fixed:
            Button("schedule.mine.clear".l) { onClear(row.point) }
        }
    }

    @ViewBuilder
    private func controls(_ row: Row) -> some View {
        HStack(spacing: BBTheme.Spacing.sm) {
            switch row.value {
            case .free:
                Text(row.shown.shown)
                    .font(Self.textFont.monospacedDigit())
                    .foregroundStyle(BBTheme.Colors.textSecondary)
                    .accessibilityHidden(true)
                if row.canSet {
                    button("schedule.mine.set".l, identifier: row.identifier + ".set") { onSet(row.point) }
                }
            case .fixed(let minutes, let range):
                if entry == .keypad {
                    BBTypedTimeField(
                        target: .minutes(value: minutes, range: { range }, step: SleepScheduleSolver.grid) {
                            onFix(row.point, $0)
                        },
                        identifier: row.identifier + ".field", label: row.label, start: starts[row.point] ?? 0,
                        onPreview: { previews[row.point] = $0 }, onReason: { reasons[row.point] = $0 })
                    .accessibilityHidden(true)
                } else {
                    BBNapTimeField(minutes: minutes, range: range, identifier: row.identifier + ".field") {
                        onFix(row.point, $0)
                    }
                    .accessibilityHidden(true)
                }
                button("schedule.mine.clear".l, identifier: row.identifier + ".clear") { onClear(row.point) }
            }
        }
    }

    private func button(_ title: String, identifier: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            BBActionLabel(title)
        }
        // Without it, a List row with several buttons takes every tap.
        .buttonStyle(.borderless)
        .accessibilityHidden(true)
        .accessibilityIdentifier(identifier)
    }

    private func noFitRow(_ noFit: SleepNapTimesContent.NoFit) -> some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
            Text("schedule.mine.no_fit".l)
                .font(Self.textFont)
                .foregroundStyle(BBTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("schedule.mine.no_fit")
            Button(action: onFreeNamed) {
                BBActionLabel(noFit.button)
            }
            .buttonStyle(.borderless)
            .accessibilityIdentifier("schedule.mine.no_fit.action")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private static var textFont: Font {
        BBTheme.Typography.scaled(17, relativeTo: .body, weight: .regular, design: .rounded)
    }
}

/// Under Keypad a fixed row's double tap starts the typed entry its hidden
/// field runs; the hint says how a time is typed.
private struct StartsEntry: ViewModifier {
    let on: Bool
    let action: () -> Void

    func body(content: Content) -> some View {
        if on {
            content
                .accessibilityAction(.default, action)
                .accessibilityHint("settings.time_entry.keypad_line".l)
        } else {
            content
        }
    }
}

/// A fixed time moves by a step of the field, inside its range; a free one
/// has nothing to adjust.
private struct Adjustable: ViewModifier {
    let row: SleepNapTimesContent.Row
    let onFix: (Int, Int) -> Void

    func body(content: Content) -> some View {
        if case .fixed(let minutes, let range) = row.value {
            content.accessibilityAdjustableAction { direction in
                let step = SleepScheduleSolver.grid
                switch direction {
                case .increment: if minutes + step <= range.upperBound { onFix(row.point, minutes + step) }
                case .decrement: if minutes - step >= range.lowerBound { onFix(row.point, minutes - step) }
                @unknown default: break
                }
            }
        } else {
            content
        }
    }
}
