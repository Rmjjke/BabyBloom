import Foundation
import SwiftData

/// The bridge from the store to the pure `WeeklySummary.Input`, shared by the
/// Dashboard (its @Query arrays) and the notification (a fetch).
extension WeeklySummary.Input {
    init(baby: Baby, feeds: [FeedingEntry], sleeps: [SleepEntry], diapers: [DiaperEntry],
         growth: [GrowthEntry], events: [CustomEvent], now: Date = AppClock.now,
         bySleepDay: Bool = DayPlanFlag.isOn) {
        // Last week and the one before, and the night the first one's Monday ends.
        let sleepsSince = WeeklySummary.week(containing: now).shifted(byWeeks: -2).start
            .addingTimeInterval(-SleepDays.lookBack)
        self.init(
            feeds: feeds.map(\.startTime),
            sleeps: sleeps.compactMap { entry in entry.endTime.map { (start: entry.startTime, end: $0) } },
            otherEntries: diapers.map(\.time) + growth.map(\.date) + events.map(\.time),
            measurements: growth.weightMeasurements(asOf: now),
            birthDate: baby.birthDate,
            correctedBirthDate: baby.correctedBirthDate,
            birthWeightKg: baby.birthWeightKg,
            isMale: baby.gender == .male,
            sleepDay: SleepDayReading.current(baby: baby, sleeps: sleeps, now: now, since: sleepsSince,
                                              on: bySleepDay))
    }

    /// For the notification, which has no view and so no @Query. Entries from
    /// three weeks back are enough for last week and the one before; sleeps
    /// from a day and a half earlier, for the night that the first Monday's
    /// morning ends. Growth is read whole, since a weighing pair can reach
    /// further back.
    @MainActor
    static func load(in context: ModelContext, now: Date,
                     bySleepDay: Bool = DayPlanFlag.isOn) -> WeeklySummary.Input? {
        var babyQuery = FetchDescriptor<Baby>(sortBy: [SortDescriptor(\.createdAt)])
        babyQuery.fetchLimit = 1
        guard let baby = (try? context.fetch(babyQuery))?.first else { return nil }
        let since = WeeklySummary.week(containing: now).shifted(byWeeks: -2).start
        let feeds = (try? context.fetch(FetchDescriptor<FeedingEntry>(
            predicate: #Predicate { $0.startTime >= since }))) ?? []
        let sleepsSince = since.addingTimeInterval(-SleepDays.lookBack)
        let sleeps = (try? context.fetch(FetchDescriptor<SleepEntry>(
            predicate: #Predicate { $0.startTime >= sleepsSince }))) ?? []
        let diapers = (try? context.fetch(FetchDescriptor<DiaperEntry>(
            predicate: #Predicate { $0.time >= since }))) ?? []
        let events = (try? context.fetch(FetchDescriptor<CustomEvent>(
            predicate: #Predicate { $0.time >= since }))) ?? []
        let growth = (try? context.fetch(FetchDescriptor<GrowthEntry>())) ?? []
        return WeeklySummary.Input(baby: baby, feeds: feeds, sleeps: sleeps, diapers: diapers,
                                   growth: growth, events: events, now: now, bySleepDay: bySleepDay)
    }
}
