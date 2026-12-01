import Foundation

/// Day or night by itself when a sleep starts, and the questions a record
/// that looks wrong raises. Pure: the plan, the night the records left and
/// the age's row.
enum SleepQuestions {
    /// What a new sleep is logged as.
    enum Kind: Equatable, Sendable {
        case nap
        case night
        /// Neither is clear: the parent picks; each answer names the bedtime it leads to.
        case ask(napBedtimeMinutes: Int, nightBedtimeMinutes: Int)
    }

    enum Question: Equatable, Sendable {
        /// The nap began well after the plan said: maybe the parent logs it late.
        case fellAsleepEarlier(plannedStartMinutes: Int)
        /// Much longer than planned, or than any usual nap.
        case confirmWake
        /// Much shorter than planned, or than a nap that counts.
        case wokeEarly
        /// The nap went past midnight: it was probably the night.
        case logAsNight
    }

    /// A nap this many minutes past its plan asks whether the wake was logged right.
    static let longerByMinutes = 15
    /// A nap under this share of its plan asks whether the baby woke early.
    static let shorterShare = 0.6
    /// From this long before bedtime a sleep is the night.
    static let nightLeadMinutes = 60

    /// - Parameter startMinutes: from today's midnight.
    static func kind(startMinutes start: Int, today: SleepToday, plan: SleepDayPlan) -> Kind {
        if today.joinsNight(startMinutes: start) { return .night }
        let napSlots = plan.naps.filter { $0.state == .planned || $0.state == .overdue }
        if napSlots.contains(where: { $0.start <= start && start < $0.end }) { return .nap }
        if start >= plan.bedtimeMinutes - nightLeadMinutes { return .night }
        // The question is for the evening gap only: after the last planned
        // nap and before the hour before bedtime. A day with no naps never asks.
        if let lastEnd = plan.naps.map(\.end).max(), start < lastEnd { return .nap }
        if plan.base.isNightOnly { return .nap }
        return .ask(napBedtimeMinutes: plan.bedtimeMinutes, nightBedtimeMinutes: start)
    }

    /// When a nap starts.
    /// - Parameter viaEarlier: the parent already picked the time with "Earlier…".
    static func atStart(startMinutes start: Int, plan: SleepDayPlan, row: SleepUsualRow?,
                        viaEarlier: Bool) -> [Question] {
        guard !viaEarlier, let row,
              case .nap(let planned, _)? = plan.nextSleep, start - planned > row.lateStart else { return [] }
        return [.fellAsleepEarlier(plannedStartMinutes: planned)]
    }

    /// When a nap stops; two can apply.
    /// - Parameters:
    ///   - startMinutes, endMinutes: from the start day's midnight, so an end
    ///     past midnight is 1440 or more.
    ///   - plannedMinutes: the nap's planned length, `nil` for a nap the plan had not.
    static func atStop(startMinutes start: Int, endMinutes end: Int, plannedMinutes: Int?,
                       row: SleepUsualRow?) -> [Question] {
        guard let row else { return end >= 1440 ? [.logAsNight] : [] }
        let length = end - start
        var questions: [Question] = []
        if plannedMinutes.map({ length - $0 >= longerByMinutes }) == true || length > row.longestNap {
            questions.append(.confirmWake)
        } else if length < row.shortNap
                    || plannedMinutes.map({ Double(length) < shorterShare * Double($0) }) == true {
            questions.append(.wokeEarly)
        }
        if end >= 1440 { questions.append(.logAsNight) }
        return questions
    }
}
