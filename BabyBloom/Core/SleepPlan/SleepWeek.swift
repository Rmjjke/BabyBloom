import Foundation
import SwiftData

/// The week the shift hints read: the bedtimes and the wakes observed on the
/// sleep days before today, each on its own, and the full days among them.
///
/// A date with only its bedtime logged still gives a bedtime, and one with
/// only its wake a wake: a shift is about one event, so a day need not be
/// full to show it.
struct SleepWeek: Equatable, Sendable {
    static let days = SleepHistory.windowDays

    /// Each date's night start, in clock minutes from that date's midnight,
    /// oldest date first; a bedtime after midnight reads past 1440.
    var bedtimes: [Int]
    /// Each date's morning wake, in clock minutes from its midnight.
    var wakes: [Int]
    /// The time asleep, in minutes, of the nights filed on each full date.
    var fullNights: [Int]
    /// The naps and windows of each full date, oldest first: what the nap
    /// transition reads.
    var fullShapes: [SleepDayShape] = []

    var fullDays: Int { fullNights.count }

    /// - Parameter pieces: from `SleepHistory.fetchStart(now:calendar:)` on.
    static func read(_ pieces: [SleepPiece], baby: SleepBabyTerms, now: Date, calendar: Calendar) -> SleepWeek {
        let today = calendar.startOfDay(for: now)
        guard let first = calendar.date(byAdding: .day, value: -days, to: today) else {
            return SleepWeek(bedtimes: [], wakes: [], fullNights: [])
        }
        // Through today: its nights hold yesterday's night start.
        let history = SleepFullDay.days(pieces, from: first, through: today, baby: baby, now: now, calendar: calendar)
        var week = SleepWeek(bedtimes: [], wakes: [], fullNights: [])
        for (day, next) in zip(history, history.dropFirst()) {
            let date = day.day.date
            if let start = next.day.nights.map(\.start).min() {
                week.bedtimes.append(clockMinutes(start, on: date, calendar: calendar))
            }
            if let wake = day.day.nights.filter({ !$0.isRunning }).map(\.end).max() {
                week.wakes.append(clockMinutes(wake, on: date, calendar: calendar))
            }
            if day.isFull {
                // The same night Day rhythm reads: the time asleep, wakings out.
                week.fullNights.append(Int((day.day.nights.reduce(0) { $0 + $1.asleep } / 60).rounded()))
                if let shape = day.shape { week.fullShapes.append(shape) }
            }
        }
        return week
    }

    /// The clock's reading, so a time-change day reads its times as the clock
    /// shows them, like the plan; a later date adds 1440 a day.
    static func clockMinutes(_ moment: Date, on date: Date, calendar: Calendar) -> Int {
        let clock = calendar.dateComponents([.hour, .minute], from: moment)
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date),
                                           to: calendar.startOfDay(for: moment)).day ?? 0
        return days * 1440 + (clock.hour ?? 0) * 60 + (clock.minute ?? 0)
    }

    /// The week from the store, read over the same window as the fitted plan.
    @MainActor
    static func read(in context: ModelContext, baby: Baby, now: Date, calendar: Calendar) -> SleepWeek {
        let start = SleepHistory.fetchStart(now: now, calendar: calendar)
        let window = FetchDescriptor<SleepEntry>(predicate: #Predicate { $0.startTime >= start || $0.endTime == nil })
        let pieces = ((try? context.fetch(window)) ?? []).map(SleepPiece.init)
        return read(pieces, baby: baby.sleepTerms, now: now, calendar: calendar)
    }
}
