import Foundation
import os
import SwiftData

/// The widget's "Fell Asleep" and "Woke Up", run in the app's process by
/// their intents. They save through the app's own start and stop, checks
/// included, and never ask anything: the widget has nowhere to ask, so a
/// question is left for the next opening and a refusal for the widget to show.
/// App target only: the extension never writes the store.
@MainActor
enum WidgetSleepTap {
    enum Action: Equatable, Sendable {
        case fellAsleep
        /// The running sleep the widget showed; its timeline can be behind.
        case wokeUp(UUID)
    }

    enum Outcome: Equatable, Sendable {
        case started(UUID)
        case stopped
        /// Nothing written; the widget says why.
        case refused(WidgetRefusal.Reason)
        /// Before onboarding: a sleep would wait there with nobody's baby.
        case refusedNoBaby
        /// Nothing written and nothing to say: the release is off, the tap
        /// is the second of a double tap, or the clock was set back under it.
        case refusedSilently
    }

    /// A tap this soon after the widget's own saved one is the same tap
    /// twice: the reload may already have swapped the capsule, so a second
    /// "Fell Asleep" would stop the sleep it started, or a second "Woke Up"
    /// start a new one. The app's buttons hold for the same reason.
    static let doubleTapWindow: TimeInterval = 3
    static let lastSavedKey = "bb.widget.sleepLastSaved"

    private static let log = Logger(subsystem: "com.nenita.app", category: "Widget")

    static func run(_ action: Action, now: Date, settings: SleepPlanDeviceSettings = SleepPlanDeviceSettings(),
                    calendar: Calendar = .current, lastSaved: Date? = nil, in context: ModelContext) -> Outcome {
        // A capsule placed while the release was on can outlive it.
        guard ReleaseFlag.rhythm.isOn else { return .refusedSilently }
        if let lastSaved, (0..<doubleTapWindow).contains(now.timeIntervalSince(lastSaved)) {
            return .refusedSilently
        }
        switch action {
        case .fellAsleep:
            return start(now: now, settings: settings, calendar: calendar, in: context)
        case .wokeUp(let id):
            return stop(id, now: now, settings: settings, in: context)
        }
    }

    /// `run` and everything a tap does after it, but the waits. Returns the
    /// reminder pass, which the caller awaits with the Live Activity's
    /// settle before iOS suspends a background launch.
    static func perform(_ action: Action, now: Date, settings: SleepPlanDeviceSettings = SleepPlanDeviceSettings(),
                        calendar: Calendar = .current, refusals: UserDefaults = AppGroupDefaults.shared,
                        reminders: SleepReminderSync = .shared,
                        in context: ModelContext) -> (outcome: Outcome, pass: Task<Void, Never>) {
        let lastSaved = refusals.object(forKey: lastSavedKey) as? Date
        let outcome = run(action, now: now, settings: settings, calendar: calendar, lastSaved: lastSaved,
                          in: context)
        log.info("widget.sleepTap outcome=\(outcome.logged, privacy: .public)")
        switch outcome {
        case .started, .stopped:
            DayPlanUsage.record(.widgetSleepLogged(outcome == .stopped ? .wokeUp : .fellAsleep))
            WidgetRefusal.clear(in: refusals)
            refusals.set(now, forKey: lastSavedKey)
            // A widget-only week plans its Monday notification here.
            NotificationManager.shared.rescheduleWeeklySummary()
        case .refused(let reason):
            WidgetRefusal.store(WidgetRefusal(reason: reason, at: now), in: refusals)
            // Nothing was saved, but the activity may show a sleep that has
            // ended elsewhere.
            TimerActions.afterChange()
        case .refusedNoBaby, .refusedSilently:
            TimerActions.afterChange()
        }
        // A refusal saves nothing, so nothing else would reload the line.
        WidgetRefresh.entriesChanged()
        // A background launch has no scene, so the sync may not observe the save.
        return (outcome, reminders.rebuild(now: now))
    }

    // MARK: -

