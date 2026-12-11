import Foundation
import SwiftData

/// The week's hints' memory on this phone, per baby, beside the dismissals:
/// the parent's "no" to each hint with an offer and the date the bedtime
/// advice was first shown. A "no" is neither "Hide for Today" nor "Don't
/// show such", and the hidden hints do not list it.
extension SleepPlanDeviceSettings {
    /// Everything the week's hints read from this phone for the baby.
    func weekMemory(babyID: UUID, scheduleBedtimeMinutes: Int, calendar: Calendar = .current) -> SleepWeekMemory {
        var declined: [SleepHint.Kind: Date] = [:]
        for (raw, day) in weekDeclines(babyID) {
            if let kind = SleepHint.Kind(rawValue: raw), let date = Self.date(day, calendar: calendar) {
                declined[kind] = date
            }
        }
        return SleepWeekMemory(bedtimeDecline: bedtimeDecline(babyID: babyID,
                                                              scheduleBedtimeMinutes: scheduleBedtimeMinutes),
                               declined: declined, adviceShown: bedtimeAdviceShown(babyID: babyID, calendar: calendar))
    }

    /// The "no" to a hint of the week, on `day`; a bedtime shift's carries its gap.
    func declineWeekHint(_ hint: SleepHint, on day: Date, babyID: UUID, calendar: Calendar = .current) {
        switch hint {
        case .weekBedtime(let shift):
            declineBedtimeShift(shift, babyID: babyID)
        case .fewerNaps, .weekWake(.shift), .bedtimeAdvice:
            guard let date = Self.dayString(day, calendar: calendar) else { return }
            var declines = weekDeclines(babyID)
            declines[hint.kind.rawValue] = date
            defaults.set(declines, forKey: Self.weekDeclinesKey(babyID))
        default:
            // The spread and the eight of the day carry no "no".
            return
        }
    }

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
        setBedtimeDecline(.init(scheduleBedtimeMinutes: shift.scheduleBedtimeMinutes, gapMinutes: shift.gapMinutes),
                          babyID: babyID)
    }

    /// The date kept as the calendar's year, month and day, not an instant:
    /// read in another time zone it is still the same date.
    func bedtimeAdviceShown(babyID: UUID, calendar: Calendar = .current) -> Date? {
        defaults.string(forKey: Self.adviceShownKey(babyID)).flatMap { Self.date($0, calendar: calendar) }
    }

    /// Called once the advice is on screen. A second call on the same date
    /// keeps the first, so the 7 days run from the date it first showed.
    func markBedtimeAdviceShown(on day: Date, babyID: UUID, calendar: Calendar = .current) {
        if let shown = bedtimeAdviceShown(babyID: babyID, calendar: calendar),
           calendar.isDate(shown, inSameDayAs: day) { return }
        guard let date = Self.dayString(day, calendar: calendar) else { return }
        defaults.set(date, forKey: Self.adviceShownKey(babyID))
    }

    /// Forgets every answer to the week's hints for the baby, their
    /// dismissals included (those are kept for the phone, not the baby).
    func resetWeekHints(babyID: UUID) {
        for key in [Self.bedtimeDeclineKey(babyID), Self.adviceShownKey(babyID), Self.weekDeclinesKey(babyID)] {
            defaults.removeObject(forKey: key)
        }
        for kind in SleepHint.Kind.ofTheWeek { clearDismissal(kind.rawValue) }
    }

    private func setBedtimeDecline(_ decline: SleepWeekShift.BedtimeDecline, babyID: UUID) {
        defaults.set(try? JSONEncoder().encode(decline), forKey: Self.bedtimeDeclineKey(babyID))
    }

    private func weekDeclines(_ babyID: UUID) -> [String: String] {
        defaults.dictionary(forKey: Self.weekDeclinesKey(babyID)) as? [String: String] ?? [:]
    }

    private static func dayString(_ day: Date, calendar: Calendar) -> String? {
        let date = calendar.dateComponents([.year, .month, .day], from: day)
        guard let year = date.year, let month = date.month, let dayOfMonth = date.day else { return nil }
        return "\(year)-\(month)-\(dayOfMonth)"
    }

    private static func date(_ string: String, calendar: Calendar) -> Date? {
        let parts = string.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }

    private static func bedtimeDeclineKey(_ babyID: UUID) -> String {
        keyPrefix + "week.bedtimeDecline." + babyID.uuidString
    }

    private static func adviceShownKey(_ babyID: UUID) -> String {
        keyPrefix + "week.adviceShown." + babyID.uuidString
    }

    private static func weekDeclinesKey(_ babyID: UUID) -> String {
        keyPrefix + "week.declines." + babyID.uuidString
    }

    // MARK: - Simulator levers

    #if targetEnvironment(simulator)
    /// Runs once at launch, after the seed, for the first baby.
    /// `-BBRhythmHintReset true` forgets every answer first; then
    /// `-BBRhythmHintNoDaysAgo fewerNaps=2,weekWake=7,bedtimeAdvice=0,adviceShown=6`
    /// dates each "no" (or the advice's first showing) that many days back,
    /// and `-BBRhythmHintNoGap 30` stores a "no" to a bedtime 30 minutes
    /// later than the schedule's (a negative gap: earlier).
    @MainActor
    func applyWeekHintLevers(in context: ModelContext, arguments: UserDefaults = .standard,
                             now: Date = AppClock.now, calendar: Calendar = .current) {
        var first = FetchDescriptor<Baby>(sortBy: [SortDescriptor(\.createdAt)])
        first.fetchLimit = 1
        guard let baby = (try? context.fetch(first))?.first else { return }
        if arguments.bool(forKey: "BBRhythmHintReset") { resetWeekHints(babyID: baby.id) }
        let today = calendar.startOfDay(for: now)
        for pair in (arguments.string(forKey: "BBRhythmHintNoDaysAgo") ?? "").split(separator: ",") {
            let parts = pair.split(separator: "=").map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 2, let days = Int(parts[1]),
                  let day = calendar.date(byAdding: .day, value: -days, to: today),
                  let date = Self.dayString(day, calendar: calendar) else { continue }
            if parts[0] == "adviceShown" {
                defaults.set(date, forKey: Self.adviceShownKey(baby.id))
            } else if let kind = SleepHint.Kind(rawValue: parts[0]), kind != .weekBedtime, kind.isOfTheWeek {
                var declines = weekDeclines(baby.id)
                declines[kind.rawValue] = date
                defaults.set(declines, forKey: Self.weekDeclinesKey(baby.id))
            }
        }
        if arguments.object(forKey: "BBRhythmHintNoGap") != nil {
            let month = SleepUsualTable.correctedAgeMonths(birthDate: baby.birthDate,
                                                           gestationalWeeks: baby.gestationalWeeks, now: now)
            let bedtime = baby.sleepSchedule(correctedAgeMonths: month).bedtimeMinutes
            setBedtimeDecline(.init(scheduleBedtimeMinutes: bedtime,
                                    gapMinutes: Double(arguments.integer(forKey: "BBRhythmHintNoGap"))),
                              babyID: baby.id)
        }
    }
    #endif
}
