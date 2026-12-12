import SwiftUI

/// One date of the Day Rhythm calendar: its number and, for a date with a
/// figure, the label's mark on the label's fill. The mark carries the label,
/// so it never rests on the fill alone; no number but the date's stands here.
/// Fixed in size: from AX1 the calendar is a list and this cell is not drawn.
struct BBRhythmDayCell: View {
    enum Look: Equatable {
        case band(DayRhythm.Band)
        /// Not logged in full, or too few days to compare with.
        case plain
        case today
        case later
    }

    let day: Int
    let look: Look

    static let height: CGFloat = 44
    private static let inset: CGFloat = 2
    private static let maxBoxWidth: CGFloat = 56

    var body: some View {
        VStack(spacing: BBTheme.Spacing.xs) {
            Text(verbatim: "\(day)")
                .font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(numberColor)
                .lineLimit(1)
                .fixedSize()
            if case .band(let band) = look {
                Image(systemName: band.mark)
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(band.markColor)
                    .accessibilityHidden(true)
            }
        }
        .padding(.top, 5)
        .frame(maxWidth: Self.maxBoxWidth, maxHeight: .infinity, alignment: .top)
        .background { box }
        .padding(Self.inset)
        .frame(maxWidth: .infinity)
        .frame(height: Self.height)
    }

    @ViewBuilder
    private var box: some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        switch look {
        case .band(let band): shape.fill(band.fill)
        case .today: shape.strokeBorder(BBTheme.Colors.primary, lineWidth: 1.5)
        case .plain, .later: Color.clear
        }
    }

    private var numberColor: Color {
        switch look {
        case .band(.close): BBTheme.Colors.onPrimary
        case .band: BBTheme.Colors.textPrimary
        case .today: BBTheme.Colors.primary
        case .plain, .later: BBTheme.Colors.textSecondary
        }
    }
}

/// A label's fill with its mark: the key's 20 pt swatch, the list form's and
/// the day review's 28 pt one. Hidden from VoiceOver: the words say it.
struct BBRhythmSwatch: View {
    let band: DayRhythm.Band
    var size: CGFloat = 20

    var body: some View {
        RoundedRectangle(cornerRadius: size / 4, style: .continuous)
            .fill(band.fill)
            .frame(width: size, height: size)
            .overlay {
                Image(systemName: band.mark)
                    .font(.system(size: size == 20 ? 8 : 12, weight: .semibold))
                    .foregroundStyle(band.markColor)
            }
            .accessibilityHidden(true)
    }
}

extension View {
    /// Centres a swatch on the first line of the text beside it, in an
    /// `HStack(alignment: .firstTextBaseline)`: the swatch's middle sits half
    /// a cap height above the baseline.
    func bbCentredOnFirstLine(size: CGFloat, relativeTo style: UIFont.TextStyle,
                              weight: UIFont.Weight = .regular) -> some View {
        let points = BBTheme.Typography.scaledPointSize(size, relativeTo: style)
        let capHeight = UIFont.systemFont(ofSize: points, weight: weight).capHeight
        return alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + capHeight / 2 }
    }
}
