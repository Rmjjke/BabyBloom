import Foundation
import SwiftData

/// The one place a feeding or sleep timer starts, stops, changes side or is
/// deleted, and where the day plan's sleep form and Undo save a record. The
/// screens, the Live Activity's Stop intent and the widget's Start feeding
/// button all come through here, so each change gets the same side effects
/// wherever it is made: save, widget reload, the reminder hook (a side change,
/// a finished record's save and Undo have none), and a Live Activity reconcile.
///
/// The review prompt is NOT here: it is a view concern, and a stop made from the
/// Lock Screen must never ask for a review. Views call it themselves
/// after a `stop` that returned true.
@MainActor
enum TimerActions {

    /// Runs after every mutation. A seam for the unit tests, which swap it out
    /// so an in-memory store never reconciles real activities on the simulator.
    static var afterChange: @MainActor () -> Void = { LiveActivitySync.shared.reconcile() }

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
            isActiveBF: true,
            recentFeedingTimes: recent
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
            NotificationManager.shared.onFeedingTimerStopped(ageMonths: ageMonths)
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

    // MARK: Sleep records

    /// Saves a sleep from any form, new or edited, or returns why not. The
    /// check is here rather than in the forms, so no form can save a sleep
    /// without it, and it reads the store: a screen's query can be behind a
    /// timer the Lock Screen has just stopped. A timer's own start and stop,
    /// at now, are not checked.
    ///
    /// A draft without an end is a running sleep, so its timer runs from the
    /// given start, and its Live Activity too where one so old is started. An
    /// edit whose record was deleted meanwhile writes nothing.
    /// - Parameter lengthConfirmed: the parent has said the length is right.
    static func save(_ draft: SleepRecordDraft, location: SleepEntry.SleepLocation?,
                     lengthConfirmed: Bool = false, now: Date = AppClock.now,
                     in context: ModelContext) -> SleepRecordProblem? {
        let baby = firstBaby(in: context)
        let records = sleepPieces(in: context)
        var saneMinutes: Int?
        // The length is the last check, so without it all the others still run.
        if !lengthConfirmed, let baby, let start = draft.start {
            saneMinutes = SleepRecordCheck.saneMinutes(type: draft.type, birthDate: baby.birthDate,
                                                       gestationalWeeks: baby.gestationalWeeks, start: start)
        }
        if let problem = SleepRecordCheck.problem(with: draft, among: records,
                                                  saneMinutes: saneMinutes, now: now) {
            return problem
        }
        guard let start = draft.start else { return .skippedTime(.start) }
        var end: Date?
        if case .at(let time) = draft.end { end = time }
        let times = SleepRecordCheck.aligned(start: start, end: end, ignoring: draft.id, among: records)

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
            remainingActive: remaining.contains { $0.isActive },
            remainingFeedingTimes: Array(remaining.prefix(7).map(\.startTime))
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

    private static func recentFeedingTimes(in context: ModelContext) -> [Date] {
        var descriptor = feedsNewestFirst
        descriptor.fetchLimit = 7
        return ((try? context.fetch(descriptor)) ?? []).map(\.startTime)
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
