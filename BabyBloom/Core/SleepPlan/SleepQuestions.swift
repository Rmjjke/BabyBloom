import Foundation

/// Day or night by itself when a sleep starts, and the questions a record
/// that looks wrong raises. Pure: the plan, the night the records left and
/// the age's row.
enum SleepQuestions {
    /// What a new sleep is logged as.
    enum Kind: Equatable, Sendable {
        case nap
        case night
        /// Neither is clear: it is logged as a nap and the parent is asked.
        case ask
    }

    /// Why a long nap's wake time is checked; over the plan comes first.
    enum LongNap: Equatable, Sendable {
        case overPlan
        case overLongest
        /// Over any usual nap on a day with no nap in its plan: nothing of
        /// the plan starts from the wake.
        case overLongestNightOnly
    }

    enum Question: Equatable, Sendable {
        /// The nap began well after the plan said: maybe the parent logs it late.
        case fellAsleepEarlier(plannedStartMinutes: Int)
        /// A start in the evening gap. The bedtime is the one the plan has
        /// with this sleep as a nap; as the night, bedtime is its start.
        case napOrNight(napBedtimeMinutes: Int)
        /// Much longer than planned, or than any usual nap.
        case confirmWake(LongNap)
        /// Much shorter than planned, or than a nap that counts.
        case wokeEarly
        /// The nap went past midnight: it was probably the night.
        case logAsNight

        /// Which question it is, whatever its numbers. The raw values are in
        /// the sheet's identifiers.
        enum Topic: String, Sendable {
            case start, type, wake, early, midnight
        }

        var topic: Topic {
            switch self {
            case .fellAsleepEarlier: return .start
            case .napOrNight: return .type
            case .confirmWake: return .wake
            case .wokeEarly: return .early
            case .logAsNight: return .midnight
            }
        }
    }

    /// A nap this many minutes past its plan asks whether the wake was logged right.
    static let longerByMinutes = 15
    /// A nap under this share of its plan asks whether the baby woke early.
    static let shorterShare = 0.6
    /// From this long before the schedule's bedtime a sleep is the night.
    static let nightLeadMinutes = 60

    /// - Parameter startMinutes: from today's midnight.
    static func kind(startMinutes start: Int, today: SleepToday, plan: SleepDayPlan) -> Kind {
        if today.joinsNight(startMinutes: start) { return .night }
        let napSlots = plan.naps.filter { $0.state == .planned || $0.state == .overdue }
        if napSlots.contains(where: { $0.start <= start && start < $0.end }) { return .nap }
        // The schedule's bedtime, not the plan's: one the day moved earlier
        // would turn a late nap into the night without asking.
        if start >= plan.scheduleBedtimeMinutes - nightLeadMinutes { return .night }
        // The question is for the evening gap only: after the last nap slot
        // and before the hour before bedtime. A nap that ended early keeps
        // its slot to the planned end, up to that hour. A day with no naps
        // never asks.
        let slotEnds = plan.naps.map { max($0.end, $0.start + ($0.plannedMinutes ?? 0)) }
        if let lastEnd = slotEnds.max(), start < lastEnd { return .nap }
        return plan.base.isNightOnly ? .nap : .ask
    }

    /// When a nap starts.
    /// - Parameter viaEarlier: the parent already picked the time with "Earlier…".
    static func atStart(startMinutes start: Int, plan: SleepDayPlan, row: SleepUsualRow?,
                        viaEarlier: Bool) -> [Question] {
        guard !viaEarlier, let row,
              case .nap(let planned, _)? = plan.nextSleep, start - planned > row.lateStart else { return [] }
        return [.fellAsleepEarlier(plannedStartMinutes: planned)]
    }

    /// A stopped sleep's length as the records show it. Not the difference
    /// of two clock times: they are an hour off when the clocks change.
    static func minutes(of piece: SleepPiece) -> Int {
        Int((piece.end ?? piece.start).timeIntervalSince(piece.start)) / 60
    }

    /// When a nap stops; two can apply.
    /// - Parameters:
    ///   - minutes: its length, as `minutes(of:)` counts it.
    ///   - plannedMinutes: the nap's planned length, `nil` for a nap the plan had not.
    ///   - nightOnly: the day's plan has no nap.
    static func atStop(minutes: Int, crossedMidnight: Bool, plannedMinutes: Int?,
                       row: SleepUsualRow?, nightOnly: Bool = false) -> [Question] {
        var questions: [Question] = []
        if let row {
            if let plannedMinutes, minutes - plannedMinutes >= longerByMinutes {
                questions.append(.confirmWake(.overPlan))
            } else if minutes > row.longestNap {
                questions.append(.confirmWake(nightOnly ? .overLongestNightOnly : .overLongest))
            } else if minutes < row.shortNap
                        || plannedMinutes.map({ Double(minutes) < shorterShare * Double($0) }) == true {
                questions.append(.wokeEarly)
            }
        }
        if crossedMidnight { questions.append(.logAsNight) }
        return questions
    }
}
