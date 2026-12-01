import Foundation

/// Where the age's shortest wake window comes from. One source, so the night
/// join reads the same value in the app and in the widget.
protocol SleepWakeWindows: Sendable {
    func shortestWakeWindow(correctedAgeMonths: Int) -> TimeInterval
}

enum SleepWakeWindowsSource {
    static let current: any SleepWakeWindows = TableSleepWakeWindows()
}

/// The usual-sleep table's shortest window for the month; past the table
/// the last row holds (the join's gap is capped well below it anyway).
struct TableSleepWakeWindows: SleepWakeWindows {
    func shortestWakeWindow(correctedAgeMonths: Int) -> TimeInterval {
        let row = SleepUsualTable.row(month: min(correctedAgeMonths, SleepUsualTable.lastMonth))!
        return TimeInterval(row.shortestWindow * 60)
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
