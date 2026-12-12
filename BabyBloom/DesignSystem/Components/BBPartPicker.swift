import SwiftUI
import UIKit

/// A choice the part picker offers: its word, and the id its segment or menu
/// item carries.
protocol BBPickerPart: Hashable {
    var word: String { get }
    var identifier: String { get }
}

/// The parts of one screen, in two forms chosen by measuring the words, never
/// by a list of languages or text sizes: equal segments on a track while the
/// widest word fits one segment, else a menu on the same track. Unlike the
/// history filter it scales with the text size.
struct BBPartPicker<Part: BBPickerPart>: View {
    let parts: [Part]
    @Binding var selected: Part
    var identifier = "rhythm.picker"

    @State private var column: CGFloat = 0

    /// The track's padding and the segments' spacing: ((column − 12) ÷ 3) is a
    /// segment for three parts.
    private static var trackPadding: CGFloat { 4 }
    private static var segmentSpacing: CGFloat { 2 }
    /// A word keeps 4 pt at each side inside its segment.
    private static var wordInset: CGFloat { 8 }

    /// Whether the segments hold the widest word: no wider than one segment
    /// less its insets.
    static func usesSegments(widestWord: CGFloat, column: CGFloat, count: Int = 3) -> Bool {
        let count = CGFloat(max(count, 1))
        let segment = (column - 2 * trackPadding - (count - 1) * segmentSpacing) / count
        return widestWord <= segment - wordInset
    }

    /// The word's width on one line, set as the chosen segment sets it: 13
    /// semibold rounded relative to `.footnote`, at the text size in use.
    /// `category` is the test seam; the app reads the device, as its fonts do.
    static func wordWidth(_ word: String, category: UIContentSizeCategory? = nil) -> CGFloat {
        let size = BBTheme.Typography.scaledPointSize(13, relativeTo: .footnote, for: category)
        var font = UIFont.systemFont(ofSize: size, weight: .semibold)
        if let rounded = font.fontDescriptor.withDesign(.rounded) { font = UIFont(descriptor: rounded, size: size) }
        return ceil((word as NSString).size(withAttributes: [.font: font]).width)
    }

    private var fitsSegments: Bool {
        let widest = parts.map { Self.wordWidth($0.word) }.max() ?? 0
        // Before the column is known, the segments: the common case, redrawn
        // at once when the width arrives.
        return column == 0 || Self.usesSegments(widestWord: widest, column: column, count: parts.count)
    }

    var body: some View {
        Group {
            if fitsSegments { segments } else { menu }
        }
        .frame(maxWidth: .infinity)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { column = $0 }
        // A container's id would otherwise replace each segment's own.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(identifier)
    }

    private var segments: some View {
        HStack(spacing: Self.segmentSpacing) {
            ForEach(parts, id: \.self) { part in
                let chosen = part == selected
                Button { selected = part } label: {
                    Text(part.word)
                        .font(BBTheme.Typography.scaled(13, relativeTo: .footnote,
                                                        weight: chosen ? .semibold : .medium))
                        .foregroundStyle(chosen ? BBTheme.Colors.onPrimary : BBTheme.Colors.textSecondary)
                        .lineLimit(1)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background {
                            if chosen { RoundedRectangle(cornerRadius: 10).fill(BBTheme.Colors.primary) }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chosen ? .isSelected : [])
                .accessibilityIdentifier(part.identifier)
            }
        }
        .padding(Self.trackPadding)
        .background(BBTheme.Colors.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }

    private var menu: some View {
        Menu {
            Picker(selection: $selected) {
                ForEach(parts, id: \.self) { part in
                    Text(part.word).tag(part).accessibilityIdentifier(part.identifier)
                }
            } label: {
                EmptyView()
            }
            .pickerStyle(.inline)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: BBTheme.Spacing.sm) {
                Text(selected.word)
                    .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .semibold))
                    .foregroundStyle(BBTheme.Colors.primary)
                    .multilineTextAlignment(.leading)
                    .wordFitTypesetting()
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(BBTheme.Colors.primary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, BBTheme.Spacing.md)
            .padding(.vertical, BBTheme.Spacing.sm)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(BBTheme.Colors.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier(selected.identifier)
    }
}
