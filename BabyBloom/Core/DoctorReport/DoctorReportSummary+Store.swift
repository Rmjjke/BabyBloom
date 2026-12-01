import Foundation
import SwiftData

/// The bridge from the store to the pure `DoctorReportSummary.Input`, as
/// `WeeklySummary+Store` is for the weekly card.
///
/// It maps and nothing else: running timers, the period edges and the
/// future-date horizon are rules of `make`, so the screen and the PDF can
/// never filter one way here and another there.
extension DoctorReportSummary.Input {
    init(baby: Baby, feeds: [FeedingEntry], sleeps: [SleepEntry], diapers: [DiaperEntry],
         growth: [GrowthEntry], events: [CustomEvent] = [], bySleepDay: Bool = DayPlanFlag.isOn) {
        self.init(
            feeds: feeds.map { Feed(start: $0.startTime, end: $0.endTime, type: $0.type, volumeML: $0.volumeML) },
            sleeps: sleeps.map { Sleep(start: $0.startTime, end: $0.endTime, type: $0.type) },
            diapers: diapers.map { Diaper(time: $0.time, type: $0.type, color: $0.color) },
            growth: growth.map {
                Growth(date: $0.date, weightKg: $0.weightKg, heightCm: $0.heightCm,
                       headCm: $0.headCircumferenceCm)
            },
            doses: events.filter { $0.type == .medication && !$0.isDeleted }.map {
                Dose(time: $0.time, name: $0.medicationName, doseText: $0.medicationDose,
                     medicineID: $0.medicine?.id, medicineName: $0.medicine?.name)
            },
            birthDate: baby.birthDate,
            correctedBirthDate: baby.correctedBirthDate,
            birthWeightKg: baby.birthWeightKg,
            isMale: baby.gender == .male,
            sleepRule: bySleepDay ? baby.sleepJoinRule : nil)
    }

    /// The rows a period reads, for `ReportDataSection`'s queries and `load`
    /// alike: feeds, diapers and events from the start, sleeps from 36 h before it (no
    /// sleep is longer than a day and a half). A night that crosses the start
    /// counts by its part inside; read by sleep day it counts whole on its
    /// morning, so the 36 h also hold the evening it began. Growth is read whole.
    static func window(periodStart: Date) -> (from: Date, sleepsFrom: Date) {
        (periodStart, periodStart.addingTimeInterval(-36 * 3600))
    }

    /// For the share button, which has no view of its own to hold @Query.
    @MainActor
    static func load(baby: Baby, periodStart: Date, in context: ModelContext) -> DoctorReportSummary.Input {
        let (start, sleepsFrom) = window(periodStart: periodStart)
        let feeds = (try? context.fetch(FetchDescriptor<FeedingEntry>(
            predicate: #Predicate { $0.startTime >= start }))) ?? []
        let sleeps = (try? context.fetch(FetchDescriptor<SleepEntry>(
            predicate: #Predicate { $0.startTime >= sleepsFrom }))) ?? []
        let diapers = (try? context.fetch(FetchDescriptor<DiaperEntry>(
            predicate: #Predicate { $0.time >= start }))) ?? []
        let growth = (try? context.fetch(FetchDescriptor<GrowthEntry>())) ?? []
        let events = (try? context.fetch(FetchDescriptor<CustomEvent>(
            predicate: #Predicate { $0.time >= start }))) ?? []
        return DoctorReportSummary.Input(baby: baby, feeds: feeds, sleeps: sleeps,
                                         diapers: diapers, growth: growth, events: events)
    }
}
