import Foundation
import SwiftData

extension SleepPlanReading {
    /// What was just logged about a sleep.
    enum QuestionTime: Equatable, Sendable {
        /// `viaEarlier`: its time came from "Earlier…".
        case start(viaEarlier: Bool)
        case stop
    }

    /// The questions a stored sleep raises now, in the order they are asked.
    /// Read from the store each time, so an answer, or a change made
    /// elsewhere, drops the ones that no longer apply. Only a sleep stored
    /// as a nap raises any. Nothing here reads the hints switch.
    static func questions(about id: UUID, after time: QuestionTime, in context: ModelContext,
                          settings: SleepPlanDeviceSettings = SleepPlanDeviceSettings(), now: Date,
                          calendar: Calendar = .current) -> [SleepQuestions.Question] {
        guard let piece = piece(id, in: context), piece.type == .nap else { return [] }
        switch time {
        case .start(let viaEarlier):
            guard piece.isRunning else { return [] }
            return startQuestions(about: piece, viaEarlier: viaEarlier, in: context, settings: settings,
                                  now: now, calendar: calendar)
        case .stop:
            guard let end = piece.end else { return [] }
            return stopQuestions(about: piece, end: end, in: context, settings: settings,
                                 now: now, calendar: calendar)
        }
    }

    /// Whether the app can still bring this stopped sleep back.
    static func canContinue(_ id: UUID, in context: ModelContext, now: Date) -> Bool {
        let pieces = ((try? context.fetch(FetchDescriptor<SleepEntry>())) ?? []).map { SleepPiece($0) }
        return SleepContinue.candidate(among: pieces, now: now)?.id == id
    }

    /// By the plan as it stood at the start without this sleep, as its type
    /// was chosen.
    private static func startQuestions(about piece: SleepPiece, viaEarlier: Bool, in context: ModelContext,
                                       settings: SleepPlanDeviceSettings, now: Date,
                                       calendar: Calendar) -> [SleepQuestions.Question] {
        guard let before = SleepPlanReading(in: context, settings: settings, now: piece.start,
                                            ignoring: piece.id, calendar: calendar) else { return [] }
        let start = before.today.nowMinutes
        var questions = SleepQuestions.atStart(startMinutes: start, plan: before.plan, row: before.row,
                                               viaEarlier: viaEarlier)
        if SleepQuestions.kind(startMinutes: start, today: before.today, plan: before.plan) == .ask {
            // Read with the nap in it: it can move bedtime. A start given on
            // the next day reads its own day's plan, not the new one's.
            let time = calendar.isDate(now, inSameDayAs: piece.start) ? now : piece.start
            let with = SleepPlanReading(in: context, settings: settings, now: time, calendar: calendar)
            questions.append(.napOrNight(napBedtimeMinutes: (with ?? before).plan.bedtimeMinutes))
        }
        return questions
    }

    private static func stopQuestions(about piece: SleepPiece, end: Date, in context: ModelContext,
                                      settings: SleepPlanDeviceSettings, now: Date,
                                      calendar: Calendar) -> [SleepQuestions.Question] {
        // At its start the plan still has the length it gave this nap. A nap
        // that continues the one before it has none of its own.
        let reading = SleepPlanReading(in: context, settings: settings, now: piece.start, calendar: calendar)
        let planned = reading.flatMap { reading in
            reading.plan.naps.last {
                $0.start == reading.today.nowMinutes && $0.state != .planned && $0.state != .overdue
            }?.plannedMinutes
        }
        let questions = SleepQuestions.atStop(
            minutes: SleepQuestions.minutes(of: piece),
            crossedMidnight: !calendar.isDate(end, inSameDayAs: piece.start),
            plannedMinutes: planned, row: reading?.row, nightOnly: reading?.plan.base.isNightOnly ?? false)
        // Its other answer is "Continue Timer": without that there is
        // nothing to ask.
        guard questions.contains(.wokeEarly), !canContinue(piece.id, in: context, now: now) else { return questions }
        return questions.filter { $0 != .wokeEarly }
    }

    private static func piece(_ id: UUID, in context: ModelContext) -> SleepPiece? {
        var one = FetchDescriptor<SleepEntry>(predicate: #Predicate { $0.id == id })
        one.fetchLimit = 1
        return (try? context.fetch(one))?.first.map { SleepPiece($0) }
    }
}
