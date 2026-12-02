import Foundation

/// Home's next-feeding line: the forecast's time while it is ahead, then the
/// feeding it counts from, stated as a fact. It has no forecast of its own:
/// it reads `FeedingRhythm.forecast`, as the widget does.
enum FeedingLine: Equatable, Sendable {
    /// The forecast's time, still ahead.
    case next(Date)
    /// The start of the newest feeding, once the forecast's time has passed.
    case last(Date)

    /// Past this the newest feeding says nothing about now.
    static let shownFor: TimeInterval = 12 * 3600

    /// nil with no forecast (nothing logged, or from 12 months), and once the
    /// newest feeding began more than 12 hours ago.
    static func read(_ forecast: FeedingRhythm.Forecast?, now: Date) -> FeedingLine? {
        guard let forecast, now.timeIntervalSince(forecast.last) <= shownFor else { return nil }
        // The change follows the forecast's own time, before any rounding.
        return now < forecast.next ? .next(forecast.next) : .last(forecast.last)
    }
}
