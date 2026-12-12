import Foundation
import os
import SwiftData

/// The fits read in this process, kept in memory only: a fit is a value of
/// the day, never stored. The key names everything a fit is read from, so a
/// changed key is the one way a fit is read again.
final class SleepFitCache: @unchecked Sendable {
    static let shared = SleepFitCache()

    struct Key: Hashable, Sendable {
        var baby: UUID
        /// The day's start: a `Date`, so the time zone is part of it.
        var day: Date
        var terms: SleepBabyTerms
        /// The pieces the fit reads, by id, start, stored end and type.
        var fingerprint: Int
    }

    /// A reading for a past moment of the day (a sleep's type, the
    /// questions) has a key of its own; a few entries keep the present one.
    static let capacity = 4

    private let lock = NSLock()
    /// Guarded by `lock`; the newest last.
    private var entries: [(key: Key, fit: SleepFit?)] = []

    /// The fit for `key`, read with `read` only when no entry has it.
    func fit(for key: Key, read: () -> SleepFit?) -> SleepFit? {
        let hit: SleepFit?? = lock.withLock {
            guard let index = entries.firstIndex(where: { $0.key == key }) else { return nil }
            let entry = entries.remove(at: index)
            entries.append(entry)
            return .some(entry.fit)
        }
        if let hit { return hit }
        // Read outside the lock: two readers at once read the same value.
        let fit = read()
        lock.withLock {
            entries.removeAll { $0.key == key }
            entries.append((key, fit))
            if entries.count > Self.capacity { entries.removeFirst(entries.count - Self.capacity) }
        }
        return fit
    }

    func reset() {
        lock.withLock { entries.removeAll() }
    }
}

/// The one way a reader takes the fit: the day's reading and the reminders
/// screen read it alike, through the same cache.
enum SleepFitSource {
    private static let log = Logger(subsystem: "com.nenita.app", category: "SleepPlan")

    /// nil in the table's mode, while the parent has a nap time fixed (the
    /// fit pauses), and with no full day in the window.
    /// - Parameters:
    ///   - recent: the sleeps the caller already fetched from `since` on,
    ///     running ones included; the rest of the window is fetched here.
    ///   - ignored: a sleep read as if it were not logged.
    static func fit(mode: SleepPlanMode, in context: ModelContext, baby: Baby,
                    recent: (entries: [SleepEntry], since: Date)? = nil, ignoring ignored: UUID? = nil,
                    now: Date, calendar: Calendar) -> SleepFit? {
        guard mode == .fitted, !baby.sleepSchedule.hasFixedTimes else { return nil }
        let start = SleepHistory.fetchStart(now: now, calendar: calendar)
        var entries: [SleepEntry]
        if let recent {
            let since = recent.since
            let older = FetchDescriptor<SleepEntry>(predicate: #Predicate { $0.startTime >= start && $0.startTime < since })
            // A running sleep from before `since` is in both.
            let known = Set(recent.entries.map(\.id))
            entries = recent.entries + ((try? context.fetch(older)) ?? []).filter { !known.contains($0.id) }
        } else {
            let window = FetchDescriptor<SleepEntry>(predicate: #Predicate { $0.startTime >= start || $0.endTime == nil })
            entries = (try? context.fetch(window)) ?? []
        }
        let today = calendar.startOfDay(for: now)
        // Yesterday's night can begin after midnight; nothing later than
        // today's noon belongs to a day before today.
        let edge = min(calendar.date(byAdding: .hour, value: 12, to: today) ?? now, now)
        let pieces = entries.filter { $0.id != ignored && $0.startTime < edge }.map(SleepPiece.init)
            .sorted { ($0.start, $0.id.uuidString) < ($1.start, $1.id.uuidString) }
        var hasher = Hasher()
        for piece in pieces {
            hasher.combine(piece.id)
            hasher.combine(piece.start)
            hasher.combine(piece.end)
            hasher.combine(piece.type)
        }
        let terms = baby.sleepTerms
        let key = SleepFitCache.Key(baby: baby.id, day: today, terms: terms, fingerprint: hasher.finalize())
        return SleepFitCache.shared.fit(for: key) {
            let clock = ContinuousClock.now
            let fit = SleepFit.read(SleepHistory.window(pieces, baby: terms, now: now, calendar: calendar))
            let ms = Int(((ContinuousClock.now - clock) / .milliseconds(1)).rounded())
            // Figures only: nothing that names the baby.
            log.info("fit read: \(fit?.fullDays ?? 0, privacy: .public) full days, \(pieces.count, privacy: .public) pieces, \(ms, privacy: .public) ms")
            return fit
        }
    }
}
