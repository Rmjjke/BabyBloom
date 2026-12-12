import SwiftData
import SwiftUI

/// What the Day Rhythm part draws, read from one `DayRhythm.Reading`. Every
/// figure here is the engine's: the part computes none of its own, so the
/// day review, Days and Trends can never disagree about a date.
enum DayRhythmContent {
    /// One reading of the whole calendar: its months, the engine's dates
    /// through today, and the note and the cards of the last days.
    struct Snapshot: Equatable {
        /// The first day of each month the calendar reaches, oldest first.
        var months: [Date]
        var today: Date
        var reading: DayRhythm.Reading

        /// Whether any date in reach has a figure; with none the calendar
        /// gives way to the not-enough card.
        var hasFigure: Bool {
            reading.dates.contains { if case .figure = $0.verdict { true } else { false } }
        }

        /// The full days still to log before a new figure shows: the missing
        /// reference days plus the day that gets the figure. The not-enough
        /// card always shows it; the line under the key only while
        /// something is missing, since with nothing missing only today is
        /// left to finish, the everyday state.
        var daysToLog: Int { reading.daysToGo + 1 }

        var showsMoreDays: Bool { hasFigure && reading.daysToGo > 0 }

        func reading(of date: Date) -> DayRhythm.DateReading? {
            reading.dates.first { $0.date == date }
        }

        func state(of date: Date) -> DateState {
            if date > today { return .later }
            if date == today { return .today }
            switch reading(of: date)?.verdict {
            case .figure(let figure)?: return .figure(figure)
            case .tooFewReferenceDays?: return .tooFew
            case .notFull?, nil: return .notFull
            }
        }
    }

    enum DateState: Equatable {
        case figure(DayRhythm.Figure)
        case notFull, tooFew, today, later

        var band: DayRhythm.Band? {
            if case .figure(let figure) = self { figure.band } else { nil }
        }
    }

    // MARK: - Reach

    /// The first day of each month from the first record's, at most the one
    /// holding the oldest date Days reaches, through the current month.
    static func months(firstRecord: Date?, today: Date, calendar: Calendar) -> [Date] {
        let current = monthStart(today, calendar: calendar)
        guard let firstRecord else { return [current] }
        let reach = DayRhythm.date(-(SleepDayFeed.premiumDays - 1), after: today, calendar: calendar) ?? today
        var month = monthStart(max(calendar.startOfDay(for: firstRecord), reach), calendar: calendar)
        var months: [Date] = []
        while month <= current {
            months.append(month)
            guard let next = calendar.date(byAdding: .month, value: 1, to: month) else { break }
            month = monthStart(next, calendar: calendar)
        }
        return months.isEmpty ? [current] : months
    }

    static func monthStart(_ date: Date, calendar: Calendar) -> Date {
        calendar.startOfDay(for: calendar.dateInterval(of: .month, for: date)?.start ?? date)
    }

    /// The dates of a month, each at its own midnight.
    static func dates(of month: Date, calendar: Calendar) -> [Date] {
        let count = calendar.range(of: .day, in: .month, for: month)?.count ?? 0
        return (0..<count).compactMap { DayRhythm.date($0, after: month, calendar: calendar) }
    }

    /// The empty places before the month's first date in a week that starts
    /// on the calendar's first weekday.
    static func leadingPlaces(of month: Date, calendar: Calendar) -> Int {
        (calendar.component(.weekday, from: month) - calendar.firstWeekday + 7) % 7
    }

