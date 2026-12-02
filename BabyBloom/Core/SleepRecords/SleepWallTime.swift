import Foundation

/// A time as a form shows it: a day, an hour and a minute on the wall clock.
///
/// A `Date` cannot hold a time the clocks skip: a picker in the local zone
/// has already moved 02:30 to 03:30 by the time the form reads it, so a save
/// could never refuse it. The value is therefore laid on GMT, which skips
/// nothing. Its picker runs in GMT too, and the local time is worked out on
/// save.
struct SleepWallTime: Equatable, Sendable {
    /// The wall clock read as a GMT date: what the picker is bound to.
    var shown: Date

    private let stored: Date
    private let storedShown: Date

    init(_ date: Date, timeZone: TimeZone = .current) {
        let shown = Self.shown(date, timeZone: timeZone)
        self.shown = shown
        stored = date
        storedShown = shown
    }

    /// The dates that read as this wall time: none for a time the clocks skip,
    /// two in an hour they repeat. The stored date's side of the change comes
    /// first, so a time moved within such an hour stays in its pass. An
    /// untouched value is the stored date alone, with its seconds and its pass,
    /// neither of which the wall clock can tell.
    func candidates(in timeZone: TimeZone) -> [Date] {
        guard shown != storedShown else { return [stored] }
        let wall = Self.shown(shown, timeZone: Self.gmt)
        // A day away is past the change on either side, wherever the zone is.
        let offsets = Set([-86_400, 86_400].map { timeZone.secondsFromGMT(for: wall + $0) })
        let dates = offsets.map { wall - TimeInterval($0) }
            .filter { Self.shown($0, timeZone: timeZone) == wall }
            .sorted()
        let storedOffset = timeZone.secondsFromGMT(for: stored)
        let isStoredSide = { (date: Date) in timeZone.secondsFromGMT(for: date) == storedOffset }
        return dates.filter(isStoredSide) + dates.filter { !isStoredSide($0) }
    }

    /// `date`'s wall clock in `timeZone`, as a GMT date. Also a picker's limit.
    static func shown(_ date: Date, timeZone: TimeZone = .current) -> Date {
        let parts = calendar(timeZone).dateComponents(fields, from: date)
        return calendar(gmt).date(from: parts) ?? date
    }

    static let gmt = TimeZone(secondsFromGMT: 0)!

    private static let fields: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute]

    /// Gregorian whatever the device counts in: the parts cross between two
    /// calendars, and a year of an era would not survive it.
    private static func calendar(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }
}
