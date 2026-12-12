import Foundation
import SwiftData

/// Day rhythm: how close a full day came to the baby's own usual day, as a
/// figure 0–100 with a band, never called a score. Each date is compared
/// with the full days before it (its reference days); the chronic note and
/// the pattern cards compare the recent days with the usual sleep at the
/// corrected age. Pure: records in, values out, nothing stored.
enum DayRhythm {
    /// The dates before a date its reference days are taken from.
    static let lookBackDates = 14
    /// The most reference days a date is compared with: the latest ones.
    static let maxReferenceDays = 7
    /// Fewer reference days give no figure.
    static let minReferenceDays = 3
    /// The full days a pattern card reads: the copy says "the last 7 full days".
    static let patternDays = 7
    /// The chronic note's run of full days in a row, ending yesterday.
    static let chronicRun = 3
    /// The corridor's half-width bounds, in minutes.
    static let halfWidthBounds = 20.0 ... 75.0
    /// The bedtime card needs the usual bedtime this far from the schedule.
    static let bedtimeShiftMinutes = 20

    enum Metric: CaseIterable, Sendable {
        case night, day, total

        /// The figure's weight: the night counts most.
        var weight: Double {
            switch self {
            case .night: 0.45
            case .day: 0.30
            case .total: 0.25
            }
        }
    }

    enum Band: Equatable, Sendable {
        case close, littleDifferent, noticeablyDifferent
    }

    enum Position: Equatable, Sendable {
        case within, shorter, longer
    }

    enum Side: Equatable, Sendable {
        case below, above
    }

    /// The baby's own range of one metric: the median of the reference days
    /// with a half-width from their spread.
    struct Corridor: Equatable, Sendable {
        var median: Double
        var halfWidth: Double

        var low: Double { median - halfWidth }
        var high: Double { median + halfWidth }

        /// Minutes outside the corridor; 0 inside or on an edge.
        func distance(_ value: Int) -> Double {
            let value = Double(value)
            return max(0, low - value, value - high)
        }

        func position(_ value: Int) -> Position {
            let value = Double(value)
            if value < low { return .shorter }
            if value > high { return .longer }
            return .within
        }
    }

    struct MetricReading: Equatable, Sendable {
        var metric: Metric
        /// The day's minutes.
        var value: Int
        var corridor: Corridor
        var position: Position
    }

    struct Figure: Equatable, Sendable {
        var value: Int
        var band: Band
        /// Night, day, total, in that order.
        var metrics: [MetricReading]
    }

    enum Verdict: Equatable, Sendable {
        case notFull
        case tooFewReferenceDays
        case figure(Figure)
    }

    struct DateReading: Equatable, Sendable {
        /// Midnight of the date.
        var date: Date
        /// The full days it is compared with, 0–7.
        var referenceDays: Int
        var verdict: Verdict
    }

    /// The last three full days were each outside the age's range of one
    /// metric, the same way.
    struct ChronicNote: Equatable, Sendable {
        var metric: Metric
        var side: Side

        /// The copy's key stem: `rhythm.chronic.<stem>_title` and `_body`.
        var keyStem: String {
            let metric = switch metric { case .night: "night"; case .total: "total"; case .day: "day" }
            return "\(metric)_\(side == .below ? "short" : "long")"
        }
    }

    struct PatternCard: Equatable, Sendable {
        enum Kind: Equatable, Sendable { case naps, daySleep, bedtime }
        var kind: Kind
        var side: Side

        /// The copy's key stem: `rhythm.pattern.<stem>_title` and `_body`.
        var keyStem: String {
            switch (kind, side) {
            case (.naps, .below): "naps_fewer"
            case (.naps, .above): "naps_more"
            case (.daySleep, .below): "day_less"
            case (.daySleep, .above): "day_more"
            case (.bedtime, .below): "bedtime_earlier"
            case (.bedtime, .above): "bedtime_later"
            }
        }
    }

    struct Reading: Equatable, Sendable {
        var dates: [DateReading]
        /// The full days today still needs before the next date gets a figure.
        var daysToGo: Int
        var chronic: ChronicNote?
        /// Naps, day sleep, bedtime, at most one of each.
        var patterns: [PatternCard]
    }

