import SwiftUI

/// A wake window as zones on a time bar: one segment per zone, the time
/// already lived filled, a tick at now. No labels and no gesture: the text
/// above names the zone. Decoration for VoiceOver: the caller gives the
/// element its label and value.
struct BBEnergyBar: View {
    /// Each zone's minutes, in time order.
    let zones: [Int]
    /// Minutes from the window's start to now.
    let lived: Int

    static let height: CGFloat = 20
    static let trackHeight: CGFloat = 12
    static let gap: CGFloat = BBTheme.Spacing.xs
    /// A zone narrower than this is drawn this wide, so a short one still shows.
    static let minimum: CGFloat = 16

    var body: some View {
        Canvas { context, size in
            let frames = Self.frames(zones, width: size.width)
            let top = (size.height - Self.trackHeight) / 2
            for frame in frames {
                let rect = CGRect(x: frame.lowerBound, y: top, width: frame.upperBound - frame.lowerBound,
                                  height: Self.trackHeight)
                let segment = Path(roundedRect: rect, cornerRadius: 4)
                let filled = Self.x(lived, zones: zones, frames: frames) - rect.minX
                if filled > 0 {
                    context.drawLayer { layer in
                        layer.clip(to: segment)
                        layer.fill(Path(CGRect(x: rect.minX, y: rect.minY, width: filled, height: rect.height)),
                                   with: .color(BBTheme.Colors.primary))
                    }
                }
                // Inside the segment, as the strip's uncounted segments.
                context.stroke(Path(roundedRect: rect.insetBy(dx: 0.75, dy: 0.75), cornerRadius: 3.25),
                               with: .color(BBTheme.Colors.primary), lineWidth: 1.5)
            }
            if !frames.isEmpty {
                let x = Self.x(lived, zones: zones, frames: frames)
                let tick = CGRect(x: min(max(x - 1, 0), size.width - 2), y: 0, width: 2, height: size.height)
                context.fill(Path(roundedRect: tick, cornerRadius: 1), with: .color(BBTheme.Colors.textPrimary))
            }
        }
        .frame(height: Self.height)
        .frame(maxWidth: .infinity)
    }

    /// Each zone's span in points: proportional to its minutes over the width
    /// less the gaps, none under `minimum` while the width allows it.
    static func frames(_ zones: [Int], width: CGFloat) -> [ClosedRange<CGFloat>] {
        guard !zones.isEmpty else { return [] }
        let available = max(0, width - gap * CGFloat(zones.count - 1))
        let total = zones.reduce(0) { $0 + max(0, $1) }
        var widths: [CGFloat] = zones.map { total > 0 ? available * CGFloat(max(0, $0)) / CGFloat(total)
                                                     : available / CGFloat(zones.count) }
        if minimum * CGFloat(zones.count) <= available {
            // The short zones take the minimum; the rest share what is left
            // by their minutes, until no share falls under it.
            var held = Set<Int>()
            while let short = widths.indices.first(where: { !held.contains($0) && widths[$0] < minimum }) {
                held.insert(short)
                let free = widths.indices.filter { !held.contains($0) }
                let left = available - minimum * CGFloat(held.count)
                let minutes = free.reduce(0) { $0 + max(0, zones[$1]) }
                for index in widths.indices {
                    widths[index] = held.contains(index) ? minimum
                        : minutes > 0 ? left * CGFloat(max(0, zones[index])) / CGFloat(minutes) : left / CGFloat(free.count)
                }
            }
        }
        var x: CGFloat = 0
        return widths.map { width in
            defer { x += width + gap }
            return x...(x + width)
        }
    }

    /// Now's x: the lived minutes mapped through the zone they fall in, so a
    /// zone drawn at its minimum still fills at its own pace.
    static func x(_ lived: Int, zones: [Int], frames: [ClosedRange<CGFloat>]) -> CGFloat {
        guard let last = frames.last else { return 0 }
        var start = 0
        for (zone, frame) in zip(zones, frames) {
            let minutes = max(0, zone)
            if lived < start + minutes {
                let share = CGFloat(max(0, lived - start)) / CGFloat(minutes)
                return frame.lowerBound + share * (frame.upperBound - frame.lowerBound)
            }
            start += minutes
        }
        return last.upperBound
    }
}
