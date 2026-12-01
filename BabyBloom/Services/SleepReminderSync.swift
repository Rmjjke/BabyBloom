import CoreData
import Foundation
import os
import SwiftData
import UIKit
import UserNotifications

/// Keeps this device's sleep reminders in step with the day plan: it reads
/// the store, asks `SleepReminderPlan` what should be pending and makes the
/// notification centre agree, removing every sleep reminder the plan no
/// longer wants.
///
/// A pass runs after every local store save, so a sleep logged, stopped from
/// the Live Activity, edited or deleted, and a schedule changed, are covered
/// without a call of their own; on a remote store change; when the clock or
/// the time zone jumps (midnight included); and, from `NotificationManager`,
/// on a language change, when notifications are allowed and on every
/// foregrounding and backgrounding.
///
/// With the day plan off it only removes its own requests: the 1.4.0 sleep
/// notifications stay `NotificationManager`'s.
@MainActor
final class SleepReminderSync {
    static let shared = SleepReminderSync()

    /// iOS keeps at most this many pending requests per app.
    nonisolated static let pendingLimit = 64

    private let center: NotificationCenterSeam
    private let context: @MainActor () -> ModelContext
    private let settings: SleepPlanDeviceSettings
    /// Where the medication switches live, for the budget.
    private let medicationDefaults: UserDefaults
    private let dayPlanOn: () -> Bool
    private let calendar: () -> Calendar

    private var isStarted = false
    private var observers: [NSObjectProtocol] = []
    private var pendingChange: Task<Void, Never>?
    /// The pass in flight. Each new pass waits for it, so the last one, read
    /// from the freshest store, is the one that lands.
    private var tail: Task<Void, Never>?
    private var backgroundTask = UIBackgroundTaskIdentifier.invalid
    /// Finished passes, for tests.
    private(set) var passes = 0

    private static let log = Logger(subsystem: "com.nenita.app", category: "Notifications")

    init(center: NotificationCenterSeam = SystemNotificationCenter(),
         context: @escaping @MainActor () -> ModelContext = { SharedStore.container.mainContext },
         settings: SleepPlanDeviceSettings = SleepPlanDeviceSettings(),
         medicationDefaults: UserDefaults = .standard,
         dayPlanOn: @escaping () -> Bool = { DayPlanFlag.isOn },
         calendar: @escaping () -> Calendar = { .current }) {
        self.center = center
        self.context = context
        self.settings = settings
        self.medicationDefaults = medicationDefaults
        self.dayPlanOn = dayPlanOn
        self.calendar = calendar
    }

