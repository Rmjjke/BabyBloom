import SwiftUI

/// One date of Days: the date, the sleep day's figure and the date's strip.
/// Not a button: no chevron, highlight, menu or swipe. One element for
/// VoiceOver, its label the full date and its value the sleep day, so the
/// dash is never read.
struct RhythmDayRow: View {
    let row: SleepDayFeed.Row
    /// Midnight of today.
    let today: Date
    /// The one-line form's columns; nil for the phone form.
    let columns: Columns?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The one-line form's leading and trailing columns: at least the look's
    /// 120 and 104, wider when the language's longest date or figure needs it,
    /// so neither is ever cut. Every row and the hour scale share them.
    struct Columns: Equatable {
        var date: CGFloat
        var figure: CGFloat

        static let least = Columns(date: 120, figure: 104)

        init(date: CGFloat, figure: CGFloat) {
            self.date = date
            self.figure = figure
        }

        /// From the measured widest date and figure.
        init(widestDate: CGFloat, widestFigure: CGFloat) {
            self.init(date: max(Self.least.date, widestDate.rounded(.up)),
                      figure: max(Self.least.figure, widestFigure.rounded(.up)))
        }

        /// What the strip keeps between them in a card's `line`.
        func strip(in line: CGFloat) -> CGFloat { line - date - figure - 2 * BBTheme.Spacing.sm }
    }

    var body: some View {
        Group {
            if let columns {
                HStack(spacing: BBTheme.Spacing.sm) {
                    date.frame(width: columns.date, alignment: .leading)
                    BBDayStrip(segments: row.segments, ticks: row.ticks)
                    figure.frame(width: columns.figure, alignment: .trailing)
                }
                .padding(.vertical, BBTheme.Spacing.sm)
                .frame(minHeight: 44)
            } else {
                VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
                    if dynamicTypeSize.isAccessibilitySize {
                        stacked
                    } else {
                        // A date and figure too long for one line take two
                        // rather than cut either.
                        ViewThatFits(in: .horizontal) {
                            HStack(alignment: .firstTextBaseline, spacing: BBTheme.Spacing.sm) {
                                date
                                Spacer(minLength: 0)
                                figure
                            }
                            stacked
                        }
                    }
                    BBDayStrip(segments: row.segments, ticks: row.ticks)
                }
                .padding(.vertical, BBTheme.Spacing.sm)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(RhythmDayText.fullDate(row.date))
        .accessibilityValue(RhythmDayText.value(row))
        .accessibilityIdentifier("rhythm.day.\(RhythmDayText.identifier(row.date))")
    }

    private var stacked: some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) { date; figure }
    }

    private var date: some View {
        Self.dateText(RhythmDayText.date(row.date, today: today, calendar: .current))
    }

    private var figure: some View { Self.figureText(RhythmDayText.figure(row)) }

    /// The date's type, for the row and for measuring the column.
    static func dateText(_ text: String) -> some View {
        Text(text)
            .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular))
            .foregroundStyle(BBTheme.Colors.textPrimary)
            .lineLimit(1)
    }

    static func figureText(_ text: String) -> some View {
        Text(text)
            .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(BBTheme.Colors.textPrimary)
            .lineLimit(1)
    }
}

/// The words of a day row, apart from the view so each can be tested.
enum RhythmDayText {
    /// "Today" and "Yesterday" are the app's own day words; any other date
    /// is its weekday and day in the app's language, capitalised as a row's
    /// first word.
    static func date(_ date: Date, today: Date, calendar: Calendar,
                     language: SupportedLanguage = LocalizationManager.shared.language) -> String {
        if date == today { return "medication.day_today".l }
        if date == DayRhythm.date(-1, after: today, calendar: calendar) { return "medication.day_yesterday".l }
        var style = language.dateFormat.weekday(.abbreviated).day().month(.abbreviated)
        style.capitalizationContext = .beginningOfSentence
        return date.formatted(style)
    }

    static func fullDate(_ date: Date, language: SupportedLanguage = LocalizationManager.shared.language) -> String {
        var style = language.dateFormat.weekday(.wide).day().month(.wide)
        style.capitalizationContext = .beginningOfSentence
        return date.formatted(style)
    }

    /// The sleep day's total for a full day; a dash for any other.
    static func figure(_ row: SleepDayFeed.Row) -> String {
        if case .full(let day) = row.kind { return DurationText.minutes(day.total) }
        return "—"
    }

    static func value(_ row: SleepDayFeed.Row) -> String {
        switch row.kind {
        case .full(let day):
            return String(format: "rhythm.day_a11y_full_fmt".l,
                          DurationText.minutes(day.total), DurationText.minutes(day.night),
                          PluralFamily.rhythmWakings.text(row.wakings), PluralFamily.rhythmNaps.text(day.napCount),
                          DurationText.minutes(day.day))
        case .partial:
            return String(format: "rhythm.day_a11y_partial_fmt".l, DurationText.minutes(row.loggedMinutes))
        case .today:
            return String(format: "rhythm.day_a11y_today_fmt".l, DurationText.minutes(row.loggedMinutes))
        case .none:
            return "rhythm.day_a11y_none".l
        }
    }

    /// `yyyy-MM-dd` in the device's time zone, whatever the language.
    static func identifier(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }
}
