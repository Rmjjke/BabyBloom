import SwiftUI

extension SleepTrends.Period: BBFilterOption {
    var word: String {
        switch self {
        case .week: "filter.week".l
        case .month: "filter.month".l
        case .sixMonths: "rhythm.trends.period_6m".l
        case .year: "filter.year".l
        }
    }

    var identifier: String? { "rhythm.trends.period.\(rawValue)" }
}

/// Trends: for a Premium parent the period picker, the caption and the five
/// charts (or the card that says there are not enough full days yet); for a
/// free or lapsed parent one locked card; nothing while the entitlement is
/// not known, so neither the lock nor a figure flashes.
struct RhythmTrendsView: View {
    let premium: Bool?
    /// The dates every period reads; nil until the first read.
    let history: [DayRhythm.Day]?
    /// The corrected age of a date, for a band the history has no date for.
    let month: (Date) -> Int
    let onUnlock: () -> Void

    /// A setting of this device, never part of the baby's records.
    @AppStorage(SleepTrends.Period.storageKey) private var period: SleepTrends.Period = .initial
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .top) {
            switch premium {
            case false?:
                BBLockedCard(title: "rhythm.trends.name".l, teaser: "rhythm.trends.locked_teaser".l,
                             onUnlock: onUnlock)
                    .accessibilityIdentifier("rhythm.trends.locked")
                    .transition(.opacity)
            case true?:
                trends.transition(.opacity)
            case nil:
                EmptyView()
            }
        }
        // A purchase or a restore brings the charts in without a relaunch.
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: premium)
    }

    private var trends: some View {
        VStack(alignment: .leading, spacing: 0) {
            BBHistoryFilterPicker(options: SleepTrends.Period.allCases, selected: $period)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("rhythm.trends.period")
            Text("rhythm.trends.caption".l)
                .font(BBTheme.Typography.scaled(13, relativeTo: .footnote, weight: .regular))
                .foregroundStyle(BBTheme.Colors.textSecondary)
                .wordFitTypesetting()
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, BBTheme.Spacing.sm)
                .accessibilityIdentifier("rhythm.trends.caption")
            if let history {
                cards(SleepTrends.read(history, period: period, today: AppClock.now, calendar: .current,
                                       month: month))
                    .padding(.top, BBTheme.Spacing.md)
                    .id(period)
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: period)
        // The charts only: a locked card is reported by its tap.
        .onChange(of: period, initial: true) { _, period in DayPlanUsage.record(.trendsSeen(.init(period))) }
    }

    @ViewBuilder
    private func cards(_ reading: SleepTrends.Reading) -> some View {
        switch reading {
        case .notEnough(let fullDays):
            VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
                Text("rhythm.not_enough_title".l)
                    .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .semibold))
                    .foregroundStyle(BBTheme.Colors.textPrimary)
                Text(PluralFamily.rhythmTrendsNotEnoughBody.text(SleepTrends.minFullDaysPerPeriod - fullDays))
                    .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular))
                    .foregroundStyle(BBTheme.Colors.textSecondary)
            }
            .wordFitTypesetting()
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .bbCard()
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("rhythm.trends.not_enough")
        case .cards(let cards):
            VStack(spacing: BBTheme.Spacing.md) {
                ForEach(cards, id: \.metric) { card in
                    BBTrendChart(card: card, period: period)
                        .accessibilityElement(children: .contain)
                        .accessibilityIdentifier("rhythm.trends.\(card.metric.rawValue)")
                }
            }
        }
    }
}
