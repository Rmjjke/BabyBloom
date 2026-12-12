import Foundation

/// The sleep reminders that should be pending at a moment, read from today's
/// plan, tomorrow's base plan and this phone's reminder settings. Pure: the
/// sync asks it after every change and makes the notification centre agree.
///
/// With no sleep running: a reminder before each planned nap and before
/// bedtime, today's and tomorrow's. While a day sleep runs, the only plan
/// reminder is the one before its planned end; while a night runs, none. The
/// parent's own reminders and "Still sleeping?" are not plan reminders and
/// stay pending through a sleep.
enum SleepReminderPlan {
    static let planPrefix = "bb.sleep.plan."
    static let ownPrefix = "bb.sleep.own."
    static let stillSleepingID = "bb.sleep.active"

    enum Kind: Equatable, Sendable {
        case todayNap(Int), todayBedtime, wake, tomorrowNap(Int), tomorrowBedtime, own, stillSleeping
    }

    enum Text: Equatable, Sendable {
        /// A localization key and its already formatted arguments.
        case key(String, [String])
        /// A key with a girl's form; `girl` nil when no baby is known.
        case gendered(String, girl: Bool?)
        /// The parent's own words.
        case literal(String)
    }

    enum Trigger: Equatable, Sendable {
        /// Once, at a wall-clock moment: a planned time is a clock time, so a
        /// clock change must not move it.
        case at(Date)
        /// Every day at minutes from midnight.
        case daily(minutes: Int)
        /// Once, after the time left until the date.
        case after(Date)
    }

    struct Reminder: Equatable, Sendable {
        let id: String
        let kind: Kind
        /// The next delivery; for a daily one, its next occurrence.
        let fireDate: Date
        let title: Text
        let body: Text
        let trigger: Trigger
        let timeSensitive: Bool
    }

    struct Input {
        var today: SleepToday
        var plan: SleepDayPlan
        /// Tomorrow's plan before anything is logged: the schedule's.
        var tomorrow: SleepBasePlan
        var row: SleepUsualRow?
        var schedule: SleepSchedule
        /// The reading's fit: every plan the chain is built from takes it,
        /// so the reminders wait for the times the card shows.
        var fit: SleepFit?
        var settings: [SleepPlanDeviceSettings.ReminderKind: SleepPlanDeviceSettings.Reminder]
        var own: [SleepPlanDeviceSettings.OwnReminder]
        var now: Date
        var calendar: Calendar
        /// The baby's, for "Still sleeping?"'s quoted button name.
        var girl: Bool? = nil
    }

    /// The lengths "Still sleeping?" waits for when the baby is past the
    /// table, as 1.4.0 had them for that age.
    static let fallbackDayReminderMinutes = 120
    static let fallbackNightReminderMinutes = 9 * 60
    /// At night it never comes before the schedule's wake plus this.
    static let nightFloorAfterWakeMinutes = 30