    /// Subscribes once: the root `.onAppear` fires again on a language change.
    func start() {
        guard !isStarted else { return }
        isStarted = true
        // Block observers: `Notification` is not Sendable and cannot cross
        // onto the main actor under Swift 6.
        observers.append(NotificationCenter.default.addObserver(
            forName: ModelContext.didSave, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.storeSaved() }
        })
        observers.append(NotificationCenter.default.addObserver(
            forName: .NSPersistentStoreRemoteChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.remoteStoreChanged() }
        })
        // Midnight, a clock set by hand, a new time zone: tomorrow's chain
        // may have become today's, and the planned times moved.
        observers.append(NotificationCenter.default.addObserver(
            forName: UIApplication.significantTimeChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { _ = self?.rebuild() }
        })
        rebuild()
    }

    /// A stop from the Live Activity saves while the app runs in the
    /// background, where it may be suspended before the pass lands.
    private func storeSaved() {
        if UIApplication.shared.applicationState == .background {
            rebuildBeforeSuspension()
        } else {
            rebuild()
        }
    }

    /// Remote changes can come in bursts; one pass per burst.
    private func remoteStoreChanged() {
        pendingChange?.cancel()
        pendingChange = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            self?.rebuild()
        }
    }

    /// One pass, from the store as it is when the pass runs.
    /// - Parameter now: the moment to plan from; `AppClock.now` by default.
    @discardableResult
    func rebuild(now: Date? = nil) -> Task<Void, Never> {
        let previous = tail
        let pass = Task { [weak self] in
            await previous?.value
            guard let self else { return }
            let moment = now ?? AppClock.now
            if dayPlanOn() {
                let fitted = SleepReminderPlan.fit(self.wanted(now: moment), room: await self.room(now: moment))
                await apply(fitted, now: moment)
            } else {
                await removeOwn()
            }
            passes += 1
            NotificationManager.shared.logPendingIfAsked()
        }
        tail = pass
        return pass
    }

    /// A pass held open by a background task: the app may be suspended right
    /// after, and the pass awaits the notification centre.
    func rebuildBeforeSuspension() {
        endBackgroundTask()
        let id = UIApplication.shared.beginBackgroundTask(withName: "sleep reminders") { [weak self] in
            self?.endBackgroundTask()
        }
        backgroundTask = id
        let pass = rebuild()
        Task { [weak self] in
            await pass.value
            // Only its own: a later backgrounding may have begun another.
            if self?.backgroundTask == id { self?.endBackgroundTask() }
        }
    }

    private func endBackgroundTask() {
        guard backgroundTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(backgroundTask)
        backgroundTask = .invalid
    }

    // MARK: Reading

    /// What the plan wants pending now, before the budget.
    func wanted(now: Date) -> [SleepReminderPlan.Reminder] {
        guard let input = Self.input(in: context(), settings: settings, now: now, calendar: calendar()) else {
            return []
        }
        return SleepReminderPlan.make(input) { String(format: "dayplan.approx_fmt".l, $0.appTimeOfDay) }
    }

    /// Today's plan for the first baby, as the screens read it.
    static func input(in context: ModelContext, settings: SleepPlanDeviceSettings, now: Date,
                      calendar: Calendar) -> SleepReminderPlan.Input? {
        var first = FetchDescriptor<Baby>(sortBy: [SortDescriptor(\.createdAt)])
        first.fetchLimit = 1
        guard let baby = (try? context.fetch(first))?.first else { return nil }

        let since = calendar.startOfDay(for: now).addingTimeInterval(-SleepDays.lookBack)
        let recent = FetchDescriptor<SleepEntry>(predicate: #Predicate { $0.startTime >= since || $0.endTime == nil })
        // Every sleep, as the screens count them: the app keeps one baby.
        let entries = (try? context.fetch(recent)) ?? []
        // The oldest record tells a first day from a day with history.
        var oldest = FetchDescriptor<SleepEntry>(sortBy: [SortDescriptor(\.startTime)])
        oldest.fetchLimit = 1
        let earliest = (try? context.fetch(oldest))?.first.map(SleepPiece.init)

        let row = SleepUsualTable.row(birthDate: baby.birthDate, gestationalWeeks: baby.gestationalWeeks, now: now)
        let schedule = baby.sleepSchedule
        let base = SleepBasePlan.make(row: row, schedule: schedule)
        // Tomorrow may be a month birthday: its chain reads its own row.
        let tomorrowNoon = calendar.date(byAdding: .hour, value: 36, to: calendar.startOfDay(for: now)) ?? now
        let tomorrow = SleepBasePlan.make(
            row: SleepUsualTable.row(birthDate: baby.birthDate, gestationalWeeks: baby.gestationalWeeks, now: tomorrowNoon),
            schedule: schedule)
        let today = SleepToday.read(pieces: entries.map(SleepPiece.init), earliest: earliest,
                                    rule: baby.sleepJoinRule, expectedNaps: base.napCount, now: now, calendar: calendar)
        let plan = SleepDayPlan.make(row: row, schedule: schedule, facts: today.facts, now: today.nowMinutes)
        var kinds: [SleepPlanDeviceSettings.ReminderKind: SleepPlanDeviceSettings.Reminder] = [:]
        for kind in SleepPlanDeviceSettings.ReminderKind.allCases { kinds[kind] = settings.reminder(kind) }
        return SleepReminderPlan.Input(today: today, plan: plan, tomorrow: tomorrow, row: row, schedule: schedule,
                                       settings: kinds, own: settings.ownReminders, now: now, calendar: calendar)
    }

    /// The requests left for sleep: the limit, less the ids the notification
    /// manager keeps for itself and the medication reminders, which are never
    /// given up for a sleep one. The medication count is the larger of what
    /// is pending and what its plan wants, so a medication pass still to run
    /// finds its room.
    func room(now: Date) async -> Int {
        let pending = await center.pending().map(\.identifier)
        let medicationPending = pending.filter { $0.hasPrefix(MedicationReminderPlan.identifierPrefix) }.count
        let medicationWanted = MedicationReminderPlan.reminders(
            for: MedicationReminderSync.courses(in: context(), now: now, defaults: medicationDefaults)).count
        return Self.pendingLimit - NotificationManager.reservedIdentifiers.count
            - max(medicationPending, medicationWanted)
    }

    // MARK: Applying

    /// Makes the centre hold exactly `wanted` among the sleep plan's ids and
    /// drops the 1.4.0 wake-window request the plan replaces. Every wanted
    /// request is added again: the same id replaces the old one, so a moved
    /// time or a new language takes effect.
    func apply(_ wanted: [SleepReminderPlan.Reminder], now: Date) async {
        let keep = Set(wanted.map(\.id))
        let pending = await center.pending().map(\.identifier)
        let stale = pending.filter { SleepReminderPlan.owns($0) && !keep.contains($0) }
            + pending.filter { $0 == NotificationManager.wakeWindowIdentifier }
        if !stale.isEmpty { center.remove(stale) }

        // `-BBSleepReminderFireIn s` fires every sleep request s seconds from
        // the real clock, once, with the words of its planned time: a plan
        // built under a pinned clock is hours away on the real one.
        let lever = SleepReminderFireLever.lever

        for reminder in wanted {
            let fire: UNNotificationTrigger = lever > 0
                ? UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(lever), repeats: false)
                : Self.trigger(reminder.trigger, now: now, calendar: calendar())
            center.add(UNNotificationRequest(identifier: reminder.id, content: Self.content(reminder),
                                             trigger: fire))
        }
        Self.log.info("sleep reminders: \(wanted.count, privacy: .public) pending, \(stale.count, privacy: .public) removed")
    }

    /// With the plan off: its requests go, the 1.4.0 ones stay. "Still
    /// sleeping?" keeps its id across both, so it is left to the manager.
    private func removeOwn() async {
        let stale = await center.pending().map(\.identifier)
            .filter { SleepReminderPlan.owns($0) && $0 != SleepReminderPlan.stillSleepingID }
        if !stale.isEmpty { center.remove(stale) }
    }

    /// The words are resolved now; a language change runs a new pass, which
    /// writes them again, so the requests carry no words of their own.
    static func content(_ reminder: SleepReminderPlan.Reminder) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = resolve(reminder.title)
        content.body = resolve(reminder.body)
        content.sound = .default
        content.interruptionLevel = reminder.timeSensitive ? .timeSensitive : .active
        return content
    }

    static func resolve(_ text: SleepReminderPlan.Text) -> String {
        switch text {
        case .literal(let words): return words
        case .key(let key, let args): return args.isEmpty ? key.l : String(format: key.l, arguments: args)
        }
    }

    static func trigger(_ trigger: SleepReminderPlan.Trigger, now: Date, calendar: Calendar) -> UNNotificationTrigger {
        switch trigger {
        case .at(let date):
            // A clock time: a time-zone or daylight change keeps it on the
            // clock the plan named.
            let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            return UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)
        case .daily(let minutes):
            let clock = ((minutes % 1440) + 1440) % 1440
            return UNCalendarNotificationTrigger(dateMatching: DateComponents(hour: clock / 60, minute: clock % 60),
                                                 repeats: true)
        case .after(let date):
            // Elapsed time: "Still sleeping?" counts from the sleep's start.
            return UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSince(now)), repeats: false)
        }
    }
}