    /// One date as the engine reads it, in whole minutes.
    struct Day: Equatable, Sendable {
        /// Midnight of the date.
        var date: Date
        var isFull: Bool
        /// The corrected age the date is read by.
        var month: Int
        /// Time asleep of the nights filed on the date.
        var night: Int
        /// Time asleep of the naps between the morning wake and the night start.
        var day: Int
        var napCount: Int
        /// The night start less the schedule's bedtime; nil without a night start.
        var bedtimeOffset: Int?
        /// Time awake from the morning wake to the night start, the naps out
        /// and the night's wakings not in it: the sum of the day's windows.
        var awake: Int = 0

        var total: Int { night + day }

        func value(_ metric: Metric) -> Int {
            switch metric {
            case .night: night
            case .day: day
            case .total: total
            }
        }
    }
}

// MARK: - The figure

extension DayRhythm {
    static func median(_ values: [Double]) -> Double {
        let sorted = values.sorted()
        guard !sorted.isEmpty else { return 0 }
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    }

    /// The median absolute deviation, unscaled.
    static func mad(_ values: [Double]) -> Double {
        let center = median(values)
        return median(values.map { abs($0 - center) })
    }

    static func corridor(_ values: [Int]) -> Corridor {
        let values = values.map(Double.init)
        let halfWidth = min(max(1.5 * mad(values), halfWidthBounds.lowerBound), halfWidthBounds.upperBound)
        return Corridor(median: median(values), halfWidth: halfWidth)
    }

    /// 100 inside the corridor, down to 60 at an hour out, to 20 at two
    /// hours, and 20 beyond.
    static func points(distance: Double) -> Double {
        switch distance {
        case ...0: 100
        case ...60: 100 - 40 * distance / 60
        case ...120: 60 - 40 * (distance - 60) / 60
        default: 20
        }
    }

    /// The weighted points, halves up. The points are not rounded first;
    /// the round to 6 places keeps a sum like 79.4999999 from rounding down.
    static func figure(night: Double, day: Double, total: Double) -> Int {
        let sum = Metric.night.weight * night + Metric.day.weight * day + Metric.total.weight * total
        return Int(((sum * 1e6).rounded() / 1e6).rounded(.toNearestOrAwayFromZero))
    }

    static func band(_ figure: Int) -> Band {
        switch figure {
        case 80...: .close
        case 60...: .littleDifferent
        default: .noticeablyDifferent
        }
    }

    /// The day's figure against its reference days (at least one).
    static func figure(of day: Day, references: [Day]) -> Figure {
        let metrics = Metric.allCases.map { metric in
            let corridor = Self.corridor(references.map { $0.value(metric) })
            let value = day.value(metric)
            return MetricReading(metric: metric, value: value, corridor: corridor, position: corridor.position(value))
        }
        let points = metrics.map { Self.points(distance: $0.corridor.distance($0.value)) }
        let value = figure(night: points[0], day: points[1], total: points[2])
        return Figure(value: value, band: band(value), metrics: metrics)
    }
}

// MARK: - Reading the dates

extension DayRhythm {
    /// Dates `from` through `through`, with today's count, chronic note and
    /// pattern cards.
    /// - Parameter history: every date from `lookBackDates` before the
    ///   earlier of `from` and today, through the later of `through` and
    ///   yesterday; a date missing reads as not full.
    static func read(_ history: [Day], from: Date, through: Date, today: Date, calendar: Calendar) -> Reading {
        let byDate = Dictionary(history.map { (calendar.startOfDay(for: $0.date), $0) }, uniquingKeysWith: { a, _ in a })
        let today = calendar.startOfDay(for: today)
        var dates: [DateReading] = []
        var date = calendar.startOfDay(for: from)
        let last = calendar.startOfDay(for: through)
        while date <= last {
            dates.append(reading(of: date, byDate: byDate, today: today, calendar: calendar))
            guard let next = Self.date(1, after: date, calendar: calendar) else { break }
            date = next
        }
        let todayReferences = references(before: today, byDate: byDate, calendar: calendar).count
        return Reading(dates: dates,
                       daysToGo: max(0, minReferenceDays - todayReferences),
                       chronic: chronic(byDate: byDate, today: today, calendar: calendar),
                       patterns: patterns(byDate: byDate, today: today, calendar: calendar))
    }

