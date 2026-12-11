import Foundation

/// Number + unit formats. Every unit is glued to its number with a
/// no-break space (DECISIONS 2026-11-06), so a line never starts with «kg».
enum ReportFormat {
    static let nbsp = "\u{00A0}"
    /// «·» glued to the item before it: a wrapped list breaks AFTER the dot,
    /// never inside «Breast 120 · Formula».
    static let listSeparator = "\u{00A0}· "
    static var joiner: String { listSeparator }

    /// A date for the report: the year only when it is not this year's — the
    /// latest weighing of a 15-month-old may be last year's, and «28 Oct» would
    /// read as last week. Spaces made unbreakable, so «24 / Oct» never splits.
    static func date(_ date: Date, now: Date = AppClock.now) -> String {
        let calendar = LocalizationManager.shared.language.calendar
        let text = calendar.component(.year, from: date) == calendar.component(.year, from: now)
            ? date.appDayMonth : date.appDayMonthYear
        return text.replacingOccurrences(of: " ", with: nbsp)
    }

    /// «Nov 2 – 5», «28 дек. 2025 — 3 янв. 2026 г.» as the language writes a range,
    /// or the one date when both are on the same day. The years only when an
    /// end is not this year's, as in `date`.
    static func dayRange(_ first: Date, _ last: Date, now: Date = AppClock.now) -> String {
        let language = LocalizationManager.shared.language
        let thisYear = [first, last].allSatisfy { language.calendar.isDate($0, equalTo: now, toGranularity: .year) }
        return rangeGlued(thisYear
            ? LocaleDates.dayRange(first, last, locale: language.locale)
            : LocaleDates.dateRange(first, last, locale: language.locale))
    }

    /// A range's spaces made unbreakable except the one after its dash, so a
    /// wrapped range breaks after «–», never inside «28 Oct»; a number keeps
    /// its counter in Japanese, Korean and Chinese («11月3日»).
    static func rangeGlued(_ text: String) -> String {
        text.replacingOccurrences(of: "(?<![–—]) ", with: nbsp, options: .regularExpression)
            .gluingNumbersToCounters
    }

    /// «> 97» held together.
    static func glued(_ text: String) -> String { text.replacingOccurrences(of: " ", with: nbsp) }

    /// The screen's day and month, «13 окт.» held together. No year: the
    /// screen reads the current period, the PDF (a record read later) adds it.
    static func dayMonth(_ date: Date) -> String { glued(date.appDayMonth) }

    /// `format` filled with `value`, one period after it: a date, a time or a
    /// length that ends in its own period («2 нояб.», «2:20 p. m.», «5 Min.»)
    /// takes none from the sentence, so «начался 2 нояб.. Новые» never shows.
    /// One with no period of its own («Nov 2», «2 мая») keeps the sentence's.
    static func sentence(_ format: String, value: String) -> String {
        sentence(format, values: [value])
    }

    /// The same for a text with several values.
    static func sentence(_ format: String, values: [String]) -> String {
        let text = String(format: format, arguments: values)
        return values.filter { $0.hasSuffix(".") }
            .reduce(text) { $0.replacingOccurrences(of: $1 + ".", with: $1) }
    }

    /// «20 days», or «today» for a visit today: the period's length, one
    /// writer for the screen and the PDF.
    static func periodLength(days: Int) -> String {
        days == 0 ? "report.period_today".l : PluralFamily.durationDays.text(days)
    }

    static func kg(_ value: Double) -> String { Units.kg(value.appDecimal(2)) }
    static func cm(_ value: Double) -> String { Units.cm(value.appDecimal(1)) }
    static func ml(_ value: Double) -> String { Units.ml(value.appDecimal(0)) }

    /// «+640 g», signed, with the unit attached.
    static func grams(_ grams: Int) -> String {
        Units.g(WeeklySummary.signed(grams))
    }

    /// `WeeklyFormat.duration` with its internal spaces made unbreakable:
    /// «5h 10min» must not split across lines.
    static func duration(_ seconds: TimeInterval) -> String {
        WeeklyFormat.duration(seconds).replacingOccurrences(of: " ", with: nbsp)
    }

    /// «Breast 120», the name and its count held together: the template's own
    /// space is unbreakable, and so are the spaces inside a two-word name.
    static func countItem(name: String, count: Int) -> String {
        String(format: "report.type_count_fmt".l, name.replacingOccurrences(of: " ", with: nbsp), count)
    }

    static func countList(_ items: [String]) -> String { items.joined(separator: listSeparator) }

    /// «12 min ago», «2 h 55 min ago», then whole days from 48 h: «131 h ago»
    /// read as a number to work out, not an answer. Under 48 h the minutes
    /// stay: whole hours alone read 2 h 55 min as «2 h ago», an hour off on
    /// the line a parent times the next feed by. Days are floored (2 d 23 h is
    /// «2 days»), the phrase from the duration plurals, glued to its number.
    /// `days_ago_fmt` is the language's plain «%@ ago», so the span fills it too.
    static func ago(from date: Date, to now: Date) -> String {
        let minutes = DurationText.wholeMinutes(max(0, now.timeIntervalSince(date)))
        if minutes < 60 { return String(format: "stats.min_ago".l, minutes).gluingNumbersToUnits }
        if minutes < 48 * 60 { return String(format: "stats.days_ago_fmt".l, DurationText.minutes(minutes)) }
        return String(format: "stats.days_ago_fmt".l, PluralFamily.durationDays.text(minutes / (24 * 60)))
    }
}
