import Foundation

/// Where the age's shortest wake window comes from. One source, so the night
/// join reads the same value in the app and in the widget.
protocol SleepWakeWindows: Sendable {
    func shortestWakeWindow(correctedAgeMonths: Int) -> TimeInterval
}

enum SleepWakeWindowsSource {
    /// Provisional until the plan engine reads the age table in code;
    /// swapping this one value moves every reader.
    static let current: any SleepWakeWindows = ProvisionalSleepWakeWindows()
}

/// The age table's "shortest" column at its anchor months, straight lines
/// between them, the last row held beyond 36 months.
struct ProvisionalSleepWakeWindows: SleepWakeWindows {
    /// (month, minutes)
    static let anchors: [(month: Int, minutes: Int)] = [
        (0, 40), (1, 45), (2, 60), (3, 75), (4, 90), (6, 105),
        (9, 135), (12, 165), (18, 180), (24, 270), (36, 285),
    ]

    func shortestWakeWindow(correctedAgeMonths: Int) -> TimeInterval {
        let anchors = Self.anchors
        let month = max(0, correctedAgeMonths)
        guard let upper = anchors.firstIndex(where: { $0.month >= month }) else {
            return TimeInterval(anchors[anchors.count - 1].minutes * 60)
        }
        let high = anchors[upper]
        guard high.month != month, upper > 0 else { return TimeInterval(high.minutes * 60) }
        let low = anchors[upper - 1]
        let share = Double(month - low.month) / Double(high.month - low.month)
        let minutes = (Double(low.minutes) + share * Double(high.minutes - low.minutes)).rounded()
        return minutes * 60
    }
}

extension SleepJoinRule {
    /// The rule for a schedule at a corrected age.
    init(schedule: SleepSchedule, correctedAgeMonths: Int,
         windows: any SleepWakeWindows = SleepWakeWindowsSource.current) {
        self.init(minWakeWindow: windows.shortestWakeWindow(correctedAgeMonths: correctedAgeMonths),
                  scheduleWakeMinutes: schedule.wakeMinutes)
    }
}

extension Baby {
    /// The night join for this baby today: its age's window, its wake time.
    var sleepJoinRule: SleepJoinRule {
        SleepJoinRule(schedule: sleepSchedule, correctedAgeMonths: correctedAgeMonths)
    }
}
