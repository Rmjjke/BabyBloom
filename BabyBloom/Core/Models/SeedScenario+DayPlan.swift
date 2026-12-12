import Foundation
import SwiftData

#if targetEnvironment(simulator)
/// The day-plan fixtures: sleep records on clock times around the calendar
/// day of `now`, so the `-BBNow` a check launches with picks the moment of
/// the day it looks at. A record that starts after `now` is not written and
/// one that ends after it is left running: one seed serves the morning, the
/// noon and the evening of its day, and `-BBKeepSeed true` steps a stored
/// seed on to a later `-BBNow` without seeding it again.
///
/// Clock times are set on each day's own calendar, not added as elapsed
/// minutes, so a day the clocks change on keeps 07:00 at 07:00.
extension SeedScenario {
    /// Every day-plan scenario; the dispatch in `seed(into:)` reads it.
    static let dayPlanScenarios: Set<SeedScenario> = [
        .dayOnPlan, .napShort, .napLong, .napMissed,
        .morningEarly0500, .morningEarly0530, .morningLate0930, .morningLate1000,
        .nightBroken3, .nightBroken3TopUp0700, .nightBroken3TopUp0930, .nightBroken3DayPiece,
        .nightBroken3At0559, .nightBroken3At0601, .nightWaking0300, .sleepRunning0300,
        .carryOverShort, .carryOverFull, .bedtimeEarly, .nightShort,
        .dataThin, .firstDay, .dayAbandoned, .dayNotStarted, .nightNotLogged,
        .age3m, .age4m, .age6m, .age12m, .age18m, .age24m, .age37m,
        .napOrNightAsk, .napLateStart, .napOverlong, .napWokeEarly, .napCrossedMidnight, .overlap,
        .twoTimers, .updatedFromPrevious, .scheduleUnfittable, .remindersFull,
    ]

    /// Seeded as day-plan fixtures, kept out of the set above: the 1.5 plan
    /// snapshot walks that set, and 1.5 had no fixed times.
    static let myScheduleScenarios: Set<SeedScenario> = [.myScheduleFixed, .myScheduleNoFit]

    /// One sleep record: the day it starts on (0 is the day of `now`, -1 the
    /// day before), its start and end in minutes from that day's midnight (an
    /// end past 1440 is on the next day) and its type. A nil end is a sleep
    /// still running whatever the time.
    struct DayPiece {
        var day: Int
        var start: Int
        var end: Int?
        var type: SleepEntry.SleepType

        init(_ day: Int, _ start: Int, _ end: Int?, _ type: SleepEntry.SleepType = .nap) {
            (self.day, self.start, self.end, self.type) = (day, start, end, type)
        }

        static func night(_ day: Int, _ start: Int, _ end: Int?) -> DayPiece {
            DayPiece(day, start, end, .night)
        }
    }

    /// A fixture: the baby's age on the day of `now`, its records, and the
    /// schedule fields when the scenario sets them (nil stores the 07:00 wake
    /// and the bedtime the fixture's nights start at).
    struct DayFixture {
        var ageMonths: Int
        /// Days past the month birthday. Ten keeps the default fixtures away
        /// from the new-age message; a negative value is the day before the
        /// new age.
        var extraDays = 10
        var pieces: [DayPiece]
        /// Days before `now` the baby was added (the first day reads it).
        var addedDaysAgo = 30
        var wakeMinutes: Int?
        var bedtimeMinutes: Int?
        /// Off: a profile saved before the schedule existed.
        var storesSchedule = true
        var fillsReminders = false
        /// Leaves every open piece running, as 1.4.0 could.
        var keepsEveryTimer = false
        /// Writes only the pieces finished by `now`: a seed meant to be kept
        /// into the next day leaves no timer to run for 24 hours there.
        var finishedOnly = false
        var gestationalWeeks: Int?
        /// The parent's nap count; nil is "Auto".
        var napCountManual: Int?
        /// An age in days instead of months; `ageMonths` and `extraDays` are then unread.
        var ageDays: Int?
        /// The nap times the parent fixed, as stored (-1 free).
        var fixedNapTimes: [Int]?

