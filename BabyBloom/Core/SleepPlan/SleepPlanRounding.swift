import Foundation

/// How the plan's own numbers are shown: a planned time or a planned length
/// is an estimate, so it goes to the nearest 5 minutes and reads with "≈".
/// A logged fact is exact and never goes through here.
enum SleepPlanRounding {
    static let stepMinutes = 5

    /// Time until a planned moment, as the line under it says it.
    enum Left: Equatable, Sendable {
        /// Under 5 minutes: a number that small would only flicker.
        case soon
        case minutes(Int)
    }

    /// To the nearest 5 minutes, halves up (2 down, 3 up).
    static func rounded(_ minutes: Int) -> Int {
        SleepUsualTable.rounded(Double(minutes), to: stepMinutes)
    }

    /// `nil` once the moment has come.
    static func timeLeft(_ minutes: Int) -> Left? {
        guard minutes > 0 else { return nil }
        return minutes < stepMinutes ? .soon : .minutes(rounded(minutes))
    }

    /// How far past the plan, or `nil` while under 5 minutes: a few minutes
    /// late is on time for a baby.
    static func pastPlan(_ minutes: Int) -> Int? {
        minutes < stepMinutes ? nil : rounded(minutes)
    }
}
