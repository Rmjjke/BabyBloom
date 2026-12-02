import Foundation

extension FeedingLine {
    /// The forecast's time with "≈", rounded to 5 min as every planned time
    /// on Home is; the last feeding's time is exact, a fact.
    var text: SleepCardContent.Value {
        switch self {
        case .next(let date):
            return .init(label: "nextsleep.next_feeding".l, value: SleepPlanText.plannedTime(Self.minutes(date)))
        case .last(let date):
            return .init(label: "nextsleep.last_feeding".l, value: SpokenText(SleepPlanText.clock(date)))
        }
    }

    /// Minutes after midnight to the nearest one, so the rounding to 5 min
    /// starts from the forecast itself.
    private static func minutes(_ date: Date) -> Int {
        let parts = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
        return (parts.hour ?? 0) * 60 + (parts.minute ?? 0) + ((parts.second ?? 0) >= 30 ? 1 : 0)
    }
}
