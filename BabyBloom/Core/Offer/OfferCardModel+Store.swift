import Foundation

extension OfferCardModel.Input {
    init(baby: Baby, feeds: [FeedingEntry], sleeps: [SleepEntry], diapers: [DiaperEntry],
         growth: [GrowthEntry], events: [CustomEvent], onboardingEndedAt: Date, now: Date,
         bySleepDay: Bool = DayPlanFlag.isOn) {
        self.init(
            feeds: feeds.map(\.startTime),
            sleeps: sleeps.map { (start: $0.startTime, end: $0.endTime) },
            diapers: diapers.map(\.time),
            events: events.map(\.time),
            growthDates: growth.map(\.date),
            weighings: growth.weightMeasurements(asOf: now),
            babyName: baby.name,
            isMale: baby.gender == .male,
            correctedBirthDate: baby.correctedBirthDate,
            onboardingEndedAt: onboardingEndedAt,
            now: now,
            sleepDay: SleepDayReading.current(baby: baby, sleeps: sleeps, now: now,
                                              since: Self.sleepsSince(now: now), on: bySleepDay))
    }

    /// The month card's 28 days (the longest window a card reads), and the
    /// night its first morning ends.
    private static func sleepsSince(now: Date) -> Date {
        Calendar.current.startOfDay(for: now)
            .addingTimeInterval(-Double(OfferRule.monthReportDays) * 86_400 - SleepDays.lookBack)
    }
}
