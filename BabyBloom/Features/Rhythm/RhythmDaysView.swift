import SwiftUI

/// Days: the key line, then the dates in month groups, newest first, then the
/// locked history row or the end line. A row opens nothing.
struct RhythmDaysView: View {
    let reading: SleepDayFeed.Reading
    let onUnlock: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var column: CGFloat = 0

    /// A column this wide takes the one-line row, below AX1.
    static let wideColumn: CGFloat = 400

    private var wide: Bool { column >= Self.wideColumn && !dynamicTypeSize.isAccessibilitySize }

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
            RhythmHourScale(wide: wide)
                .padding(.bottom, BBTheme.Spacing.sm)
            ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                if index > 0 { Divider() }
                RhythmDayRow(row: row, today: today, wide: wide)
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
    let wide: Bool

    @State private var width: CGFloat = 0

    private static let hours = [0, 6, 12, 18]

    var body: some View {
        HStack(spacing: BBTheme.Spacing.sm) {
            if wide { Color.clear.frame(width: RhythmDayRow.dateColumn, height: 1) }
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
            if wide { Color.clear.frame(width: RhythmDayRow.figureColumn, height: 1) }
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
