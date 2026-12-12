import Foundation
import SwiftData

/// The day's plan for the first baby, read at one moment from the store and
/// this phone's "Put down now". Home's card and notice, the reminders, the
/// type a new sleep gets and the running sleep's title all read it here, so
/// they cannot disagree.
struct SleepPlanReading {
    let baby: Baby
    /// The corrected age in months at that moment.
    let month: Int
    let row: SleepUsualRow?
    let schedule: SleepSchedule
    let today: SleepToday
    let plan: SleepDayPlan
    /// The sleep with a timer: the newest without an end. `today` also counts
    /// as running one whose end is ahead of the clock, and it has no timer.
    let running: SleepPiece?
    /// The stopped sleep "Continue Timer" would bring back.
    let continuable: SleepPiece?
    /// The day that ended, while its night lasts.
    let summary: SleepDaySummary?
    /// Which plan the day follows: the table's while the parent has a nap
    /// time fixed, whatever the switch and Premium say, so the fit, its
    /// strip and mark and the hints that read history pause with it.
    let mode: SleepPlanMode
    /// The baby's fit, which every plan of the reading is laid with: nil in
    /// the table's mode and before the first full day.
    let fit: SleepFit?
    /// What the parent is told about the fit; nil in the table's mode.
    let fitStatus: SleepFitStatus?
    /// Tomorrow's plan, one value for the plan screen's "Tomorrow" and for
    /// tomorrow's reminders: the base plan at tomorrow's age, laid with the
    /// fit as it stands now. Nothing logged today carries over, so the next
    /// morning's plan may differ from it.
    let tomorrow: SleepBasePlan

    /// The plan screen shows tomorrow's plan from noon by the clock.
    static let tomorrowShownFromMinutes = 12 * 60

    var showsTomorrow: Bool { today.nowMinutes >= Self.tomorrowShownFromMinutes }

    /// nil before there is a baby.
    /// - Parameter ignored: a sleep read as if it were not logged.
    init?(in context: ModelContext, settings: SleepPlanDeviceSettings = SleepPlanDeviceSettings(),
          mode: SleepPlanMode = SleepPlanModeSource.shared.mode, now: Date,
          ignoring ignored: UUID? = nil, calendar: Calendar = .current) {
        var first = FetchDescriptor<Baby>(sortBy: [SortDescriptor(\.createdAt)])
        first.fetchLimit = 1
        guard let baby = (try? context.fetch(first))?.first else { return nil }

        let since = calendar.startOfDay(for: now).addingTimeInterval(-SleepDays.lookBack)
        let recent = FetchDescriptor<SleepEntry>(predicate: #Predicate { $0.startTime >= since || $0.endTime == nil })
        // Every sleep, as the screens count them: the app keeps one baby.
        let entries = ((try? context.fetch(recent)) ?? []).filter { $0.id != ignored }
        // The oldest record tells a first day from a day with history. One
        // with no length is not a sleep, as `SleepToday.hold` reads it, so a
        // lone one leaves no record at all. Fetched a few at a time, since
        // the store cannot compare the two times by the clock minute.
        var oldest = FetchDescriptor<SleepEntry>(sortBy: [SortDescriptor(\.startTime)])
        oldest.fetchLimit = 4
        var earliest: SleepPiece?
        while earliest == nil, let batch = try? context.fetch(oldest), !batch.isEmpty {
            earliest = batch.filter { $0.id != ignored }.map(SleepPiece.init).first { !SleepToday.hasNoLength($0) }
            oldest.fetchOffset = (oldest.fetchOffset ?? 0) + batch.count
        }

        self.baby = baby
        running = entries.filter(\.isActive).max { $0.startTime < $1.startTime }.map(SleepPiece.init)
        continuable = SleepContinue.candidate(among: entries.map(SleepPiece.init), now: now)
        // One age for all three, `now`'s: today's would mix two ages when
        // `now` is before a month's birthday.
        month = SleepUsualTable.correctedAgeMonths(birthDate: baby.birthDate,
                                                   gestationalWeeks: baby.gestationalWeeks, now: now)
        row = SleepUsualTable.row(month: month)
        schedule = baby.sleepSchedule(correctedAgeMonths: month)
        let mode: SleepPlanMode = schedule.hasFixedTimes ? .table : mode
        self.mode = mode
        fit = SleepFitSource.fit(mode: mode, in: context, baby: baby, recent: (entries, since), ignoring: ignored,
                                 now: now, calendar: calendar)
        tomorrow = Self.tomorrow(after: calendar.startOfDay(for: now), baby: baby, fit: fit, calendar: calendar)
        let base = SleepBasePlan.make(row: row, schedule: schedule, fit: fit)
        fitStatus = mode == .fitted
            ? SleepFitStatus(fullDays: fit?.fullDays ?? 0,
                             differsFromTable: base != SleepBasePlan.make(row: row, schedule: schedule))
            : nil
        let pieces = entries.map(SleepPiece.init)
        let rule = SleepJoinRule(schedule: schedule, correctedAgeMonths: month)
        today = SleepToday.read(pieces: pieces, earliest: earliest, rule: rule, expectedNaps: base.napCount,
                                putDown: settings.putDown(at: now, calendar: calendar),
                                now: now, calendar: calendar)
        plan = SleepDayPlan.make(row: row, schedule: schedule, fit: fit, facts: today.facts, now: today.nowMinutes)
        summary = SleepDaySummary.read(pieces: pieces, earliest: earliest, row: row, schedule: schedule, fit: fit,
                                       rule: rule, expectedNaps: base.napCount, now: now, calendar: calendar)
    }

    /// The age is read at tomorrow's noon: a month's birthday tomorrow takes
    /// both the new row and the schedule's defaults at the new age.
    static func tomorrow(after day: Date, baby: Baby, fit: SleepFit?, calendar: Calendar) -> SleepBasePlan {
        let noon = calendar.date(byAdding: .hour, value: 36, to: calendar.startOfDay(for: day)) ?? day
        let month = SleepUsualTable.correctedAgeMonths(birthDate: baby.birthDate,
                                                       gestationalWeeks: baby.gestationalWeeks, now: noon)
        return SleepBasePlan.make(row: SleepUsualTable.row(month: month),
                                  schedule: baby.sleepSchedule(correctedAgeMonths: month), fit: fit)
    }

    /// What a sleep that begins at `start` is logged as. The plan is read as
    /// it stood then: by now's, any time before this morning's edge is the
    /// night, yesterday afternoon's too. Where neither type is clear, a nap.
    static func startType(at start: Date, in context: ModelContext,
                          calendar: Calendar = .current) -> SleepEntry.SleepType {
        guard let reading = SleepPlanReading(in: context, now: start, calendar: calendar) else { return .nap }
        switch SleepQuestions.kind(startMinutes: reading.today.nowMinutes, today: reading.today,
                                   plan: reading.plan) {
        case .night: return .night
        case .nap, .ask: return .nap
        }
    }

    /// The running sleep is a piece the night joined after its morning edge.
    var isNightContinuing: Bool {
        if case .night(_, let topUp)? = today.running { return topUp }
        return false
    }
}
