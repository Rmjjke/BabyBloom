import Foundation
import SwiftData

/// The Rhythm screen's Days: every date from today back to the first sleep
/// record, at most the window's dates, newest first, each with its figure, its
/// 00–24 strip and what VoiceOver reads. Pure: records in, rows out, nothing
/// stored; one reading of the history for the whole feed, never one per row.
enum SleepDayFeed {
    /// The dates a Premium parent reads; the free window is `HistoryWindow.freeDays`.
    static let premiumDays = 120

    /// The entitlement as the feed reads it.
    enum Access: Equatable, Sendable {
        case free
        /// Not known yet: the free window's dates, and nothing locked.
        case unknown
        case premium

        init(rhythmPremium: Bool?) {
            switch rhythmPremium {
            case true?: self = .premium
            case false?: self = .free
            case nil: self = .unknown
            }
        }

        var days: Int { self == .premium ? SleepDayFeed.premiumDays : HistoryWindow.freeDays }
    }

    /// A stretch of sleep on a date's own clock, as fractions of that date's
    /// real length (23 or 25 hours the day the clocks change).
    struct Segment: Equatable, Sendable {
        var start: Double
        var end: Double
        /// A piece of a joined night: drawn full height; every other piece is a nap.
        var isNight: Bool
    }

    enum Kind: Equatable, Sendable {
        /// A full day with its figure, the same day Day rhythm and Trends read.
        case full(DayRhythm.Day)
        /// Some sleep on the date, not logged in full.
        case partial
        /// Today is never full.
        case today
        /// No sleep on the date's clock at all.
        case none
    }

    struct Row: Equatable, Sendable, Identifiable {
        /// Midnight of the date.
        var date: Date
        var kind: Kind
        /// Minutes asleep on the date's clock: what the strip shows, overlaps once.
        var loggedMinutes: Int
        /// The wakings of the nights filed on the date.
        var wakings: Int
        var segments: [Segment]
        /// Where 06:00, 12:00 and 18:00 fall on the date: a quarter, a half
        /// and three quarters, except on a daylight-saving date.
        var ticks: [Double] = [0.25, 0.5, 0.75]

        var id: Date { date }
    }

    enum Footer: Equatable, Sendable {
        /// Free, with records before the window: the locked history row.
        case locked
        /// Premium, with records before the 120th date: the list's end line.
        case end
    }

    struct Reading: Equatable, Sendable {
        var rows: [Row]
        var footer: Footer?
    }

    /// Today back to the first record's date, at most `access.days` dates,
    /// newest first; none without a record.
    static func dates(firstRecord: Date?, access: Access, now: Date, calendar: Calendar) -> [Date] {
        guard let firstRecord else { return [] }
        let today = calendar.startOfDay(for: now)
        let first = calendar.startOfDay(for: firstRecord)
        var dates: [Date] = []
        var date = today
        while dates.count < access.days, date >= first {
            dates.append(date)
            guard let previous = DayRhythm.date(-1, after: date, calendar: calendar) else { break }
            date = previous
        }
        return dates
    }

    /// The earliest sleep start the feed reads: the night that began the
    /// evening before its oldest possible date belongs to that date.
    static func fetchStart(access: Access, now: Date, calendar: Calendar) -> Date {
        let today = calendar.startOfDay(for: now)
        let oldest = DayRhythm.date(-(access.days - 1), after: today, calendar: calendar) ?? today
        return oldest.addingTimeInterval(-SleepDays.lookBack)
    }