        /// Nil where the calendar has no eve of the new age (`eveBirthDate`).
        func birthDate(today: Date, calendar: Calendar) -> Date? {
            if let ageDays { return calendar.date(byAdding: .day, value: -ageDays, to: today) }
            if extraDays < 0 { return SeedScenario.eveBirthDate(ageMonths: ageMonths, today: today) }
            let birthday = calendar.date(byAdding: .month, value: -ageMonths, to: today)!
            return calendar.date(byAdding: .day, value: -extraDays, to: birthday)
        }

        /// Set even where the scenario leaves them: the age's defaults come
        /// from the usual-sleep table and would move the nights laid out here.
        var storedTimes: (wake: Int, bedtime: Int)? {
            guard storesSchedule else { return nil }
            return (wakeMinutes ?? 420, bedtimeMinutes ?? (ageMonths < 15 ? 1170 : 1200))
        }
    }

    /// The nap times of a usual day at an age: three naps until 9 months,
    /// two until 15, then one.
    static func naps(on day: Int, ageMonths: Int) -> [DayPiece] {
        switch ageMonths {
        case ..<9: return [DayPiece(day, 570, 645), DayPiece(day, 780, 870), DayPiece(day, 1005, 1035)]
        case ..<15: return [DayPiece(day, 600, 690), DayPiece(day, 870, 960)]
        default: return [DayPiece(day, 750, 870)]
        }
    }

    /// The night that starts on `day`, from 19:30 (20:00 from 15 months) to
    /// 07:00 the next morning.
    static func night(from day: Int, ageMonths: Int) -> DayPiece {
        .night(day, ageMonths < 15 ? 1170 : 1200, 1440 + 420)
    }

    /// `days` usual days before today and the nights between them; the last
    /// night (into today's morning) is `lastNight`, the usual one by default.
    static func history(days: Int = 4, ageMonths: Int = 6, lastNight: [DayPiece]? = nil) -> [DayPiece] {
        var pieces = [night(from: -days - 1, ageMonths: ageMonths)]
        for day in -days ... -1 {
            pieces += naps(on: day, ageMonths: ageMonths)
            if day < -1 { pieces.append(night(from: day, ageMonths: ageMonths)) }
        }
        return pieces + (lastNight ?? [night(from: -1, ageMonths: ageMonths)])
    }