    /// - Parameter approx: the title's time, "≈ 14:30", for a planned moment
    ///   already rounded to 5 minutes.
    static func make(_ input: Input, approx: (Date) -> String) -> [Reminder] {
        var out: [Reminder] = []
        let calendar = input.calendar
        let today = input.today.day

        func date(_ minutes: Int, on day: Date) -> Date? {
            minutes >= 0 ? SleepBasePlan.Slot.date(minutes, on: day, calendar: calendar)
                : calendar.date(byAdding: .minute, value: minutes, to: calendar.startOfDay(for: day))
        }

        // The fire is the exact planned time less the lead; the title names
        // the planned time as the plan shows it, to 5 minutes.
        func planned(_ id: String, _ kind: Kind, minutes: Int, on day: Date, lead: Int,
                     title: String, body: String) {
            guard let moment = date(minutes, on: day),
                  let shown = date(SleepPlanRounding.rounded(minutes), on: day) else { return }
            let fire = moment.addingTimeInterval(TimeInterval(-lead * 60))
            guard fire > input.now else { return }
            out.append(Reminder(id: planPrefix + id, kind: kind, fireDate: fire, title: .key(title, [approx(shown)]),
                                body: .key(body, []), trigger: .at(fire), timeSensitive: false))
        }

        func setting(_ kind: SleepPlanDeviceSettings.ReminderKind) -> SleepPlanDeviceSettings.Reminder {
            input.settings[kind] ?? kind.defaultValue
        }

        // Tomorrow comes from the schedule alone, so its body asks for
        // today's sleep to be logged.
        func tomorrowChain(nap: SleepPlanDeviceSettings.Reminder, bedtime: SleepPlanDeviceSettings.Reminder) {
            guard let next = calendar.date(byAdding: .day, value: 1, to: today) else { return }
            if nap.isOn {
                for (index, slot) in input.tomorrow.naps.enumerated() {
                    planned("tomorrow.nap.\(index)", .tomorrowNap(index), minutes: slot.start, on: next,
                            lead: nap.leadMinutes, title: "notification.plan_nap_title_fmt",
                            body: "notification.plan_base_body")
                }
            }
            if bedtime.isOn {
                planned("tomorrow.bedtime", .tomorrowBedtime, minutes: input.tomorrow.bedtimeMinutes, on: next,
                        lead: bedtime.leadMinutes, title: "notification.plan_bedtime_title_fmt",
                        body: "notification.plan_base_body")
            }
        }

        switch input.today.running {
        case .nap?:
            let wake = setting(.beforeWake)
            if wake.isOn, let nap = input.plan.naps.first(where: { $0.state == .running }),
               let length = nap.plannedMinutes {
                planned("wake", .wake, minutes: nap.start + length, on: today, lead: wake.leadMinutes,
                        title: "notification.plan_wake_title_fmt", body: "notification.plan_wake_body")
            }
        case .night?:
            break
        case nil where input.today.isNightWaking:
            // A waking before the morning edge is still the night, and the
            // day's plan would read it as the morning: until the night ends,
            // today's chain follows the schedule, as tomorrow's does.
            let nap = setting(.beforeNap), bedtime = setting(.beforeBedtime)
            let base = SleepBasePlan.make(row: input.row, schedule: input.schedule, fit: input.fit)
            if nap.isOn {
                for (index, slot) in base.naps.enumerated() {
                    planned("today.nap.\(index)", .todayNap(index), minutes: slot.start, on: today,
                            lead: nap.leadMinutes, title: "notification.plan_nap_title_fmt",
                            body: "notification.plan_base_body")
                }
            }
            if bedtime.isOn {
                planned("today.bedtime", .todayBedtime, minutes: base.bedtimeMinutes, on: today,
                        lead: bedtime.leadMinutes, title: "notification.plan_bedtime_title_fmt",
                        body: "notification.plan_base_body")
            }
            tomorrowChain(nap: nap, bedtime: bedtime)
        case nil:
            let nap = setting(.beforeNap), bedtime = setting(.beforeBedtime)
            // Under 4 months the table is practice, not consensus: today's
            // times read as rough ones.
            let soft = input.row?.weakEvidence == true
            if nap.isOn {
                for (index, slot) in input.plan.naps.enumerated() where slot.state == .planned {
                    planned("today.nap.\(index)", .todayNap(index), minutes: slot.start, on: today,
                            lead: nap.leadMinutes, title: "notification.plan_nap_title_fmt",
                            body: soft ? "notification.plan_body_soft" : "notification.plan_nap_body")
                }
            }
            if bedtime.isOn {
                planned("today.bedtime", .todayBedtime, minutes: input.plan.bedtimeMinutes, on: today,
                        lead: bedtime.leadMinutes, title: "notification.plan_bedtime_title_fmt",
                        body: soft ? "notification.plan_body_soft" : "notification.plan_bedtime_body")
            }
            tomorrowChain(nap: nap, bedtime: bedtime)
        }

        if let running = input.today.running, let start = date(running.startMinutes, on: today),
           let fire = stillSleepingFire(running: running, start: start,
                                        nightStart: input.today.runningNightStartMinutes.flatMap { date($0, on: today) },
                                        row: input.row, scheduleWakeMinutes: input.schedule.wakeMinutes,
                                        now: input.now, calendar: calendar),
           fire > input.now {
            out.append(Reminder(id: stillSleepingID, kind: .stillSleeping, fireDate: fire,
                                title: .key("notification.sleep_active_title", []),
                                body: .gendered("notification.sleep_active_body", girl: input.girl),
                                trigger: .after(fire), timeSensitive: true))
        }

        for reminder in input.own where reminder.isOn {
            guard let next = nextOccurrence(of: reminder.minutes, after: input.now, calendar: calendar) else { continue }
            out.append(Reminder(id: ownPrefix + reminder.id.uuidString, kind: .own, fireDate: next,
                                title: .literal(reminder.text), body: .literal(""),
                                trigger: .daily(minutes: reminder.minutes), timeSensitive: false))
        }
        return out
    }

    /// By day the table's longest nap plus 30 minutes from the sleep's start;
    /// at night the top of its usual night plus 30 minutes from the night's
    /// first piece, never before the schedule's wake plus 30 minutes.
    /// A piece resumed after a waking that runs past that moment waits a
    /// day sleep's length from its own start.
    static func stillSleepingFire(running: SleepToday.Running, start: Date, nightStart: Date?, row: SleepUsualRow?,
                                  scheduleWakeMinutes: Int, now: Date, calendar: Calendar) -> Date? {
        let byDay = start.addingTimeInterval(TimeInterval((row?.dayReminder ?? fallbackDayReminderMinutes) * 60))
        guard case .night = running else { return byDay }
        let from = min(nightStart ?? start, start)
        var fire = from.addingTimeInterval(TimeInterval((row?.nightReminder ?? fallbackNightReminderMinutes) * 60))
        if let wake = nextOccurrence(of: scheduleWakeMinutes, after: from, calendar: calendar) {
            fire = max(fire, wake.addingTimeInterval(TimeInterval(nightFloorAfterWakeMinutes * 60)))
        }
        return fire <= now && from < start ? byDay : fire
    }

