import Foundation

/// The plan at a new age: at a few fixed ages the parent is told what changed
/// against the plan they last saw. Pure; where the last age is kept is the
/// device settings' business.
struct SleepNewAge: Equatable, Sendable {
    /// The ages, in corrected months, where the plan's shape usually changes.
    static let ages = [3, 4, 6, 12, 18, 24]

    /// What the parent compares: the plan's shape, as it would be shown.
    struct Summary: Equatable, Sendable {
        let napCount: Int
        let daySleepMinutes: Int
        let longestWindowMinutes: Int
    }

    /// The age crossed; several crossed at once give the highest.
    let month: Int
    /// The plan at the age of the previous message (or of the first plan).
    let before: Summary
    let now: Summary
    /// Whether anything differs once both are rounded as shown.
    let changed: Bool
    /// The bedtime that fits the new age when the schedule no longer does.
    let moveBedtimeTo: Int?

    /// `nil` with no reference yet (the first plan sets it) or no age
    /// crossed since it.
    /// - Parameter schedule: the baby's schedule at an age. Each plan takes
    ///   its own: default times, and how a stored 0 reads, change with it.
    static func step(referenceMonth: Int?, currentMonth: Int,
                     schedule: (_ month: Int) -> SleepSchedule) -> SleepNewAge? {
        guard let reference = referenceMonth,
              let month = ages.last(where: { $0 > reference && $0 <= currentMonth }),
              let todayRow = SleepUsualTable.row(month: currentMonth),
              let referenceRow = SleepUsualTable.row(month: reference) else { return nil }
        let today = schedule(currentMonth)
        let before = summary(row: referenceRow, schedule: schedule(reference))
        let now = summary(row: todayRow, schedule: today)
        let misfit = SleepScheduleFit.check(row: todayRow, schedule: today)
        return SleepNewAge(month: month, before: before, now: now, changed: before != now,
                           moveBedtimeTo: misfit?.fixBedtimeMinutes)
    }

    private static func summary(row: SleepUsualRow, schedule: SleepSchedule) -> Summary {
        let plan = SleepBasePlan.make(row: row, schedule: schedule)
        return Summary(napCount: plan.napCount,
                       daySleepMinutes: SleepPlanRounding.rounded(plan.daySleepMinutes),
                       longestWindowMinutes: SleepPlanRounding.rounded(plan.windows.map(\.minutes).max() ?? 0))
    }
}