    /// - Parameter firstRecord: the earliest sleep start in the store.
    static func read(_ pieces: [SleepPiece], firstRecord: Date?, baby: SleepBabyTerms, access: Access,
                     now: Date, calendar: Calendar) -> Reading {
        let dates = dates(firstRecord: firstRecord, access: access, now: now, calendar: calendar)
        guard let today = dates.first, let oldest = dates.last, let firstRecord else {
            return Reading(rows: [], footer: nil)
        }
        // Bounded by the dates shown, whatever the store holds.
        let start = oldest.addingTimeInterval(-SleepDays.lookBack)
        let held = SleepToday.hold(pieces.filter { $0.start >= start || $0.isRunning }, at: now)
        let history = SleepFullDay.days(held, from: oldest, through: today, baby: baby, now: now, calendar: calendar)

        // A night across midnight is filed on its morning's date, so which
        // piece is a night is known only once every date is read. A piece in
        // no date read (this evening's night, filed on tomorrow) goes by its type.
        var nightIDs = Set<UUID>(), napIDs = Set<UUID>()
        for date in history {
            for night in date.day.nights { nightIDs.formUnion(night.pieces.map(\.id)) }
            napIDs.formUnion(date.day.naps.map(\.id))
        }
        func isNight(_ piece: SleepPiece) -> Bool {
            nightIDs.contains(piece.id) || (!napIDs.contains(piece.id) && piece.type == .night)
        }
        let byDate = Dictionary(history.map { ($0.day.date, $0) }, uniquingKeysWith: { first, _ in first })
        let sleeps = held.map { (start: $0.start, end: $0.resolvedEnd(now: now), isNight: isNight($0)) }
            .filter { $0.end > $0.start }
            .sorted { $0.start < $1.start }

        let rows = dates.map { date -> Row in
            let next = DayRhythm.date(1, after: date, calendar: calendar) ?? date.addingTimeInterval(86_400)
            let length = next.timeIntervalSince(date)
            var segments: [Segment] = []
            var asleep: TimeInterval = 0, reach = date
            for sleep in sleeps where sleep.start < next && sleep.end > date {
                let from = max(sleep.start, date), to = min(sleep.end, next)
                segments.append(Segment(start: from.timeIntervalSince(date) / length,
                                        end: to.timeIntervalSince(date) / length, isNight: sleep.isNight))
                // Sorted by start, so what overlaps is counted once.
                asleep += max(0, to.timeIntervalSince(max(from, reach)))
                reach = max(reach, to)
            }
            let read = byDate[date]
            let kind: Kind
            if date == today {
                kind = .today
            } else if let read, read.isFull {
                kind = .full(DayRhythm.Day(read, calendar: calendar))
            } else {
                kind = segments.isEmpty ? .none : .partial
            }
            let ticks = [6, 12, 18].compactMap { calendar.date(bySettingHour: $0, minute: 0, second: 0, of: date) }
                .map { $0.timeIntervalSince(date) / length }
            return Row(date: date, kind: kind, loggedMinutes: DurationText.wholeMinutes(asleep),
                       wakings: read?.day.nights.reduce(0) { $0 + $1.wakings } ?? 0, segments: segments,
                       ticks: ticks)
        }

        let older = firstRecord < oldest
        let footer: Footer? = switch access {
        case .free: older ? .locked : nil
        case .premium: older ? .end : nil
        case .unknown: nil
        }
        return Reading(rows: rows, footer: footer)
    }

    /// Two fetches from the store, then the pure reading: the first record,
    /// and the records from `fetchStart` on.
    static func read(in context: ModelContext, baby: Baby, access: Access, now: Date,
                     calendar: Calendar) -> Reading {
        var first = FetchDescriptor<SleepEntry>(predicate: #Predicate { $0.startTime < now },
                                                sortBy: [SortDescriptor(\.startTime)])
        first.fetchLimit = 1
        let firstRecord = (try? context.fetch(first))?.first?.startTime
        let start = fetchStart(access: access, now: now, calendar: calendar)
        let descriptor = FetchDescriptor<SleepEntry>(predicate: #Predicate { $0.startTime >= start || $0.endTime == nil })
        let pieces = ((try? context.fetch(descriptor)) ?? []).filter { $0.startTime < now }.map(SleepPiece.init)
        return read(pieces, firstRecord: firstRecord, baby: baby.sleepTerms, access: access, now: now,
                    calendar: calendar)
    }
}
