import SwiftUI

/// Days: the key line, then the dates in month groups, newest first, then the
/// locked history row or the end line. A row opens nothing.
struct RhythmDaysView: View {
    let reading: SleepDayFeed.Reading
    let onUnlock: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var column: CGFloat = 0
    @State private var widestDate: CGFloat = 0
    @State private var widestFigure: CGFloat = 0

    /// A column this wide takes the one-line row, below AX1.
    static let wideColumn: CGFloat = 400
    /// The one-line row gives way to the phone form before its strip gets
    /// narrower than this.
    static let leastWideStrip: CGFloat = 200

    /// The one-line row's columns, or nil for the phone form.
    private var columns: RhythmDayRow.Columns? {
        guard column >= Self.wideColumn, !dynamicTypeSize.isAccessibilitySize else { return nil }
        let columns = RhythmDayRow.Columns(widestDate: widestDate, widestFigure: widestFigure)
        return columns.strip(in: column - 2 * BBTheme.Spacing.md) >= Self.leastWideStrip ? columns : nil
    }

    /// The longest texts a row can carry in this language: the day words,
    /// every weekday in every month on two-digit days, and a figure of
    /// two-digit hours and minutes.
    private var probes: some View {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: AppClock.now)
        let year = calendar.component(.year, from: today)
        let dates: [Date] = (1...12).flatMap { (month: Int) -> [Date] in
            (22...28).compactMap { calendar.date(from: DateComponents(year: year, month: month, day: $0)) }
        }
        let words = ["medication.day_today".l, "medication.day_yesterday".l]
            + dates.map { RhythmDayText.date($0, today: today, calendar: calendar) }
        return ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(words, id: \.self) { RhythmDayRow.dateText($0).fixedSize() }
            }
            .fixedSize()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { widestDate = $0 }
            RhythmDayRow.figureText(DurationText.minutes(23 * 60 + 58)).fixedSize()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { widestFigure = $0 }
        }
        .hidden()
        .accessibilityHidden(true)
    }

    private struct Month: Identifiable {
        var id: Date
        var rows: [SleepDayFeed.Row]
    }

    private var months: [Month] {
        let calendar = Calendar.current
        var months: [Month] = []
        for row in reading.rows {
            let start = calendar.dateInterval(of: .month, for: row.date)?.start ?? row.date
            if months.last?.id == start {
                months[months.count - 1].rows.append(row)
            } else {
                months.append(Month(id: start, rows: [row]))
            }
        }
        return months
    }

    var body: some View {
        Group {
            if reading.rows.isEmpty {
                Text("rhythm.days.empty".l)
                    .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular))
                    .foregroundStyle(BBTheme.Colors.textSecondary)
                    .wordFitTypesetting()
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .bbCard()
                    .accessibilityIdentifier("rhythm.days.empty")
            } else {
                days
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { column = $0 }
        .background(alignment: .topLeading) { probes }
    }

    private var days: some View {
        let today = Calendar.current.startOfDay(for: AppClock.now)
        return VStack(alignment: .leading, spacing: BBTheme.Spacing.lg) {
            Text("rhythm.days.key".l)
                .font(BBTheme.Typography.scaled(13, relativeTo: .footnote, weight: .regular))
                .foregroundStyle(BBTheme.Colors.textSecondary)
                .wordFitTypesetting()
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("rhythm.days.key")
            VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
                LazyVStack(alignment: .leading, spacing: BBTheme.Spacing.lg) {
                    ForEach(months) { month in
                        VStack(alignment: .leading, spacing: BBTheme.Spacing.md) {
                            BBSectionHeader(verbatim: LocaleDates.monthTitle(
                                month.id, month.id, locale: LocalizationManager.shared.language.locale))
                            card(month.rows, today: today)
                        }
                    }
                }
                footer
            }
        }
    }

    private func card(_ rows: [SleepDayFeed.Row], today: Date) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            RhythmHourScale(columns: columns)
                .padding(.bottom, BBTheme.Spacing.sm)
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                if index > 0 { Divider() }
                RhythmDayRow(row: row, today: today, columns: columns)
            }
        }
        .bbCard()
    }

    @ViewBuilder private var footer: some View {
        switch reading.footer {
        case .locked:
            // No analytics surface yet: the feed's lock event is its own work.
            BBLockedHistoryFooter(surface: nil, onUnlock: onUnlock)
        case .end:
            Text("rhythm.days.end".l)
                .font(BBTheme.Typography.scaled(13, relativeTo: .footnote, weight: .regular))
                .foregroundStyle(BBTheme.Colors.textSecondary)
                .wordFitTypesetting()
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityIdentifier("rhythm.days.end")
        case nil:
            EmptyView()
        }
    }
}

/// The hours over a month's strips: 0, 6, 12 and 18 from the app's clock,
/// hour only, the first at the strip's leading edge and the others centred
/// on their ticks. Fixed size, as the weekly chart's labels; VoiceOver skips it.
struct RhythmHourScale: View {
    let columns: RhythmDayRow.Columns?

    @State private var width: CGFloat = 0

    private static let hours = [0, 6, 12, 18]

    var body: some View {
        HStack(spacing: BBTheme.Spacing.sm) {
            if let columns { Color.clear.frame(width: columns.date, height: 1) }
            ZStack(alignment: .leading) {
                ForEach(Self.hours, id: \.self) { hour in
                    Text(Self.label(hour))
                        .font(.system(size: 11, weight: .regular, design: .rounded))
                        .foregroundStyle(BBTheme.Colors.textSecondary)
                        .fixedSize()
                        .alignmentGuide(.leading) { label in
                            hour == 0 ? 0 : label.width / 2 - width * CGFloat(hour) / 24
                        }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            if let columns { Color.clear.frame(width: columns.figure, height: 1) }
        }
        .frame(height: 13)
        .accessibilityHidden(true)
    }

    static func label(_ hour: Int) -> String {
        let calendar = Calendar.current
        let date = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: AppClock.now) ?? AppClock.now
        return date.formatted(SupportedLanguage.dateFormat(locale: Date.appTimeLocale).hour())
    }
}
