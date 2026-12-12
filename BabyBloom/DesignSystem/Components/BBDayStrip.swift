import SwiftUI

/// One date's clock, 00:00 to 24:00 from leading to trailing, with its sleep:
/// a night's pieces the full height, every other piece half of it. The height
/// tells a nap from the night, not a colour; a night waking is the track
/// showing between two pieces. Decoration for VoiceOver: the row's value
/// carries the day.
struct BBDayStrip: View {
    let segments: [SleepDayFeed.Segment]
    /// 06:00, 12:00 and 18:00 as fractions of the date, which a
    /// daylight-saving date moves off the quarters.
    var ticks: [Double] = [0.25, 0.5, 0.75]

    static let height: CGFloat = 20
    static let napHeight: CGFloat = 10
    /// A piece or a gap narrower than this is drawn this wide, so a
    /// five-minute waking still shows.
    static let minimum: CGFloat = 2

    /// A piece as drawn, in points from the leading edge.
    struct Bar: Equatable {
        var x: CGFloat
        var width: CGFloat
        var isNight: Bool
    }

    var body: some View {
        Canvas { context, size in
            let track = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 4)
            context.fill(track, with: .color(BBTheme.Colors.primary.opacity(0.08)))
            for tick in ticks {
                // Whole points, so a tick stays one crisp line.
                let x = (size.width * tick).rounded()
                context.fill(Path(CGRect(x: x, y: 0, width: 1, height: size.height)),
                             with: .color(BBTheme.Colors.textSecondary.opacity(0.25)))
            }
            for bar in Self.bars(segments, width: size.width) {
                let height = bar.isNight ? size.height : Self.napHeight
                let rect = CGRect(x: bar.x, y: (size.height - height) / 2, width: bar.width, height: height)
                context.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(BBTheme.Colors.primary))
            }
        }
        .frame(height: Self.height)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }

    /// The pieces in points: those of one kind that touch or overlap as one
    /// bar, each bar and each gap between two of one kind at least `minimum`
    /// wide, all inside the track.
    static func bars(_ segments: [SleepDayFeed.Segment], width: CGFloat) -> [Bar] {
        guard width > minimum else { return [] }
        var bars: [Bar] = []
        // A night and a nap may overlap (a nap logged inside a night); each
        // kind is laid out alone so neither moves the other.
        for isNight in [true, false] {
            var laid: [Bar] = []
            let kind: [SleepDayFeed.Segment] = segments.filter { $0.isNight == isNight }
            for segment in kind.sorted(by: { $0.start < $1.start }) {
                var x: CGFloat = CGFloat(segment.start) * width
                var end: CGFloat = CGFloat(segment.end) * width
                if let last = laid.last {
                    let lastEnd = last.x + last.width
                    if x <= lastEnd {
                        laid[laid.count - 1].width = max(lastEnd, end) - last.x
                        continue
                    }
                    // A short waking is widened by starting the next piece later.
                    if x - lastEnd < minimum { x = lastEnd + minimum }
                }
                end = max(end, x + minimum)
                if end > width {
                    x = max(0, x - (end - width))
                    end = width
                }
                // Pulled back from the trailing edge onto the bar before: one bar.
                if let last = laid.last, x < last.x + last.width + minimum {
                    laid[laid.count - 1].width = end - last.x
                    continue
                }
                laid.append(Bar(x: x, width: end - x, isNight: isNight))
            }
            bars += laid
        }
        return bars
    }
}