    var dayFixture: DayFixture {
        let usual = Self.history()
        let today = Self.naps(on: 0, ageMonths: 6)
        let brokenNight: [DayPiece] = [.night(-1, 1170, 1380), .night(-1, 1400, 1440 + 180), .night(0, 210, 360)]
        switch self {
        case .dayOnPlan: return DayFixture(ageMonths: 6, pieces: usual + today)
        case .napShort: return DayFixture(ageMonths: 6, pieces: usual + [DayPiece(0, 570, 600)])
        case .napLong: return DayFixture(ageMonths: 6, pieces: usual + [DayPiece(0, 570, 690)])
        case .napMissed, .napLateStart: return DayFixture(ageMonths: 6, pieces: usual)
        case .morningEarly0500: return DayFixture(ageMonths: 6, pieces: Self.history(lastNight: [.night(-1, 1170, 1440 + 300)]))
        case .morningEarly0530: return DayFixture(ageMonths: 6, pieces: Self.history(lastNight: [.night(-1, 1170, 1440 + 330)]))
        case .morningLate0930: return DayFixture(ageMonths: 6, pieces: Self.history(lastNight: [.night(-1, 1170, 1440 + 570)]))
        case .morningLate1000: return DayFixture(ageMonths: 6, pieces: Self.history(lastNight: [.night(-1, 1170, 1440 + 600)]))
        case .nightBroken3: return DayFixture(ageMonths: 6, pieces: Self.history(lastNight: brokenNight))
        case .nightBroken3TopUp0700:
            return DayFixture(ageMonths: 6, pieces: Self.history(lastNight: brokenNight + [.night(0, 375, 420)]))
        case .nightBroken3TopUp0930:
            return DayFixture(ageMonths: 6, pieces: Self.history(lastNight: brokenNight + [.night(0, 375, 570)]))
        case .nightBroken3DayPiece:
            // The last piece logged as a nap: the type breaks the join.
            return DayFixture(ageMonths: 6, pieces: Self.history(lastNight: brokenNight + [DayPiece(0, 375, 420)]))
        case .nightBroken3At0559, .nightBroken3At0601:
            // 74 and 76 minutes after the piece before: past the join gap,
            // so only the side of the morning edge decides.
            let start = self == .nightBroken3At0559 ? 359 : 361
            return DayFixture(ageMonths: 6, pieces: Self.history(lastNight: [
                .night(-1, 1170, 1380), .night(-1, 1400, 1440 + 285), .night(0, start, 420)]))
        case .nightWaking0300: return DayFixture(ageMonths: 6, pieces: Self.history(lastNight: [.night(-1, 1170, 1440 + 160)]))
        case .sleepRunning0300: return DayFixture(ageMonths: 6, pieces: Self.history(lastNight: [.night(-1, 1170, nil)]))
        case .carryOverShort:
            let yesterday = [DayPiece(-1, 570, 600), DayPiece(-1, 780, 810)]
            return DayFixture(ageMonths: 6, pieces: Self.replacingNaps(of: -1, in: usual, with: yesterday) + today)
        case .carryOverFull:
            let yesterday = [DayPiece(-1, 570, 660), DayPiece(-1, 780, 900), DayPiece(-1, 1005, 1050)]
            return DayFixture(ageMonths: 6, pieces: Self.replacingNaps(of: -1, in: usual, with: yesterday) + today)
        case .bedtimeEarly: return DayFixture(ageMonths: 6, pieces: usual + [DayPiece(0, 570, 600), DayPiece(0, 780, 810)])
        case .nightShort: return DayFixture(ageMonths: 6, pieces: Self.history(lastNight: [.night(-1, 1290, 1440 + 330)]))
        case .dataThin:
            return DayFixture(ageMonths: 6, pieces: [Self.night(from: -1, ageMonths: 6), DayPiece(0, 570, 645)], addedDaysAgo: 1)
        case .firstDay: return DayFixture(ageMonths: 6, pieces: [], addedDaysAgo: 0)
        case .dayAbandoned: return DayFixture(ageMonths: 6, pieces: usual + [DayPiece(0, 570, 645)])
        case .dayNotStarted:
            // Last night logged as a nap, from 19:30 to 07:00.
            return DayFixture(ageMonths: 6, pieces: Self.history(lastNight: [DayPiece(-1, 1170, 1440 + 420)]))
        case .nightNotLogged: return DayFixture(ageMonths: 6, pieces: Self.history(lastNight: []))
        case .age3m, .age4m, .age6m, .age12m, .age18m, .age24m:
            // The day before the new age; a relaunch with `-BBKeepSeed true`
            // and `-BBNow` a day later is the day of it.
            let months = Self.newAgeMonths[self] ?? 6
            let pieces = Self.history(ageMonths: months - 1) + Self.naps(on: 0, ageMonths: months - 1)
            return DayFixture(ageMonths: months, extraDays: -1, pieces: pieces, finishedOnly: true)
        case .age37m:
            return DayFixture(ageMonths: 37, pieces: Self.history(ageMonths: 37) + Self.naps(on: 0, ageMonths: 37))
        case .napOrNightAsk: return DayFixture(ageMonths: 6, pieces: usual + Array(today.prefix(2)))
        case .napOverlong, .napWokeEarly: return DayFixture(ageMonths: 6, pieces: usual + [DayPiece(0, 570, nil)])
        case .napCrossedMidnight:
            return DayFixture(ageMonths: 6, pieces: Self.history(lastNight: [DayPiece(-1, 1410, nil)]))
        case .overlap: return DayFixture(ageMonths: 6, pieces: usual + [DayPiece(0, 570, 645), DayPiece(0, 630, 700)])
        case .twoTimers:
            return DayFixture(ageMonths: 6, pieces: usual + [DayPiece(0, 570, nil), DayPiece(0, 590, nil)],
                              keepsEveryTimer: true)
        case .updatedFromPrevious:
            return DayFixture(ageMonths: 6, pieces: Self.history(days: 14) + today, addedDaysAgo: 120,
                              storesSchedule: false)
        case .scheduleUnfittable:
            // Two years old, 07:00 to 23:00: inside every schedule limit, the
            // day 45 min longer than one nap can fill; 22:15 fits. At 6 months
            // every schedule inside the limits fits some nap count.
            let pieces = Self.history(ageMonths: 24) + Self.naps(on: 0, ageMonths: 24)
            return DayFixture(ageMonths: 24, pieces: pieces, wakeMinutes: 420, bedtimeMinutes: 1380)
        case .remindersFull: return DayFixture(ageMonths: 6, pieces: usual + today, fillsReminders: true)
        case .myScheduleFixed:
            // The table's first nap starts at 09:00; fixed at 09:30.
            return DayFixture(ageMonths: 6, pieces: usual, wakeMinutes: 420, bedtimeMinutes: 1215, napCountManual: 3,
                              fixedNapTimes: [570, -1, -1, -1, -1, -1])
        case .myScheduleNoFit:
            // 08:30 is 90 minutes after waking: a 3-month-old's window, under
            // the 6-month shortest; 16:35 still fits.
            return DayFixture(ageMonths: 6, pieces: usual, wakeMinutes: 420, bedtimeMinutes: 1215, napCountManual: 3,
                              fixedNapTimes: [510, -1, -1, -1, 995, -1])
        default: preconditionFailure("\(self) is not a day-plan seed")
        }
    }

