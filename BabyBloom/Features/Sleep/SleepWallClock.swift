import SwiftUI

extension View {
    /// Counts the pickers inside in GMT, for a selection counted in GMT, such
    /// as `SleepWallTime.shown`. The calendar carries a zone of its own, so both
    /// are set; the rest of the app's calendar (its locale) stays.
    func sleepWallClock() -> some View {
        modifier(SleepWallClock())
    }
}

private struct SleepWallClock: ViewModifier {
    @Environment(\.calendar) private var calendar

    func body(content: Content) -> some View {
        var wall = calendar
        wall.timeZone = SleepWallTime.gmt
        return content
            .environment(\.calendar, wall)
            .environment(\.timeZone, SleepWallTime.gmt)
    }
}
