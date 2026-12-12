import Foundation

/// What "How the Plan Works" names, one step each, in the sheet's order.
/// Each step is something the plan really does; the last is the line that
/// the plan is a guide, which is no step of the engine and always closes it.
///
/// Kept beside the engine so a step the engine loses is a step this list
/// has to lose too: `trace` says which of them shaped one reading.
enum SleepPlanStep: String, CaseIterable, Sendable {
    case times
    case age
    case naps
    /// The fit to the baby's last full days: only while the plan is fitted.
    case fitted
    case daySleep = "day_sleep"
    case records
    case bedtime
    case carryOver = "carry_over"
    case earlier
    case rounding
    case sources
    /// The feeding estimate: not the sleep plan, and the sheet says so.
    case feeding
    case guide

    /// The steps the sleep plan's engine takes; the feeding estimate and the
    /// guide line are not among them.
    /// The fit is one too, but only in the fitted mode, which `trace` (a
    /// reading of the table's engine) never sees.
    static let engineSteps: Set<SleepPlanStep> = Set(allCases).subtracting([.feeding, .guide, .fitted])

    var titleKey: String { "dayplan.how.\(rawValue)_title" }

    var bodyKey: String {
        switch self {
        case .records, .bedtime: return "dayplan.how.\(rawValue)_body_fmt"
        default: return "dayplan.how.\(rawValue)_body"
        }
    }

    /// The steps that took effect in one reading, read from what the engine
    /// was given and what it gave back.
    /// - Parameters:
    ///   - row: the age's row the plan was made with; nil past the table.
    static func trace(row: SleepUsualRow?, facts: SleepDayFacts, plan: SleepDayPlan) -> Set<SleepPlanStep> {
        // The schedule's times and the rounding of what is planned hold for
        // every plan: bedtime is always a planned value.
        var steps: Set<SleepPlanStep> = [.times, .rounding]
        if row != nil { steps.formUnion([.age, .naps, .sources]) }
        if !plan.base.isNightOnly { steps.insert(.daySleep) }
        if facts.history != .noRecord {
            // Whether earlier days are logged decides the first day's windows.
            steps.insert(.earlier)
            if facts.wakeMinutes != nil || !facts.naps.isEmpty { steps.insert(.records) }
        }
        if plan.earlyBedtime != nil || plan.bedtimeMinutes < plan.scheduleBedtimeMinutes { steps.insert(.bedtime) }
        if plan.carryOverMinutes > 0 || plan.addedDaySleepMinutes > 0 { steps.insert(.carryOver) }
        return steps
    }
}
