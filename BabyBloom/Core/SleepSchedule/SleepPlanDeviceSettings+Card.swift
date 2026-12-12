import Foundation

/// A notice shown once is marked as seen the first time it is on screen, so
/// the next launch does not show it. Until it is closed, this launch still
/// does: what its mark replaced is kept here, in Home's model.
struct SleepNoticesKept: Equatable, Sendable {
    var scheduleCheck = false
    /// The age the new-age message compares with.
    var newAgeReference: Int?
    /// The end of Premium, seen on screen and shown until closed.
    var lapse = false
}

/// The card's reading with what this phone keeps: the new-age reference,
/// the dismissed hints, the day's memory. `readNow` is the one way to read
/// the card, so every screen that shows it shows one state. Only its notice
/// can differ: without `kept`, one shown once goes as soon as it is marked.
extension SleepPlanDeviceSettings {
    /// The card's memory for `day`; another day's reads empty.
    func cardMemory(on day: Date, calendar: Calendar = .current) -> SleepCardMemory {
        storedCardMemories()[Self.dayKey(day, calendar: calendar)] ?? SleepCardMemory()
    }

    /// Kept per day, so a reading for another day (a widget entry past
    /// midnight) never overwrites today's; only the days next to `day` stay.
    func setCardMemory(_ memory: SleepCardMemory, day: Date, calendar: Calendar = .current) {
        let start = calendar.startOfDay(for: day)
        let near = Set((-1 ... 1).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
            .map { Self.dayKey($0, calendar: calendar) })
        var stored = storedCardMemories().filter { near.contains($0.key) }
        stored[Self.dayKey(start, calendar: calendar)] = memory
        guard let data = try? JSONEncoder().encode(stored) else { return }
        defaults.set(data, forKey: Self.cardMemoryKey)
    }

    /// "Keep as Nap" for a sleep past midnight, kept for the day of the
    /// answer: the card reads it so then.
    func keepAsNap(_ id: UUID, day: Date, calendar: Calendar = .current) {
        var memory = cardMemory(on: day, calendar: calendar)
        memory.keptAsNap = id
        setCardMemory(memory, day: day, calendar: calendar)
    }

    /// The close on "Add the sleeps you missed": until the next morning.
    func closeAccuracyNotice(day: Date, calendar: Calendar = .current) {
        var memory = cardMemory(on: day, calendar: calendar)
        memory.accuracyClosed = true
        setCardMemory(memory, day: day, calendar: calendar)
    }

    /// The last "Put down now" as `now` sees it; nil when none was tapped
    /// that day by then: a sleep logged for a past time is read by the plan
    /// of that time. Compared by the minute, as the plan counts: a screen
    /// that reads whole minutes would not see a tap's seconds until the next
    /// one.
    func putDown(at now: Date, calendar: Calendar = .current) -> SleepPutDown? {
        guard let data = defaults.data(forKey: Self.putDownKey),
              let tap = try? JSONDecoder().decode(SleepPutDown.self, from: data),
              calendar.isDate(tap.at, inSameDayAs: now) else { return nil }
        let day = calendar.startOfDay(for: now)
        let minutes = SleepToday.minutes(tap.at, from: day, calendar: calendar)
        return minutes <= SleepToday.minutes(now, from: day, calendar: calendar) ? tap : nil
    }

    /// Stores the tap only. `SleepReminderSync.putDownNow` is the action: it
    /// re-plans the reminders too, which a change here does not start.
    func setPutDown(_ tap: SleepPutDown) {
        guard let data = try? JSONEncoder().encode(tap) else { return }
        defaults.set(data, forKey: Self.putDownKey)
    }

    /// The parent has seen "check your schedule", or has no need of it:
    /// they went through this version's onboarding.
    var isScheduleCheckDone: Bool { defaults.bool(forKey: Self.scheduleCheckKey) }

    func markScheduleCheckDone() {
        defaults.set(true, forKey: Self.scheduleCheckKey)
    }

    /// - Parameters:
    ///   - correctedMonth: the baby's corrected age in months today; the
    ///     row and the schedule are taken at it here, so they cannot differ.
    ///   - schedule: the baby's schedule at an age.
    ///   - fit: the reading's fit; nil in the table's mode, and in the fitted
    ///     one before a full day is counted.
    ///   - mode: the plan's mode; only the table's tells the end of Premium.
    ///   - kept: the notices marked as seen that are still to be shown.
    ///   - week: the week the hints of the history read; nil in the table's
    ///     mode, which shows none of them.
    func readNow(today: SleepToday, babyID: UUID, correctedMonth: Int, schedule: (_ month: Int) -> SleepSchedule,
                 fit: SleepFit?, mode: SleepPlanMode = .table, kept: SleepNoticesKept = SleepNoticesKept(),
                 week: SleepWeek? = nil, calendar: Calendar = .current) -> SleepNow {
        let current = schedule(correctedMonth)
        // A time the parent set is a schedule they have looked at.
        let scheduleCheckDue = !current.wakeIsSet && !current.bedtimeIsSet
            && (kept.scheduleCheck || !isScheduleCheckDone)
        // The first plan this phone shows sets the reference age.
        startNewAgeReference(babyID: babyID, month: correctedMonth)
        var newAge = SleepNewAge.step(referenceMonth: kept.newAgeReference ?? newAgeReference(babyID: babyID),
                                      currentMonth: correctedMonth, schedule: schedule)
        // An age crossed with nothing to tell moves the reference quietly; a
        // message with something to tell waits for the screen to mark it shown.
        if let step = newAge, !step.changed, step.moveBedtimeTo == nil {
            markNewAgeShown(babyID: babyID, month: step.month)
            newAge = nil
        }
        let dismissed = Set(SleepHint.Kind.allCases.filter { isDismissed($0.rawValue, on: today.day, calendar: calendar) })
        let memory = cardMemory(on: today.day, calendar: calendar)
        let weekInput = week.map {
            SleepWeekInput(week: $0, memory: weekMemory(babyID: babyID, scheduleBedtimeMinutes: current.bedtimeMinutes,
                                                        calendar: calendar),
                           today: today.day, calendar: calendar)
        }
        let now = SleepNow.read(today: today, row: SleepUsualTable.row(month: correctedMonth),
                                schedule: current, fit: fit, scheduleCheckDue: scheduleCheckDue,
                                newAge: newAge, lapseDue: mode == .table && (kept.lapse || isLapseNoticeDue),
                                dismissed: dismissed, memory: memory, week: weekInput)
        if now.memory != memory { setCardMemory(now.memory, day: today.day, calendar: calendar) }
        return now
    }

    private func storedCardMemories() -> [String: SleepCardMemory] {
        guard let data = defaults.data(forKey: Self.cardMemoryKey),
              let stored = try? JSONDecoder().decode([String: SleepCardMemory].self, from: data) else { return [:] }
        return stored
    }

    /// The calendar day as "yyyy-MM-dd" in the given calendar's time zone.
    private static func dayKey(_ day: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    private static var cardMemoryKey: String { keyPrefix + "card.memory" }
    private static var putDownKey: String { keyPrefix + "putDown.at" }
    private static var scheduleCheckKey: String { keyPrefix + "scheduleCheck.done" }
}