    /// The very short weekday symbols from the calendar's first weekday.
    static func weekdaySymbols(calendar: Calendar) -> [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    /// The list form's dates: the month's, up to today, newest first.
    static func listDates(of month: Date, today: Date, calendar: Calendar) -> [Date] {
        dates(of: month, calendar: calendar).filter { $0 <= today }.reversed()
    }

    // MARK: - Reading the store

    /// One fetch for the first record, then the engine's reading of the
    /// whole reach through today. The months are the app's (Monday-first
    /// Gregorian in every language); a date is the same midnight in both.
    static func read(in context: ModelContext, baby: Baby, now: Date, calendar: Calendar,
                     months monthCalendar: Calendar = LocalizationManager.shared.language.calendar) -> Snapshot {
        var first = FetchDescriptor<SleepEntry>(predicate: #Predicate { $0.startTime < now },
                                                sortBy: [SortDescriptor(\.startTime)])
        first.fetchLimit = 1
        let firstRecord = (try? context.fetch(first))?.first?.startTime
        let today = calendar.startOfDay(for: now)
        let months = months(firstRecord: firstRecord, today: today, calendar: monthCalendar)
        let reading = DayRhythm.read(in: context, baby: baby, from: months[0], through: today,
                                     now: now, calendar: calendar)
        return Snapshot(months: months, today: today, reading: reading)
    }

    /// No baby: no record, so the current month and nothing to compare.
    static func empty(now: Date, calendar: Calendar,
                      months monthCalendar: Calendar = LocalizationManager.shared.language.calendar) -> Snapshot {
        let today = calendar.startOfDay(for: now)
        return Snapshot(months: [monthStart(today, calendar: monthCalendar)], today: today,
                    reading: DayRhythm.Reading(dates: [], daysToGo: DayRhythm.minReferenceDays,
                                               chronic: nil, patterns: []))
    }

    // MARK: - The day review

    struct Review: Equatable, Identifiable {
        struct Row: Equatable {
            var metric: DayRhythm.Metric
            var value: Int
            var position: DayRhythm.Position
            /// The baby's own usual range, in whole minutes, never under 0.
            var low: Int
            var high: Int
        }

        var date: Date
        var figure: Int
        var band: DayRhythm.Band
        var referenceDays: Int
        var rows: [Row]

        var id: Date { date }
    }

    /// The review of a date with a figure; nil for any other.
    static func review(_ reading: DayRhythm.DateReading) -> Review? {
        guard case .figure(let figure) = reading.verdict else { return nil }
        // Inward to whole minutes: a corridor edge can end in .5 or .25, and a
        // value the engine calls longer must never read as the range's top.
        let rows = figure.metrics.map {
            Review.Row(metric: $0.metric, value: $0.value, position: $0.position,
                       low: max(0, Int($0.corridor.low.rounded(.up))), high: Int($0.corridor.high.rounded(.down)))
        }
        return Review(date: reading.date, figure: figure.value, band: figure.band,
                      referenceDays: reading.referenceDays, rows: rows)
    }
}

// MARK: - Words

extension DayRhythm.Band {
    var words: String {
        switch self {
        case .close: "rhythm.day_rhythm.label_close".l
        case .littleDifferent: "rhythm.day_rhythm.label_little".l
        case .noticeablyDifferent: "rhythm.day_rhythm.label_noticeable".l
        }
    }

    /// Full, half and open: shapes with no warning in them.
    var mark: String {
        switch self {
        case .close: "circle.fill"
        case .littleDifferent: "circle.lefthalf.filled"
        case .noticeablyDifferent: "circle"
        }
    }

    /// One hue in three steps. 0.30 keeps the mark at 3.5:1 on its fill in
    /// both modes; a darker step drops it under 3.4.
    var fill: Color {
        switch self {
        case .close: BBTheme.Colors.primary
        case .littleDifferent: BBTheme.Colors.primary.opacity(0.30)
        case .noticeablyDifferent: BBTheme.Colors.primary.opacity(0.12)
        }
    }

    var markColor: Color {
        self == .close ? BBTheme.Colors.onPrimary : BBTheme.Colors.primary
    }
}

extension DayRhythm.Metric {
    var name: String {
        switch self {
        case .night: "rhythm.metric.night".l
        case .day: "rhythm.metric.day".l
        case .total: "rhythm.metric.total".l
        }
    }

    var identifier: String {
        switch self {
        case .night: "night"
        case .day: "day"
        case .total: "total"
        }
    }
}

extension DayRhythm.Position {
    var words: String {
        switch self {
        case .within: "rhythm.review.within".l
        case .shorter: "rhythm.review.shorter".l
        case .longer: "rhythm.review.longer".l
        }
    }
}

extension DayRhythm.PatternCard.Kind {
    var identifier: String {
        switch self {
        case .naps: "naps"
        case .daySleep: "day_sleep"
        case .bedtime: "bedtime"
        }
    }
}

extension DayRhythmContent.DateState {
    /// What VoiceOver says after the date.
    var spoken: String {
        switch self {
        case .figure(let figure):
            String(format: "rhythm.day_rhythm.a11y_value_fmt".l, figure.band.words, figure.value)
        case .notFull: "rhythm.day_rhythm.state_not_full".l
        case .tooFew: "rhythm.day_rhythm.state_too_few".l
        case .today: "medication.day_today".l
        case .later: ""
        }
    }

    /// The list form's line under the date.
    var shown: String {
        if case .figure(let figure) = self { return figure.band.words }
        return spoken
    }
}
