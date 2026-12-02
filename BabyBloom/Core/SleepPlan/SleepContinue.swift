import Foundation

/// Which stopped sleep "Continue Timer" can bring back.
enum SleepContinue {
    /// How long after its end a sleep can be continued.
    static let limit: TimeInterval = 2 * 3600

    /// The newest sleep, while none runs and its end is at most `limit` ago.
    /// Continued, a sleep runs on to now, so none may start or end after it.
    static func candidate(among pieces: [SleepPiece], now: Date) -> SleepPiece? {
        guard !pieces.contains(where: \.isRunning),
              let last = pieces.max(by: {
                  ($0.resolvedEnd(now: now), $0.start) < ($1.resolvedEnd(now: now), $1.start)
              }),
              let end = last.end, end <= now, now.timeIntervalSince(end) <= limit,
              !pieces.contains(where: { $0.start > last.start }) else { return nil }
        return last
    }
}
