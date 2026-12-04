import Foundation
import SwiftData

/// The one place a feeding or sleep timer starts, stops, continues, changes
/// or is deleted, and where the day plan's sleep form and Undo save a record.
/// The screens, the Live Activity's Stop intent and the widget's Start feeding
/// button all come through here, so each change gets the same side effects
/// wherever it is made: save, widget reload, the reminder hook (a changed
/// side, type or start, a continued sleep, a finished record's save and Undo
/// have none), and a Live Activity reconcile.
///
/// The review prompt is NOT here: it is a view concern, and a stop made from the
/// Lock Screen must never ask for a review. Views ask for it themselves,
/// after a stop of theirs that was saved.
@MainActor
enum TimerActions {

    /// Runs after every mutation. A seam for the unit tests, which swap it out
    /// so an in-memory store never reconciles real activities on the simulator.
    static var afterChange: @MainActor () -> Void = { LiveActivitySync.shared.reconcile() }

    /// Whether the feeding reminder follows the day plan's forecast. A seam
    /// for the unit tests, which run both sides of the flag through here.
    static var dayPlanOn: @MainActor () -> Bool = { DayPlanFlag.isOn }

    // MARK: Start

    @discardableResult
    static func startBreastfeed(side: FeedingEntry.BreastSide = .left,
                                in context: ModelContext) -> FeedingEntry {
        // Fetched BEFORE the insert: the reminder's interval average is built
        // from past feeds, as the screen's pre-insert query always passed it.
        let recent = recentFeedingTimes(in: context)
        let baby = firstBaby(in: context)
        let entry = FeedingEntry(startTime: AppClock.now, type: .breast, side: side, volumeML: nil)
        entry.baby = baby
        context.insert(entry)
        try? context.save()
        WidgetRefresh.entriesChanged()
        NotificationManager.shared.onFeedingSaved(
            ageMonths: baby?.ageInMonths ?? 0,
            babyName: baby?.name ?? "baby.default_name".l,
            runningBreastfeedStart: runningBreastfeedStart(in: context),
            recentFeedingTimes: recent,
            feedingsNow: recentFeedingTimes(in: context),
            dayPlanOn: dayPlanOn()
        )
        afterChange()
        return entry
    }

