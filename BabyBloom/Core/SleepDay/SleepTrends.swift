import Foundation
import SwiftData

/// Sleep trends: five metrics over four periods, beside the usual range for
/// the corrected age. Full days only: a day not full, or a week or month with
/// too few full days, is a gap (nil), never 0, and no average holds a day that
/// is not full. Each day's figures are the ones Days and Day rhythm show
/// (`DayRhythm.Day`). Pure: records in, values out, nothing stored.
enum SleepTrends {
    /// A week of the 6-month view is a point with this many full days or more.
    static let minFullDaysPerWeek = 3
    /// A month of the year view is a point with this many full days or more.
    static let minFullDaysPerMonth = 10
    /// A period with fewer full days in all shows no line.
    static let minFullDaysPerPeriod = 3

    static let weekDates = 7
    static let monthDates = 30
    static let sixMonthWeeks = 26
    static let yearMonths = 12

    enum Period: String, CaseIterable, Sendable {
        case week, month
        case sixMonths = "six_months"
        case year

        /// The first period a parent sees.
        static let initial = Period.month
        /// The device's `UserDefaults` key: the choice is a setting of this
        /// device, never part of the baby's records.
        static let storageKey = "rhythm.trends.period"

        /// What one point of the period is.
        var span: Span {
            switch self {
            case .week, .month: .day
            case .sixMonths: .week
            case .year: .month
            }
        }
    }

    enum Span: Sendable { case day, week, month }

    enum Metric: String, CaseIterable, Sendable {
        case total, night, day, naps, awake

        /// Minutes for the four durations; a count for naps.
        func value(_ day: DayRhythm.Day) -> Double {
            switch self {
            case .total: Double(day.total)
            case .night: Double(day.night)
            case .day: Double(day.day)
            case .naps: Double(day.napCount)
            case .awake: Double(day.awake)
            }
        }

        /// What is usual at the age, in the metric's unit. Time awake has no
        /// row of its own: the table's day, from its default wake to its
        /// default bedtime, less the usual day sleep.
        func usualRange(_ row: SleepUsualRow) -> ClosedRange<Double> {
            let length = row.defaultBedtime - row.defaultWake
            return switch self {
            case .total: Double(row.totalHours.lowerBound * 60)...Double(row.totalHours.upperBound * 60)
            case .night: Double(row.night.lowerBound)...Double(row.night.upperBound)
            case .day: Double(row.daySleep.lowerBound)...Double(row.daySleep.upperBound)
            case .naps: Double(row.naps.lowerBound)...Double(row.naps.upperBound)
            case .awake: Double(max(0, length - row.daySleep.upperBound))...Double(max(0, length - row.daySleep.lowerBound))
            }
        }
    }

    /// One point of a chart: a date, a week or a month.
    struct Point: Equatable, Sendable, Identifiable {
        /// Midnight of the point's first date.
        var start: Date
        /// Midnight of its last date (a week's Sunday, a month's last day).
        var last: Date
        var span: Span
        /// The full days in it, up to yesterday.
        var fullDays: Int
        /// The mean of its full days; nil when it does not show.
        var value: Double?
        /// The usual range at the age the point reads.
        var usual: ClosedRange<Double>

        var id: Date { start }
    }

    struct Card: Equatable, Sendable {
        var metric: Metric
        var points: [Point]
        /// The mean over every full day of the period.
        var average: Double
        /// The days the average holds.
        var fullDays: Int
    }

    enum Reading: Equatable, Sendable {
        /// Under `minFullDaysPerPeriod` full days in the period.
        case notEnough(fullDays: Int)
        /// The five metrics in the screen's order.
        case cards([Card])
    }

    /// A point's dates before its values: the full days it holds and the age
    /// its band reads.
    private struct Bucket {
        var start: Date
        var last: Date
        var span: Span
        var days: [DayRhythm.Day]
        var shows: Bool
        var month: Int
    }
}

// MARK: - The periods

extension SleepTrends {
    /// Monday of the date's week: weeks start on Monday in every language,
    /// as the weekly chart has them.
    static func monday(of date: Date, calendar: Calendar) -> Date? {
        let date = calendar.startOfDay(for: date)
        let weekday = calendar.component(.weekday, from: date)
        return DayRhythm.date(-((weekday + 5) % 7), after: date, calendar: calendar)
    }

    /// The first date any period reads: the year view's first month, or an
    /// earlier first date of another period.
    static func firstDate(today: Date, calendar: Calendar) -> Date {
        let today = calendar.startOfDay(for: today)
        let yesterday = DayRhythm.date(-1, after: today, calendar: calendar) ?? today
        let firsts = Period.allCases.compactMap { buckets($0, today: today, calendar: calendar).first?.start }
        return firsts.min() ?? yesterday
    }