    private static let newAgeMonths: [SeedScenario: Int] = [
        .age3m: 3, .age4m: 4, .age6m: 6, .age12m: 12, .age18m: 18, .age24m: 24,
    ]

    /// A birth date that makes `today` the last day of month `ageMonths - 1`
    /// and tomorrow the first of month `ageMonths`, read the way the app
    /// reads an age. Nil where the calendar has none: a month birthday on
    /// the 29th to 31st shifts at a short month's end.
    static func eveBirthDate(ageMonths: Int, today: Date) -> Date? {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let day = cal.startOfDay(for: today)
        guard let tomorrow = cal.date(byAdding: .day, value: 1, to: day),
              let birth = cal.date(byAdding: .month, value: -ageMonths, to: tomorrow) else { return nil }
        let evening = day.addingTimeInterval(23 * 3600)
        guard Baby.months(from: birth, to: evening) == ageMonths - 1,
              Baby.months(from: birth, to: tomorrow) == ageMonths else { return nil }
        return birth
    }

    private static func replacingNaps(of day: Int, in pieces: [DayPiece], with naps: [DayPiece]) -> [DayPiece] {
        pieces.filter { !($0.day == day && $0.type == .nap) } + naps
    }

    /// - Parameter leavesRunning: writes the open pieces of a finished-only
    ///   seed too, as 1.5.0's seeds did: the free plan's guard compares the
    ///   plan on 1.5.0's records.
    func seedDayPlan(into context: ModelContext, now: Date = AppClock.now, leavesRunning: Bool = false) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        let fixture = Self.rhythmScenarios.contains(self) ? rhythmFixture(today: today, calendar: cal) : dayFixture
        func midnight(_ day: Int) -> Date { cal.date(byAdding: .day, value: day, to: today)! }
        func moment(_ day: Int, _ minutes: Int) -> Date {
            let base = midnight(day + minutes / 1440)
            let inDay = minutes % 1440
            return cal.date(bySettingHour: inDay / 60, minute: inDay % 60, second: 0, of: base) ?? base
        }