    /// The full days among the `lookBackDates` dates before `date`, the
    /// latest `maxReferenceDays`, oldest first.
    static func references(before date: Date, byDate: [Date: Day], calendar: Calendar) -> [Day] {
        Array(fullDays(before: date, dates: lookBackDates, byDate: byDate, calendar: calendar)
            .suffix(maxReferenceDays))
    }

    /// Midnight `days` dates after `date`. Where the clocks change at
    /// midnight a date begins at 01:00, and a plain step from it would land
    /// at 01:00 on every date after.
    static func date(_ days: Int, after date: Date, calendar: Calendar) -> Date? {
        calendar.date(byAdding: .day, value: days, to: date).map(calendar.startOfDay)
    }

    private static func fullDays(before date: Date, dates: Int, byDate: [Date: Day], calendar: Calendar) -> [Day] {
        (1...dates).reversed().compactMap { back in
            Self.date(-back, after: date, calendar: calendar).flatMap { byDate[$0] }.flatMap { $0.isFull ? $0 : nil }
        }
    }

    private static func reading(of date: Date, byDate: [Date: Day], today: Date, calendar: Calendar) -> DateReading {
        let references = Self.references(before: date, byDate: byDate, calendar: calendar)
        // Today is never full, whatever its records say.
        guard date < today, let day = byDate[date], day.isFull else {
            return DateReading(date: date, referenceDays: references.count, verdict: .notFull)
        }
        guard references.count >= minReferenceDays else {
            return DateReading(date: date, referenceDays: references.count, verdict: .tooFewReferenceDays)
        }
        return DateReading(date: date, referenceDays: references.count,
                           verdict: .figure(figure(of: day, references: references)))
    }

    /// The age's row for a month; the last row past the table.
    static func row(month: Int) -> SleepUsualRow {
        SleepUsualTable.row(month: min(month, SleepUsualTable.lastMonth))!
    }

    /// The age's range of a metric, in minutes.
    static func usualRange(_ metric: Metric, row: SleepUsualRow) -> ClosedRange<Int> {
        switch metric {
        case .night: row.night
        case .day: row.daySleep
        case .total: (row.totalHours.lowerBound * 60)...(row.totalHours.upperBound * 60)
        }
    }

    /// The last `chronicRun` dates before today, all full and each outside
    /// its own age's range the same way; night first, then total, then day.
    static func chronic(byDate: [Date: Day], today: Date, calendar: Calendar) -> ChronicNote? {
        let run = (1...chronicRun).compactMap { back in
            Self.date(-back, after: today, calendar: calendar).flatMap { byDate[$0] }
        }
        guard run.count == chronicRun, run.allSatisfy(\.isFull) else { return nil }
        for metric in [Metric.night, .total, .day] {
            let sides = run.map { day -> Side? in
                let range = usualRange(metric, row: row(month: day.month))
                let value = day.value(metric)
                return value < range.lowerBound ? .below : value > range.upperBound ? .above : nil
            }
            if let side = sides[0], sides.allSatisfy({ $0 == side }) {
                return ChronicNote(metric: metric, side: side)
            }
        }
        return nil
    }

