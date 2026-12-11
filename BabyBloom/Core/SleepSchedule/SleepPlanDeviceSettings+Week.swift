import Foundation

/// The week's hints' memory on this phone, per baby, beside the dismissals:
/// the parent's "no" to a bedtime shift and the date the bedtime advice was
/// first shown.
extension SleepPlanDeviceSettings {
    /// The "no" that still holds against the schedule's bedtime now. Read
    /// against another bedtime it is void and is removed, so going back to
    /// the old bedtime later does not bring it back.
    func bedtimeDecline(babyID: UUID, scheduleBedtimeMinutes: Int) -> SleepWeekShift.BedtimeDecline? {
        let key = Self.bedtimeDeclineKey(babyID)
        guard let data = defaults.data(forKey: key),
              let decline = try? JSONDecoder().decode(SleepWeekShift.BedtimeDecline.self, from: data) else { return nil }
        guard decline.scheduleBedtimeMinutes == scheduleBedtimeMinutes else {
            defaults.removeObject(forKey: key)
            return nil
        }
        return decline
    }

    /// The gap the parent said no to, against the bedtime it was read from.
    func declineBedtimeShift(_ shift: SleepWeekShift.BedtimeShift, babyID: UUID) {
        let decline = SleepWeekShift.BedtimeDecline(scheduleBedtimeMinutes: shift.scheduleBedtimeMinutes,
                                                    gapMinutes: shift.gapMinutes)
        defaults.set(try? JSONEncoder().encode(decline), forKey: Self.bedtimeDeclineKey(babyID))
    }

    /// The date kept as the calendar's year, month and day, not an instant:
    /// read in another time zone it is still the same date.
    func bedtimeAdviceShown(babyID: UUID, calendar: Calendar = .current) -> Date? {
        guard let key = defaults.string(forKey: Self.adviceShownKey(babyID)) else { return nil }
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    /// Called once the advice is on screen. A second call on the same date
    /// keeps the first, so the 7 days run from the date it first showed.
    func markBedtimeAdviceShown(on day: Date, babyID: UUID, calendar: Calendar = .current) {
        if let shown = bedtimeAdviceShown(babyID: babyID, calendar: calendar),
           calendar.isDate(shown, inSameDayAs: day) { return }
        let date = calendar.dateComponents([.year, .month, .day], from: day)
        guard let year = date.year, let month = date.month, let dayOfMonth = date.day else { return }
        defaults.set("\(year)-\(month)-\(dayOfMonth)", forKey: Self.adviceShownKey(babyID))
    }

    private static func bedtimeDeclineKey(_ babyID: UUID) -> String {
        keyPrefix + "week.bedtimeDecline." + babyID.uuidString
    }

    private static func adviceShownKey(_ babyID: UUID) -> String {
        keyPrefix + "week.adviceShown." + babyID.uuidString
    }
}