    /// The widget's button: a breastfeed on the left, as the in-app quick
    /// start, unless a feeding of any kind already runs. The widget swaps the
    /// button for a link once one runs, but its timeline can be a minute
    /// behind, and a second tap must never start a second feed. Nor before
    /// onboarding has created a Baby: the widget can sit on the Home Screen
    /// before then, and the feed would wait there as a timer nobody started.
    /// Returns whether it started one.
    @discardableResult
    static func startFeedingFromWidget(in context: ModelContext) -> Bool {
        guard firstBaby(in: context) != nil else { return false }
        var running = FetchDescriptor<FeedingEntry>(predicate: #Predicate { $0.endTime == nil })
        running.fetchLimit = 1
        guard ((try? context.fetchCount(running)) ?? 0) == 0 else { return false }
        startBreastfeed(in: context)
        return true
    }

    @discardableResult
    static func startSleep(_ type: SleepEntry.SleepType, in context: ModelContext) -> SleepEntry {
        let baby = firstBaby(in: context)
        let entry = SleepEntry(startTime: AppClock.now, type: type)
        entry.baby = baby
        context.insert(entry)
        try? context.save()
        WidgetRefresh.entriesChanged()
        NotificationManager.shared.onSleepStarted(
            ageMonths: baby?.ageInMonths ?? 0,
            babyName: baby?.name ?? "baby.default_name".l,
            isNight: type == .night
        )
        afterChange()
        return entry
    }

    // MARK: Stop

    /// Stops the running entry with this id. Returns false and writes nothing
    /// when it is gone or already stopped — a second tap on the Lock Screen, or
    /// a stop that raced an in-app one, must not move the end time.
    @discardableResult
    static func stop(entryID: UUID, kind: TimerKind, at date: Date = AppClock.now,
                     in context: ModelContext) -> Bool {
        let ageMonths = firstBaby(in: context)?.ageInMonths ?? 0
        switch kind {
        case .feeding:
            guard let entry = fetchOne(FeedingEntry.self, id: entryID, in: context),
                  entry.endTime == nil else { return false }
            entry.endTime = date
            try? context.save()
            WidgetRefresh.entriesChanged()
            NotificationManager.shared.onFeedingTimerStopped(
                ageMonths: ageMonths,
                runningBreastfeedStart: runningBreastfeedStart(in: context),
                feedingsNow: recentFeedingTimes(in: context),
                dayPlanOn: dayPlanOn()
            )
        case .sleep:
            guard let entry = fetchOne(SleepEntry.self, id: entryID, in: context),
                  entry.endTime == nil else { return false }
            entry.endTime = date
            try? context.save()
            WidgetRefresh.entriesChanged()
            NotificationManager.shared.onSleepEnded(ageMonths: ageMonths, endedAt: date)
        }
        afterChange()
        return true
    }

    // MARK: Edit

    static func setSide(_ side: FeedingEntry.BreastSide, of entry: FeedingEntry,
                        in context: ModelContext) {
        entry.side = side
        // Saved now rather than left to autosave: the Lock Screen title reads
        // the store, and should change with the tap.
        try? context.save()
        WidgetRefresh.entriesChanged()
        afterChange()
    }

    // MARK: The day plan's sleep timer

    /// What became of a start, a stop or a changed start.
    enum SleepLogResult: Equatable {
        case saved
        case refused(SleepRecordProblem)
        /// The sleep was stopped or deleted elsewhere: nothing was written.
        case gone
    }

    /// Starts a sleep now or at a past time, checked as every record is. Its
    /// type is the one the plan gives that time.
    /// - Parameter start: nil: a time the clocks skip.
    static func startSleep(at start: Date?, lengthConfirmed: Bool = false, now: Date = AppClock.now,
                           calendar: Calendar = .current, in context: ModelContext) -> SleepLogResult {
        let type = start.map { start in
            // Read at the time that will be stored: some seconds earlier, the
            // sleep it joins would still be going on.
            let stored = SleepRecordCheck.aligned(start: start, end: nil, ignoring: nil,
                                                  among: sleepPieces(in: context)).start
            return SleepPlanReading.startType(at: stored, in: context, calendar: calendar)
        } ?? .nap
        let draft = SleepRecordDraft(id: nil, start: start, end: .open, type: type)
        let problem = save(draft, location: nil, lengthConfirmed: lengthConfirmed, now: now, in: context)
        return problem.map(SleepLogResult.refused) ?? .saved
    }

    /// Stops a running sleep now or at a past time, checked as every record
    /// is, with one exception: another running sleep is no overlap. An earlier
    /// version could leave two timers running; this stop did not make them
    /// overlap, and no wake time would be accepted. The answers to the
    /// questions this stop raises have the exception too (`answersStop`). The
    /// Lock Screen's stop is `stop` alone: it has nowhere to ask.
    /// - Parameter end: nil: a time the clocks skip.
    static func stopSleep(id: UUID, at end: Date?, lengthConfirmed: Bool = false,
                          now: Date = AppClock.now, in context: ModelContext) -> SleepLogResult {
        guard let entry = runningSleep(id: id, in: context) else { return .gone }
        let draft = SleepRecordDraft(id: id, start: entry.startTime, end: .at(end), type: entry.type)
        switch check(draft, isStop: true, lengthConfirmed: lengthConfirmed, now: now, in: context) {
        case .refused(let problem):
            return .refused(problem)
        case .times(let start, let end):
            // It can take the exact second the sleep before it ended.
            entry.startTime = start
            return stop(entryID: id, kind: .sleep, at: end ?? now, in: context) ? .saved : .gone
        }
    }

    /// Moves a running sleep's start; its type and place stay. No start hook:
    /// the sleep began before, and the plan's reminders follow every save.
    /// - Parameter start: nil: a time the clocks skip.
    static func setStart(_ start: Date?, ofRunning id: UUID, lengthConfirmed: Bool = false,
                         now: Date = AppClock.now, in context: ModelContext) -> SleepLogResult {
        guard let entry = runningSleep(id: id, in: context) else { return .gone }
        let draft = SleepRecordDraft(id: id, start: start, end: .open, type: entry.type)
        switch check(draft, lengthConfirmed: lengthConfirmed, now: now, in: context) {
        case .refused(let problem):
            return .refused(problem)
        case .times(let start, _):
            entry.startTime = start
            saveTimerChange(in: context)
            return .saved
        }
    }

    /// Nothing to check: the times stay. Writes nothing once the sleep has
    /// stopped.
    static func setType(_ type: SleepEntry.SleepType, ofRunning id: UUID, in context: ModelContext) {
        guard let entry = runningSleep(id: id, in: context), entry.type != type else { return }
        entry.type = type
        saveTimerChange(in: context)
    }

    /// Changes a stopped sleep's type through the check every record takes: a
    /// night and a nap can be of different lengths. Returns what stopped it.
    /// Writes nothing when it has that type, runs again or was deleted, and
    /// none of these is a problem.
    static func setType(_ type: SleepEntry.SleepType, ofStopped id: UUID, answersStop: Bool = false,
                        lengthConfirmed: Bool = false, now: Date = AppClock.now,
                        in context: ModelContext) -> SleepRecordProblem? {
        guard let entry = sleep(id: id, in: context), let end = entry.endTime, entry.type != type else { return nil }
        return save(SleepRecordDraft(id: id, start: entry.startTime, end: .at(end), type: type),
                    location: entry.location, answersStop: answersStop, lengthConfirmed: lengthConfirmed,
                    now: now, in: context)
    }

    /// "Continue Timer": the stopped sleep runs again from its own start, so
    /// the time since the stop counts as sleep. Its type and place stay. No
    /// start hook, and no check either: it ran as it is before the stop, and
    /// no sleep came after it. Returns false and writes nothing when the
    /// store's sleeps or the clock no longer allow it.
    @discardableResult
    static func continueSleep(id: UUID, settings: SleepPlanDeviceSettings = SleepPlanDeviceSettings(),
                              now: Date = AppClock.now, in context: ModelContext) -> Bool {
        guard SleepPlanReading.canContinue(id, in: context, now: now),
              let entry = sleep(id: id, in: context) else { return false }
        // Before the save: the Live Activity it starts reads it.
        settings.setContinuedSleep(id)
        entry.endTime = nil
        saveTimerChange(in: context)
        return true
    }

    private static func runningSleep(id: UUID, in context: ModelContext) -> SleepEntry? {
        sleep(id: id, in: context).flatMap { $0.isActive ? $0 : nil }
    }

    private static func saveTimerChange(in context: ModelContext) {
        try? context.save()
        WidgetRefresh.entriesChanged()
        afterChange()
    }

    // MARK: Sleep records

    /// Saves a sleep from any form, new or edited, or returns why not. The
    /// check is here rather than in the forms, so no form can save a sleep
    /// without it, and it reads the store: a screen's query can be behind a
    /// timer the Lock Screen has just stopped. Not checked: "Continue Timer"
    /// (`continueSleep`), the Lock Screen's stop and, with the plan off, the
    /// add form and both ends of a timer. Undo (`restore`) looks for an
    /// overlap only.
    ///
    /// A draft without an end is a running sleep, so its timer runs from the
    /// given start, and its Live Activity too where one so old is started. An
    /// edit whose record was deleted meanwhile writes nothing.
    /// - Parameters:
    ///   - answersStop: the answer to a question a stop raised, which has the
    ///     stop's exception (`stopSleep`).
    ///   - lengthConfirmed: the parent has said the length is right.
    static func save(_ draft: SleepRecordDraft, location: SleepEntry.SleepLocation?,
                     answersStop: Bool = false, lengthConfirmed: Bool = false, now: Date = AppClock.now,
                     in context: ModelContext) -> SleepRecordProblem? {
        let times: (start: Date, end: Date?)
        switch check(draft, isStop: answersStop, lengthConfirmed: lengthConfirmed, now: now, in: context) {
        case .refused(let problem): return problem
        case .times(let start, let end): times = (start, end)
        }

        let baby = firstBaby(in: context)
        let entry: SleepEntry
        if let id = draft.id {
            guard let edited = sleep(id: id, in: context) else { return nil }
            entry = edited
            entry.startTime = times.start
            entry.type = draft.type
            entry.location = location
        } else {
            entry = SleepEntry(startTime: times.start, type: draft.type, location: location)
            entry.baby = baby
            context.insert(entry)
        }
        entry.endTime = times.end
        try? context.save()
        WidgetRefresh.entriesChanged()
        if times.end == nil {
            NotificationManager.shared.onSleepStarted(
                ageMonths: baby?.ageInMonths ?? 0,
                babyName: baby?.name ?? "baby.default_name".l,
                isNight: draft.type == .night
            )
        }
        // No hook for an end: only the day plan saves here, and its reminders
        // are rebuilt on every save.
        afterChange()
        return nil
    }

    private enum Checked {
        case refused(SleepRecordProblem)
        /// What to store: it can differ from the draft by seconds.
        case times(start: Date, end: Date?)
    }

    /// - Parameter isStop: a stop, or an answer to a question it raised. A
    ///   running sleep that the stored record already runs over is then not
    ///   compared; one started after the stop still is.
    private static func check(_ draft: SleepRecordDraft, isStop: Bool = false, lengthConfirmed: Bool,
                              now: Date, in context: ModelContext) -> Checked {
        let records = sleepPieces(in: context)
        let stored = isStop ? records.first { $0.id == draft.id } : nil
        let compared = records.filter { other in
            guard let stored, other.isRunning else { return true }
            return SleepRecordCheck.overlapped(start: stored.start, end: stored.end, ignoring: [stored.id],
                                               among: [other]) == nil
        }
        var saneMinutes: Int?
        // The length is the last check, so without it all the others still run.
        if !lengthConfirmed, let baby = firstBaby(in: context), let start = draft.start {
            saneMinutes = SleepRecordCheck.saneMinutes(type: draft.type, birthDate: baby.birthDate,
                                                       gestationalWeeks: baby.gestationalWeeks, start: start)
        }
        if let problem = SleepRecordCheck.problem(with: draft, among: compared,
                                                  saneMinutes: saneMinutes, now: now) {
            return .refused(problem)
        }
        guard let start = draft.start else { return .refused(.skippedTime(.start)) }
        var end: Date?
        if case .at(let time) = draft.end { end = time }
        let times = SleepRecordCheck.aligned(start: start, end: end, ignoring: draft.id, among: records)
        return .times(start: times.start, end: times.end)
    }

    /// Brings a deleted sleep back as it was, or returns the sleep that has
    /// taken its time since and writes nothing.
    static func restore(_ record: SleepRecordSnapshot, in context: ModelContext) -> SleepPiece? {
        // Already back: never a second record with its id.
        guard sleep(id: record.id, in: context) == nil else { return nil }
        if let other = record.timeTaken(among: sleepPieces(in: context)) { return other }
        let entry = record.makeEntry()
        entry.baby = firstBaby(in: context)
        context.insert(entry)
        try? context.save()
        WidgetRefresh.entriesChanged()
        afterChange()
        return nil
    }

    static func sleep(id: UUID, in context: ModelContext) -> SleepEntry? {
        fetchOne(SleepEntry.self, id: id, in: context)
    }

    /// Every sleep in the store, for the record check.
    static func sleepPieces(in context: ModelContext) -> [SleepPiece] {
        ((try? context.fetch(FetchDescriptor<SleepEntry>())) ?? []).map { SleepPiece($0) }
    }

    // MARK: Delete

    static func delete(feedings: [FeedingEntry], in context: ModelContext) {
        feedings.forEach { context.delete($0) }
        try? context.save()
        WidgetRefresh.entriesChanged()
        let remaining = (try? context.fetch(feedsNewestFirst)) ?? []
        NotificationManager.shared.onFeedingDeleted(
            ageMonths: firstBaby(in: context)?.ageInMonths ?? 0,
            runningBreastfeedStart: runningBreastfeedStart(in: context),
            remainingFeedingTimes: Array(remaining.prefix(FeedingRhythm.rhythmWindow).map(\.startTime)),
            dayPlanOn: dayPlanOn()
        )
        afterChange()
    }

    static func delete(sleeps: [SleepEntry], in context: ModelContext) {
        sleeps.forEach { context.delete($0) }
        try? context.save()
        WidgetRefresh.entriesChanged()
        let remaining = (try? context.fetch(
            FetchDescriptor<SleepEntry>(sortBy: [SortDescriptor(\.startTime, order: .reverse)]))) ?? []
        NotificationManager.shared.onSleepDeleted(
            ageMonths: firstBaby(in: context)?.ageInMonths ?? 0,
            remainingActive: remaining.contains { $0.isActive },
            lastRemainingSleepEnd: remaining.compactMap(\.endTime).max()
        )
        afterChange()
    }

    // MARK: Store reads

    /// The screens use `babies.first` sorted by creation; so does this.
    private static func firstBaby(in context: ModelContext) -> Baby? {
        var descriptor = FetchDescriptor<Baby>(sortBy: [SortDescriptor(\.createdAt)])
        descriptor.fetchLimit = 1
        return (try? context.fetch(descriptor))?.first
    }

    private static var feedsNewestFirst: FetchDescriptor<FeedingEntry> {
        FetchDescriptor<FeedingEntry>(sortBy: [SortDescriptor(\.startTime, order: .reverse)])
    }

    /// The newest starts, newest first: the feedings the rhythm learns from.
    static func recentFeedingTimes(in context: ModelContext) -> [Date] {
        var descriptor = feedsNewestFirst
        descriptor.fetchLimit = FeedingRhythm.rhythmWindow
        return ((try? context.fetch(descriptor)) ?? []).map(\.startTime)
    }

    /// The start of the newest breastfeed still running, which the long-feed
    /// alert counts from. Callers read it after their change is saved.
    static func runningBreastfeedStart(in context: ModelContext) -> Date? {
        let descriptor = FetchDescriptor<FeedingEntry>(predicate: #Predicate { $0.endTime == nil },
                                                       sortBy: [SortDescriptor(\.startTime, order: .reverse)])
        // The type is matched here, not in the predicate: SwiftData cannot
        // reliably compare a stored enum inside #Predicate.
        return ((try? context.fetch(descriptor)) ?? []).first { $0.type == .breast }?.startTime
    }

    private static func fetchOne(_: FeedingEntry.Type, id: UUID, in context: ModelContext) -> FeedingEntry? {
        var descriptor = FetchDescriptor<FeedingEntry>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return (try? context.fetch(descriptor))?.first
    }

    private static func fetchOne(_: SleepEntry.Type, id: UUID, in context: ModelContext) -> SleepEntry? {
        var descriptor = FetchDescriptor<SleepEntry>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return (try? context.fetch(descriptor))?.first
    }
}