    /// The last `patternDays` full days among the `lookBackDates` dates
    /// before today, against yesterday's age (the latest full day's when the
    /// history stops short of yesterday); none with fewer days.
    static func patterns(byDate: [Date: Day], today: Date, calendar: Calendar) -> [PatternCard] {
        let days = fullDays(before: today, dates: lookBackDates, byDate: byDate, calendar: calendar).suffix(patternDays)
        guard days.count == patternDays, let latest = days.last else { return [] }
        let yesterday = Self.date(-1, after: today, calendar: calendar).flatMap { byDate[$0] } ?? latest
        let row = Self.row(month: yesterday.month)
        let count = Double(days.count)
        var cards: [PatternCard] = []

        // Half a nap past the band, so one odd day in seven raises nothing.
        let naps = Double(days.reduce(0) { $0 + $1.napCount }) / count
        if naps <= Double(row.naps.lowerBound) - 0.5 {
            cards.append(PatternCard(kind: .naps, side: .below))
        } else if naps >= Double(row.naps.upperBound) + 0.5 {
            cards.append(PatternCard(kind: .naps, side: .above))
        }

        // The age's usual range, the one Trends' Day Sleep band and the
        // chronic note read; an edge itself is usual. Compared as sums, so a
        // mean of a fraction of a minute past an edge counts in whole numbers.
        let daySleep = days.reduce(0) { $0 + $1.day }
        if daySleep < row.daySleep.lowerBound * days.count {
            cards.append(PatternCard(kind: .daySleep, side: .below))
        } else if daySleep > row.daySleep.upperBound * days.count {
            cards.append(PatternCard(kind: .daySleep, side: .above))
        }

        let offsets = days.compactMap(\.bedtimeOffset).map(Double.init)
        if offsets.count == days.count {
            let offset = median(offsets)
            if offset >= Double(bedtimeShiftMinutes) {
                cards.append(PatternCard(kind: .bedtime, side: .above))
            } else if offset <= -Double(bedtimeShiftMinutes) {
                cards.append(PatternCard(kind: .bedtime, side: .below))
            }
        }
        return cards
    }
}

// MARK: - From the history

extension DayRhythm.Day {
    /// A date of the history. The bedtime is the night start's clock time
    /// from the date's own midnight, so a night begun at 00:30 reads 24:30
    /// and a day the clocks change keeps 19:30 at 1170. The night floors to
    /// the minute as every sleep total does.
    init(_ history: SleepHistoryDay, calendar: Calendar) {
        let date = history.day.date
        let offset = history.nightStart.map {
            SleepToday.minutes($0, from: date, calendar: calendar) - history.terms.bedtimeMinutes
        }
        self.init(date: date, isFull: history.isFull, month: history.terms.month,
                  night: DurationText.wholeMinutes(history.day.nights.reduce(0) { $0 + $1.asleep }),
                  day: history.shape?.daySleep ?? 0, napCount: history.shape?.napCount ?? 0, bedtimeOffset: offset,
                  awake: history.shape?.windows.reduce(0, +) ?? 0)
    }
}

extension DayRhythm {
    /// The earliest sleep start a reading of `from` on needs: the reference
    /// days of its first date, and the night that began the evening before.
    static func fetchStart(from: Date, today: Date, calendar: Calendar) -> Date {
        let first = min(calendar.startOfDay(for: from), calendar.startOfDay(for: today))
        let start = calendar.date(byAdding: .day, value: -lookBackDates, to: first) ?? first
        return start.addingTimeInterval(-SleepDays.lookBack)
    }

    /// Reads records into the history the pure reading takes.
    static func read(_ pieces: [SleepPiece], baby: SleepBabyTerms, from: Date, through: Date,
                     now: Date, calendar: Calendar) -> Reading {
        let today = calendar.startOfDay(for: now)
        let first = min(calendar.startOfDay(for: from), today)
        let start = calendar.date(byAdding: .day, value: -lookBackDates, to: first) ?? first
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let end = max(calendar.startOfDay(for: through), yesterday)
        let history = SleepFullDay.days(pieces, from: start, through: end, baby: baby, now: now, calendar: calendar)
            .map { Day($0, calendar: calendar) }
        return read(history, from: from, through: through, today: today, calendar: calendar)
    }

    /// One fetch from the store, then the pure reading.
    static func read(in context: ModelContext, baby: Baby, from: Date, through: Date,
                     now: Date, calendar: Calendar) -> Reading {
        let start = fetchStart(from: from, today: now, calendar: calendar)
        let descriptor = FetchDescriptor<SleepEntry>(predicate: #Predicate { $0.startTime >= start || $0.endTime == nil })
        let pieces = ((try? context.fetch(descriptor)) ?? []).filter { $0.startTime < now }.map(SleepPiece.init)
        return read(pieces, baby: baby.sleepTerms, from: from, through: through, now: now, calendar: calendar)
    }
}