    /// The first moment strictly after `date` whose clock reads `minutes`.
    static func nextOccurrence(of minutes: Int, after date: Date, calendar: Calendar) -> Date? {
        let clock = ((minutes % 1440) + 1440) % 1440
        return calendar.nextDate(after: date, matching: DateComponents(hour: clock / 60, minute: clock % 60),
                                 matchingPolicy: .nextTime)
    }

    // MARK: Time passing

    /// The first moment after `input.now` at which time alone, with nothing
    /// logged, moves a time today's chain is built from: an overdue nap
    /// dropped, a day read as abandoned, a bedtime moved earlier. `nil` when
    /// no such moment comes before the schedule's bedtime (midnight is the
    /// clock's own change) or while a sleep runs, whose chain does not move.
    /// Before the morning edge of a night waking: the edge, where the day's
    /// plan takes over from the schedule's.
    static func nextChange(_ input: Input) -> Date? {
        nextChange(today: input.today, row: input.row, schedule: input.schedule, fit: input.fit,
                   calendar: input.calendar)
    }

    static func nextChange(today: SleepToday, row: SleepUsualRow?, schedule: SleepSchedule, fit: SleepFit?,
                           calendar: Calendar) -> Date? {
        guard today.running == nil else { return nil }
        if today.isNightWaking {
            // A night begun in the evening is filed on tomorrow: a waking
            // after today's edge waits for tomorrow's.
            let day = today.nowMinutes < today.edgeMinutes ? 0 : 1
            return SleepBasePlan.Slot.date(today.edgeMinutes + day * 1440, on: today.day, calendar: calendar)
        }
        guard let minute = nextChangeMinute(row: row, schedule: schedule, fit: fit, facts: today.facts,
                                            now: today.nowMinutes) else { return nil }
        return SleepBasePlan.Slot.date(minute, on: today.day, calendar: calendar)
    }

    /// The first minute after `now` at which the plan read a minute later
    /// differs from the one before it in a planned nap's start or the
    /// bedtime still ahead. A time already past has no reminder left, so its
    /// change is not one.
    static func nextChangeMinute(row: SleepUsualRow?, schedule: SleepSchedule, fit: SleepFit?,
                                 facts: SleepDayFacts, now: Int) -> Int? {
        func ahead(_ plan: SleepDayPlan, of minute: Int) -> [Int] {
            plan.naps.filter { $0.state == .planned && $0.start > minute }.map(\.start)
                + (plan.bedtimeMinutes > minute ? [plan.bedtimeMinutes] : [])
        }
        // No plan time is later than the schedule's bedtime while no sleep runs.
        let until = min(schedule.bedtimeMinutes, 24 * 60 - 1)
        guard now < until else { return nil }
        var before = SleepDayPlan.make(row: row, schedule: schedule, fit: fit, facts: facts, now: now)
        for minute in (now + 1)...until {
            let plan = SleepDayPlan.make(row: row, schedule: schedule, fit: fit, facts: facts, now: minute)
            if ahead(plan, of: minute) != ahead(before, of: minute) { return minute }
            before = plan
        }
        return nil
    }

    // MARK: Budget

    /// Keeps at most `room` reminders. Today's bedtime, the parent's own and
    /// "Still sleeping?" are never dropped; the rest go tomorrow's chain
    /// first (furthest first), then the reminder before a planned end, then
    /// today's naps from the furthest. When the protected ones alone exceed
    /// the room, they all stay.
    static func fit(_ wanted: [Reminder], room: Int) -> [Reminder] {
        guard wanted.count > max(0, room) else { return wanted }
        var dropped = Set<String>()
        var count = wanted.count
        for reminder in dropOrder(wanted) where count > room {
            dropped.insert(reminder.id)
            count -= 1
        }
        return wanted.filter { !dropped.contains($0.id) }
    }

    static func dropOrder(_ wanted: [Reminder]) -> [Reminder] {
        func rank(_ kind: Kind) -> Int? {
            switch kind {
            case .tomorrowNap, .tomorrowBedtime: return 0
            case .wake: return 1
            case .todayNap: return 2
            case .todayBedtime, .own, .stillSleeping: return nil
            }
        }
        return wanted.compactMap { reminder in rank(reminder.kind).map { (reminder, $0) } }
            .sorted { $0.1 != $1.1 ? $0.1 < $1.1 : $0.0.fireDate > $1.0.fireDate }
            .map(\.0)
    }

    /// Whether an identifier is one this plan owns, for the stale sweep.
    static func owns(_ identifier: String) -> Bool {
        identifier.hasPrefix(planPrefix) || identifier.hasPrefix(ownPrefix) || identifier == stillSleepingID
    }
}