    private static func start(now: Date, settings: SleepPlanDeviceSettings, calendar: Calendar,
                              in context: ModelContext) -> Outcome {
        guard ((try? context.fetchCount(FetchDescriptor<Baby>())) ?? 0) > 0 else { return .refusedNoBaby }
        // Read from the store: the timeline can be a minute behind a sleep
        // started in the app.
        guard runningSleepID(in: context) == nil else { return .refused(.running) }
        switch TimerActions.startSleep(at: now, lengthConfirmed: true, now: now, calendar: calendar, in: context) {
        case .saved:
            guard let id = runningSleepID(in: context) else { return .refusedSilently }
            let due = SleepPlanReading.questions(about: id, after: .start(viaEarlier: false), in: context,
                                                 settings: settings, now: now, calendar: calendar)
            let saved = TimerActions.sleep(id: id, in: context).map { SleepPiece($0) }
            settings.setStartToCheck(due.isEmpty ? nil : saved.flatMap(SleepStartToCheck.init))
            return .started(id)
        case .refused(.overlap(let other, _)) where other.isRunning:
            return .refused(.running)
        case .refused, .gone:
            // Not expected with now as the start; nothing was written.
            return .refusedSilently
        }
    }

    private static func stop(_ id: UUID, now: Date, settings: SleepPlanDeviceSettings,
                             in context: ModelContext) -> Outcome {
        // Length confirmed: the length alert has no place on a widget, and
        // the Lock Screen's stop saves it as it is too.
        switch TimerActions.stopSleep(id: id, at: now, lengthConfirmed: true, now: now, in: context) {
        case .saved:
            // Counted as any finished sleep; a continued one was counted at
            // its first stop. No review prompt: the parent is not in the app.
            if settings.countsStop(of: id) { Analytics.shared.noteEntrySaved(.sleep) }
            let saved = TimerActions.sleep(id: id, in: context).map { SleepPiece($0) }
            settings.setStopToCheck(saved.flatMap(SleepStopToCheck.init))
            return .stopped
        case .refused(.overlap):
            return .refused(.overlap)
        case .gone:
            return .refused(.ended)
        case .refused:
            return .refusedSilently
        }
    }

    /// The newest, as the in-app start's question reads it.
    private static func runningSleepID(in context: ModelContext) -> UUID? {
        var newest = FetchDescriptor<SleepEntry>(predicate: #Predicate { $0.endTime == nil },
                                                 sortBy: [SortDescriptor(\.startTime, order: .reverse)])
        newest.fetchLimit = 1
        return (try? context.fetch(newest))?.first?.id
    }

    // MARK: - Simulator lever

    #if targetEnvironment(simulator)
    private static var hasRunLever = false

    /// `-BBWidgetSleepTap fellAsleep|wokeUp` runs the intent itself, the whole
    /// background path, so a check sees the store, the Live Activity, the
    /// reminders and the refusal without a placed widget. "wokeUp" stops the
    /// newest running sleep; with none it stops a sleep that never was.
    /// Once per process: the root's onAppear fires again on a language change.
    static func applyLaunchLever(in context: ModelContext, arguments: UserDefaults = .standard) {
        guard !hasRunLever, let raw = arguments.string(forKey: "BBWidgetSleepTap") else { return }
        hasRunLever = true
        switch raw {
        case "fellAsleep":
            Task { _ = try? await StartSleepIntent().perform() }
        case "wokeUp":
            let id = runningSleepID(in: context) ?? UUID()
            Task { _ = try? await StopSleepIntent(sleepID: id).perform() }
        default:
            // A typo would run a check on a tap that never happened.
            log.fault("-BBWidgetSleepTap \(raw, privacy: .public) is not fellAsleep or wokeUp")
            fatalError("-BBWidgetSleepTap \(raw) is not fellAsleep or wokeUp")
        }
    }
    #endif
}

private extension WidgetSleepTap.Outcome {
    /// No ids: the line is read from log captures.
    var logged: String {
        switch self {
        case .started: "started"
        case .stopped: "stopped"
        case .refused(let reason): "refused.\(reason.rawValue)"
        case .refusedNoBaby: "refusedNoBaby"
        case .refusedSilently: "refusedSilently"
        }
    }
}
