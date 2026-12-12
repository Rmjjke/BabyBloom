import Foundation

/// A span of whole minutes as every screen, the widget and the export write
/// it: «45 min», «1 h», «1 h 15 min». Whole hours drop the minutes. Glued, so
/// a number never leaves its unit. Each caller turns its seconds into minutes
/// its own way (a clock floors, a countdown rounds up, a weekly figure
/// rounds); seconds show only under a minute and on a running timer, which
/// have their own formats.
enum DurationText {
    static func minutes(_ minutes: Int) -> String {
        let minutes = max(0, minutes)
        let text: String
        if minutes < 60 {
            text = String(format: "duration.min_only".l, minutes)
        } else {
            let hours = minutes / 60, rest = minutes % 60
            text = rest == 0
                ? String(format: "duration.h_only".l, hours)
                : String(format: "duration.h_min".l, hours, rest)
        }
        return text.gluingNumbersToUnits
    }

    /// A length that has passed, as every screen and the widget write it.
    static func elapsed(_ seconds: TimeInterval) -> String {
        minutes(wholeMinutes(seconds))
    }

    /// To the millisecond first, then floored to the minute, as a clock
    /// counts. A total carried in hours lands a hair off a whole second, and
    /// rounding only to the second read 119.8 s as «2 min» on Home beside
    /// «1 min» on the Sleep tab.
    static func wholeMinutes(_ seconds: TimeInterval) -> Int {
        Int((seconds * 1000).rounded()) / 60_000
    }
}