        guard let birthDate = fixture.birthDate(today: today, calendar: cal) else {
            fatalError("\(self): no birth date makes \(today) the eve of month \(fixture.ageMonths); pin another day")
        }
        let baby = Baby(name: "Mia", birthDate: birthDate, gender: .female, feedingType: .breast)
        baby.birthWeightKg = 3.4
        baby.gestationalWeeks = fixture.gestationalWeeks
        baby.sleepNapCountManual = fixture.napCountManual
        baby.sleepFixedNapTimes = fixture.fixedNapTimes
        // A profile added today at 08:00 is not added yet at 03:00.
        baby.createdAt = min(now, moment(-fixture.addedDaysAgo, 480))
        baby.sleepWakeMinutes = fixture.storedTimes?.wake
        baby.sleepBedtimeMinutes = fixture.storedTimes?.bedtime
        context.insert(baby)

        var running: [SleepEntry] = []
        for piece in fixture.pieces {
            let start = moment(piece.day, piece.start)
            guard start <= now else { continue }
            let end = piece.end.map { moment(piece.day, $0) }.flatMap { $0 <= now ? $0 : nil }
            if fixture.finishedOnly && !leavesRunning && end == nil { continue }
            let entry = SleepEntry(startTime: start, type: piece.type)
            entry.endTime = end
            if entry.endTime == nil { running.append(entry) }
            entry.createdAt = entry.endTime ?? start
            entry.baby = baby
            context.insert(entry)
        }

        // The app runs one sleep timer: where two pieces overlap now, the
        // earlier one was stopped when the later one started.
        if !fixture.keepsEveryTimer {
            for entry in running.sorted(by: { $0.startTime < $1.startTime }).dropLast() {
                entry.endTime = now
                entry.createdAt = now
            }
        }

        if fixture.fillsReminders { fillReminders(for: baby, in: context, now: now) }
        if fixture.extraDays < 0 && fixture.ageDays == nil {
            // The age seeds stand on the eve of the new month: name both ages,
            // so the capture of a kept run reads which day it stands on.
            let fmt = ISO8601DateFormatter()
            fmt.formatOptions = [.withFullDate]
            fmt.timeZone = cal.timeZone
            let todayMonths = Baby.months(from: birthDate, to: now)
            let birthday = fmt.string(from: midnight(1))
            Self.log.notice("\(rawValue, privacy: .public): \(todayMonths, privacy: .public) months today, \(fixture.ageMonths, privacy: .public) months from \(birthday, privacy: .public).")
        }
    }

    /// The fullest notification load the plan has to fit beside: eight
    /// medication courses with their reminders on, the five own reminders
    /// and every plan reminder switched on.
    private func fillReminders(for baby: Baby, in context: ModelContext, now: Date) {
        for index in 0..<8 {
            let medicine = Medicine(name: "Medicine \(index + 1)", intervalMinutes: 360, doseText: nil)
            medicine.baby = baby
            medicine.createdAt = now.addingTimeInterval(-86_400)
            context.insert(medicine)
            context.insert(CustomEvent.dose(of: medicine, at: now.addingTimeInterval(-Double(index + 1) * 600)))
            UserDefaults.standard.set(true, forKey: MedicationReminderPlan.switchKey(for: medicine.id))
        }
        let settings = SleepPlanDeviceSettings()
        for kind in SleepPlanDeviceSettings.ReminderKind.allCases {
            settings.setReminder(kind, .init(isOn: true, leadMinutes: kind.defaultValue.leadMinutes))
        }
        settings.setOwnReminders([480, 660, 840, 1020, 1200].enumerated().map { index, minutes in
            .init(text: "Reminder \(index + 1)", minutes: minutes)
        })
    }
}
#endif
