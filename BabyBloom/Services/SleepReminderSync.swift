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
/// on a language change, when notifications are allowed or refused and on
/// every foregrounding and backgrounding. While the app runs, also at the
/// moment time alone next changes the plan (`SleepReminderPlan.nextChange`);
/// there is no background task for it: the next opening plans again. With
/// notifications refused no sleep request stays pending.
@MainActor
final class SleepReminderSync {
    static let shared = SleepReminderSync()

    /// iOS keeps at most this many pending requests per app.
    nonisolated static let pendingLimit = 64

    /// Sleep requests the app no longer makes, removed on every pass: a
    /// parent updating straight from 1.4.0 may still have its wake-window
    /// reminder pending, which the plan's reminders replace. Its "Still
    /// sleeping?" shared the plan's id and goes with the plan's own.
    nonisolated static let legacyIdentifiers = ["bb.sleep.wake_window"]

    private let center: NotificationCenterSeam
    private let context: @MainActor () -> ModelContext
    private let settings: SleepPlanDeviceSettings
    /// Where the medication switches live, for the budget.
    private let medicationDefaults: UserDefaults
    private let calendar: () -> Calendar
    private let mode: () -> SleepPlanMode
    private let permission: () async -> NotificationPermission.State

    private var isStarted = false
    private var observers: [NSObjectProtocol] = []
    private var pendingChange: Task<Void, Never>?
    /// The pass in flight. Each new pass waits for it, so the last one, read
    /// from the freshest store, is the one that lands.
    private var tail: Task<Void, Never>?
    private var backgroundTask = UIBackgroundTaskIdentifier.invalid
    private var timePasses: Task<Void, Never>?
    /// The moment the last pass waits for to plan again, for tests.
    private(set) var nextChange: Date?
    /// Finished passes, for tests.
    private(set) var passes = 0

    private static let log = Logger(subsystem: "com.nenita.app", category: "Notifications")

    init(center: NotificationCenterSeam = SystemNotificationCenter(),
         context: @escaping @MainActor () -> ModelContext = { SharedStore.container.mainContext },
         settings: SleepPlanDeviceSettings = SleepPlanDeviceSettings(),
         medicationDefaults: UserDefaults = .standard,
         calendar: @escaping () -> Calendar = { .current },
         mode: @escaping () -> SleepPlanMode = { SleepPlanModeSource.shared.mode },
         permission: @escaping () async -> NotificationPermission.State = { await NotificationPermission.current() }) {
        self.center = center
        self.context = context
        self.settings = settings
        self.medicationDefaults = medicationDefaults
        self.calendar = calendar
        self.mode = mode
        self.permission = permission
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
            let input = Self.input(in: self.context(), settings: self.settings, mode: self.mode(), now: moment,
                                   calendar: self.calendar())
            // Refused: the requests would never show, and a later allow
            // plans them again.
            let refused = await self.permission() == .denied
            let wanted = refused ? [] : input.map(Self.make) ?? []
            let fitted = SleepReminderPlan.fit(wanted, room: await self.room(now: moment))
            await apply(fitted, now: moment)
            var change: Date?
            if !refused, let input {
                // Up to a plan per minute until bedtime: off the main actor.
                let (today, row, schedule, fit, calendar) = (input.today, input.row, input.schedule, input.fit,
                                                             input.calendar)
                change = await Task.detached(priority: .utility) {
                    SleepReminderPlan.nextChange(today: today, row: row, schedule: schedule, fit: fit,
                                                 calendar: calendar)
                }.value
            }
            waitForChange(change, from: moment)
            passes += 1
            NotificationManager.shared.logPendingIfAsked()
        }
        tail = pass
        return pass
    }

    /// "Put down now": the rest of the day, its reminders included, is
    /// planned from the tap.
    @discardableResult
    func putDownNow(_ tap: SleepPutDown) -> Task<Void, Never> {
        settings.setPutDown(tap)
        return rebuild(now: tap.at)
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

    /// One pass more at `moment`, measured from the pass's own clock: on a
    /// pinned clock that does not run, `moment` never comes, so none.
    private func waitForChange(_ moment: Date?, from now: Date) {
        timePasses?.cancel()
        nextChange = moment
        // A moment already past is no change to wait for: a pass every
        // second would follow.
        guard let moment, moment > now, !AppClock.isPinned || AppClock.pinTicks else { return }
        let delay = moment.timeIntervalSince(now)
        timePasses = Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled else { return }
            self?.rebuild()
        }
    }

    /// What the plan wants pending now, before the budget.
    func wanted(now: Date) -> [SleepReminderPlan.Reminder] {
        guard let input = Self.input(in: context(), settings: settings, mode: mode(), now: now,
                                     calendar: calendar()) else {
            return []
        }
        return Self.make(input)
    }

    private static func make(_ input: SleepReminderPlan.Input) -> [SleepReminderPlan.Reminder] {
        SleepReminderPlan.make(input) { String(format: "dayplan.approx_fmt".l, $0.appTimeOfDay) }
    }

    /// Today's plan for the first baby, as the screens read it.
    static func input(in context: ModelContext, settings: SleepPlanDeviceSettings,
                      mode: SleepPlanMode = SleepPlanModeSource.shared.mode, now: Date,
                      calendar: Calendar) -> SleepReminderPlan.Input? {
        guard let reading = SleepPlanReading(in: context, settings: settings, mode: mode, now: now,
                                             calendar: calendar) else { return nil }
        let baby = reading.baby
        // Tomorrow may be a month birthday: its chain takes both its row and
        // its schedule at tomorrow's age. Tomorrow takes the fit as it stands
        // now; today joins it once tonight's night starts, and the chain
        // follows at the first rebuild after midnight.
        let tomorrowNoon = calendar.date(byAdding: .hour, value: 36, to: calendar.startOfDay(for: now)) ?? now
        let month = SleepUsualTable.correctedAgeMonths(birthDate: baby.birthDate,
                                                       gestationalWeeks: baby.gestationalWeeks, now: tomorrowNoon)
        let tomorrow = SleepBasePlan.make(row: SleepUsualTable.row(month: month),
                                          schedule: baby.sleepSchedule(correctedAgeMonths: month), fit: reading.fit)
        var kinds: [SleepPlanDeviceSettings.ReminderKind: SleepPlanDeviceSettings.Reminder] = [:]
        for kind in SleepPlanDeviceSettings.ReminderKind.allCases { kinds[kind] = settings.reminder(kind) }
        return SleepReminderPlan.Input(today: reading.today, plan: reading.plan, tomorrow: tomorrow,
                                       row: reading.row, schedule: reading.schedule, fit: reading.fit,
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
    /// drops the `legacyIdentifiers`. Every wanted request is added again:
    /// the same id replaces the old one, so a moved time or a new language
    /// takes effect.
    func apply(_ wanted: [SleepReminderPlan.Reminder], now: Date) async {
        let keep = Set(wanted.map(\.id))
        let pending = await center.pending().map(\.identifier)
        let stale = pending.filter { SleepReminderPlan.owns($0) && !keep.contains($0) }
            + pending.filter { Self.legacyIdentifiers.contains($0) }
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