    /// The dates of each point, oldest first, each `[start, last]`.
    private static func buckets(_ period: Period, today: Date,
                                calendar: Calendar) -> [(start: Date, last: Date)] {
        let today = calendar.startOfDay(for: today)
        guard let yesterday = DayRhythm.date(-1, after: today, calendar: calendar) else { return [] }
        switch period {
        case .week, .month:
            let count = period == .week ? weekDates : monthDates
            return (0..<count).reversed().compactMap { back in
                DayRhythm.date(-back, after: yesterday, calendar: calendar).map { ($0, $0) }
            }
        case .sixMonths:
            guard let lastMonday = monday(of: yesterday, calendar: calendar) else { return [] }
            return (0..<sixMonthWeeks).reversed().compactMap { back in
                guard let start = DayRhythm.date(-7 * back, after: lastMonday, calendar: calendar),
                      let last = DayRhythm.date(6, after: start, calendar: calendar) else { return nil }
                return (start, last)
            }
        case .year:
            let parts = calendar.dateComponents([.year, .month], from: today)
            guard let thisMonth = calendar.date(from: parts) else { return [] }
            return (0..<yearMonths).reversed().compactMap { back in
                guard let start = calendar.date(byAdding: .month, value: -back, to: thisMonth)
                        .map(calendar.startOfDay),
                      let next = calendar.date(byAdding: .month, value: 1, to: start),
                      let last = DayRhythm.date(-1, after: next, calendar: calendar) else { return nil }
                return (start, last)
            }
        }
    }
}

// MARK: - Reading a period

extension SleepTrends {
    /// The period's charts from the history.
    /// - Parameters:
    ///   - history: the dates from `firstDate` through yesterday; a date
    ///     missing reads as not full.
    ///   - month: the corrected age of a date, for a band where the history
    ///     has no date.
    static func read(_ history: [DayRhythm.Day], period: Period, today: Date, calendar: Calendar,
                     month: (Date) -> Int) -> Reading {
        let today = calendar.startOfDay(for: today)
        guard let yesterday = DayRhythm.date(-1, after: today, calendar: calendar) else { return .notEnough(fullDays: 0) }
        let byDate = Dictionary(history.map { (calendar.startOfDay(for: $0.date), $0) }, uniquingKeysWith: { a, _ in a })
        let threshold = switch period.span {
        case .day: 1
        case .week: minFullDaysPerWeek
        case .month: minFullDaysPerMonth
        }

        let buckets = buckets(period, today: today, calendar: calendar).map { dates -> Bucket in
            var days: [DayRhythm.Day] = []
            var count = 0, date = dates.start
            // Today is never full, so a point's dates stop at yesterday.
            while date <= min(dates.last, yesterday) {
                if let day = byDate[date], day.isFull { days.append(day) }
                count += 1
                guard let next = DayRhythm.date(1, after: date, calendar: calendar) else { break }
                date = next
            }
            // A week's or a month's band reads its middle date's age, held to yesterday.
            let length = calendar.dateComponents([.day], from: dates.start, to: dates.last).day ?? 0
            let middle = min(DayRhythm.date(length / 2, after: dates.start, calendar: calendar) ?? dates.start,
                             yesterday)
            return Bucket(start: dates.start, last: dates.last, span: period.span, days: days,
                          shows: days.count >= threshold, month: byDate[middle]?.month ?? month(middle))
        }

        // Every full day of the period counts, those of a point too thin to show included.
        let periodDays = buckets.flatMap(\.days)
        guard periodDays.count >= minFullDaysPerPeriod else { return .notEnough(fullDays: periodDays.count) }

        let cards = Metric.allCases.map { metric in
            let points = buckets.map { bucket in
                Point(start: bucket.start, last: bucket.last, span: bucket.span, fullDays: bucket.days.count,
                      value: bucket.shows ? mean(bucket.days.map(metric.value)) : nil,
                      usual: metric.usualRange(DayRhythm.row(month: bucket.month)))
            }
            return Card(metric: metric, points: points, average: mean(periodDays.map(metric.value)),
                        fullDays: periodDays.count)
        }
        return .cards(cards)
    }

    static func mean(_ values: [Double]) -> Double {
        values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
    }
}

// MARK: - From the records

extension SleepTrends {
    /// The earliest sleep start the trends read: the night that began the
    /// evening before the first date belongs to that date.
    static func fetchStart(now: Date, calendar: Calendar) -> Date {
        firstDate(today: now, calendar: calendar).addingTimeInterval(-SleepDays.lookBack)
    }

    /// Every date the four periods read, through yesterday, in one reading of
    /// the history; the periods are cut from it in memory.
    static func history(_ pieces: [SleepPiece], baby: SleepBabyTerms, now: Date,
                        calendar: Calendar) -> [DayRhythm.Day] {
        let today = calendar.startOfDay(for: now)
        let first = firstDate(today: today, calendar: calendar)
        guard let yesterday = DayRhythm.date(-1, after: today, calendar: calendar), first <= yesterday else { return [] }
        let start = first.addingTimeInterval(-SleepDays.lookBack)
        let held = pieces.filter { $0.start >= start || $0.isRunning }
        return SleepFullDay.days(held, from: first, through: yesterday, baby: baby, now: now, calendar: calendar)
            .map { DayRhythm.Day($0, calendar: calendar) }
    }

    /// One fetch from the store, then the pure history.
    static func history(in context: ModelContext, baby: Baby, now: Date, calendar: Calendar) -> [DayRhythm.Day] {
        let start = fetchStart(now: now, calendar: calendar)
        let descriptor = FetchDescriptor<SleepEntry>(predicate: #Predicate { $0.startTime >= start || $0.endTime == nil })
        let pieces = ((try? context.fetch(descriptor)) ?? []).filter { $0.startTime < now }.map(SleepPiece.init)
        return history(pieces, baby: baby.sleepTerms, now: now, calendar: calendar)
    }
}
