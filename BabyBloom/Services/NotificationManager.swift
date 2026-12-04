import Foundation
import os
import UserNotifications

// MARK: - Notification Manager

final class NotificationManager: @unchecked Sendable {
    static let shared = NotificationManager()
    private init() {}

    // MARK: - Notification IDs

    private enum NID: String, CaseIterable {
        case feedingReminder     = "bb.feeding.reminder"
        case feedingActiveBF     = "bb.feeding.active.bf"
        case sleepWakeWindow     = "bb.sleep.wake_window"
        case sleepActive         = "bb.sleep.active"
        case diaperReminder      = "bb.diaper.reminder"
        case engageMeasurements  = "bb.engage.measurements"
        case engageMonthlyGrowth = "bb.engage.monthly_growth"
        case engageWeekly        = "bb.engage.weekly_summary"
        case engageIdle          = "bb.engage.idle"
        case growthWeighIn       = "bb.growth.weigh_in"
        case growthNewbornFlag   = "bb.growth.newborn_flag"
        case growthGainLow       = "bb.growth.gain_low"
    }

    /// The ids this manager keeps whatever the day plan: the sleep
    /// reminders' budget leaves them room. The wake window is the plan's to
    /// replace, and "Still sleeping?" is counted among the plan's.
    static var reservedIdentifiers: [String] {
        NID.allCases.filter { $0 != .sleepWakeWindow && $0 != .sleepActive }.map(\.rawValue)
    }

    /// 1.4.0's wake-window request, which the day plan's reminders replace.
    static let wakeWindowIdentifier = NID.sleepWakeWindow.rawValue

    // MARK: - UserDefaults keys

    private let kFirstFeeding    = "hasLoggedFirstFeeding"
    private let kFirstSleep      = "hasLoggedFirstSleep"
    private let kFirstGrowth     = "hasFirstGrowthEntry"
    private let kBabyName        = "bb.storedBabyName"
    private let kLastGainSignal  = "bb.growth.lastGainSignalAt"
    private let kWordedLanguage  = "bb.notifications.language"

    private static let log = Logger(subsystem: "com.nenita.app", category: "Notifications")

    /// Every add, cancel and read goes through here; tests swap in a fake.
    var center: NotificationCenterSeam = SystemNotificationCenter()

    // MARK: - Language

    /// After the app's language changes, in the app or in iOS Settings (which
    /// relaunches it): every pending request is written again in the new
    /// language, then the weekly summary and the medication reminders are
    /// planned again, so nothing waits for the next foregrounding.
    @MainActor
    func languageChanged() {
        UserDefaults.standard.set(LocalizationManager.shared.language.rawValue, forKey: kWordedLanguage)
        touched.withLock { $0.passes += 1 }
        Task { @MainActor in
            let ids = await NotificationRewording.reword(center: center, now: Date(),
                                                         skipping: { self.touched.withLock { $0.ids } })
            touched.withLock { state in
                state.passes -= 1
                if state.passes == 0 { state.ids = [] }
            }
            Self.log.info("language change: \(ids.count, privacy: .public) pending re-worded")
            // After the re-wording, which would otherwise put back the weekly
            // request it read before this pass replaced it.
            rescheduleWeeklySummary()
            MedicationReminderSync.shared.reconcile()
            SleepReminderSync.shared.rebuild()
        }
    }

    /// At launch, once the language is set: a change the app was not running
    /// for (the phone's language, with no choice made in the app) re-words
    /// what is pending, as a change in the app does.
    @MainActor
    func rewordIfLanguageMoved() {
        let current = LocalizationManager.shared.language.rawValue
        let worded = UserDefaults.standard.string(forKey: kWordedLanguage)
        if Self.shouldReword(worded: worded, current: current) {
            languageChanged()
        } else if worded == nil {
            UserDefaults.standard.set(current, forKey: kWordedLanguage)
        }
    }

    /// Nothing is known before the first launch that records the language:
    /// requests from earlier builds carry no words to re-word anyway.
    static func shouldReword(worded: String?, current: String) -> Bool {
        worded.map { $0 != current } ?? false
    }

    /// Ids posted or cancelled while a re-wording pass runs. Its snapshot of
    /// the pending list is older than them (an idle reminder posted again at
    /// foregrounding), so the pass skips them.
    private let touched = OSAllocatedUnfairLock(initialState: (passes: 0, ids: Set<String>()))

    private func touch(_ id: String) {
        touched.withLock { state in
            if state.passes > 0 { state.ids.insert(id) }
        }
    }

    // MARK: - Permission

    /// - Parameter completion: the user's answer, delivered on the main actor.
    ///   Onboarding's notifications page advances on EITHER answer, so it needs
    ///   the callback; the `@MainActor` on the type is what lets a SwiftUI page
    ///   pass a closure over its own (main-actor-isolated) state.
    func requestPermission(completion: (@MainActor @Sendable (Bool) -> Void)? = nil) {
        UNUserNotificationCenter.current()
            .requestAuthorization(options: [.alert, .sound, .badge]) { [weak self] granted, _ in
                Task { @MainActor in
                    await NotificationPermission.shared.refresh()
                    guard granted else { return }
                    self?.rescheduleWeeklySummary()
                    MedicationReminderSync.shared.reconcile()
                    SleepReminderSync.shared.rebuild()
                }
                guard let completion else { return }
                Task { @MainActor in completion(granted) }
            }
    }

    // MARK: - App lifecycle

    /// Backgrounding is the other half of the weekly plan: entries are only
    /// made while the app runs, so this pass sees every one of them.
    /// At `.background` the app may be suspended right after the call: the
    /// weekly request goes out before this returns, and the medication pass
    /// holds a background task until it lands. That pass also re-words a
    /// pending reminder after a language change.
    @MainActor
    func onAppBackgrounded() {
        rescheduleWeeklySummary()
        MedicationReminderSync.shared.reconcileBeforeSuspension()
        SleepReminderSync.shared.rebuildBeforeSuspension()
    }

    func onAppForegrounded() {
        // Weekly summary: re-planned from the store on every foreground, so a
        // permission granted after launch, a week that got its first entry or
        // the switch turned back on all take effect.
        Task { @MainActor in
            self.rescheduleWeeklySummary()
            // A permission granted in Settings while the app was away lets
            // the reminders be added again; the refresh redraws the switches.
            MedicationReminderSync.shared.reconcile()
            // The plan's times move with the clock while the app was away.
            SleepReminderSync.shared.rebuild()
            await NotificationPermission.shared.refresh()
        }
        scheduleIdleReminder()
    }

    /// Two days from the last visit, once anything has been logged.
    func scheduleIdleReminder() {
        guard UserDefaults.standard.bool(forKey: kFirstFeeding) ||
              UserDefaults.standard.bool(forKey: kFirstSleep) else { return }
        let name = storedBabyName
        cancel(.engageIdle)
        post(id: .engageIdle,
             title: .init("notification.idle_title"),
             body:  .init("notification.idle_body", name),
             in:    48 * 3600)
    }

    // MARK: - Feeding events

    /// Call every time a feeding entry is created.
    /// - Parameters:
    ///   - recentFeedingTimes: dates of the last ≤7 feedings before this one
    ///     (supplied by the view). When ≥3 are available, the reminder uses the
    ///     observed average interval (+10 min buffer); otherwise it falls back
    ///     to the age-based table.
    ///   - runningBreastfeedStart: the start of the newest breastfeed still
    ///     running after the save (`TimerActions.runningBreastfeedStart`),
    ///     whichever feeding was saved: a bottle logged meanwhile must not
    ///     take that feed's long-feed alert away.
    ///   - feedingsNow: the newest starts after the save, newest first. With
    ///     the day plan on the reminder follows their forecast instead.
    func onFeedingSaved(ageMonths: Int, babyName: String, runningBreastfeedStart: Date?,
                        recentFeedingTimes: [Date] = [],
                        feedingsNow: [Date], dayPlanOn: Bool = DayPlanFlag.isOn) {
        storeBabyName(babyName)
        let isFirst = !UserDefaults.standard.bool(forKey: kFirstFeeding)
        if isFirst {
            UserDefaults.standard.set(true, forKey: kFirstFeeding)
            scheduleMeasurementsPrompt(babyName: babyName)
            scheduleDiaperReminderIfNeeded(ageMonths: ageMonths, babyName: babyName, isFirstActivation: isFirst)
        }
        // Re-schedule feeding reminder from now.
        cancel(.feedingReminder)
        postFeedingReminder(in: dayPlanOn
            ? forecastDelay(newestFirst: feedingsNow, ageMonths: ageMonths)
            : feedingReminderInterval(ageMonths: ageMonths, recentFeedingTimes: recentFeedingTimes))
        repostLongFeedAlert(runningBreastfeedStart: runningBreastfeedStart)
    }

    /// Call when a feeding timer is stopped. With the day plan on the
    /// reminder keeps the forecast's time, which counts from the feed's start
    /// (`feedingsNow`: the newest starts, newest first); off, it runs the
    /// age's interval from the stop. `runningBreastfeedStart` is read after
    /// the stop is saved: another breastfeed still running keeps its alert.
    func onFeedingTimerStopped(ageMonths: Int, runningBreastfeedStart: Date?, feedingsNow: [Date],
                               dayPlanOn: Bool = DayPlanFlag.isOn) {
        repostLongFeedAlert(runningBreastfeedStart: runningBreastfeedStart)
        cancel(.feedingReminder)
        postFeedingReminder(in: dayPlanOn
            ? forecastDelay(newestFirst: feedingsNow, ageMonths: ageMonths)
            : feedingInterval(ageMonths: ageMonths))
    }

    /// With the day plan on, the feeding reminder fires at the time Home's
    /// next-feeding line and the widget show: `FeedingRhythm.forecast` over
    /// the feedings as they stand after the change, a running one included.
    /// nil with no forecast (nothing logged, 12 months) or once that time has
    /// gone by: as on a delete, no push for a moment already past.
    func forecastDelay(newestFirst starts: [Date], ageMonths: Int, now: Date = AppClock.now) -> TimeInterval? {
        guard let next = FeedingRhythm.forecast(newestFirst: starts, ageMonths: ageMonths)?.next else { return nil }
        let delay = next.timeIntervalSince(now)
        return delay > 0 ? delay : nil
    }

    private static let longFeedAfter: TimeInterval = 40 * 60

    /// Seconds until the long-feed alert of the breastfeed started at
    /// `start`, so a request posted again keeps its moment; nil with no
    /// breastfeed running or once that moment has gone by.
    func longFeedDelay(runningBreastfeedStart start: Date?, now: Date = AppClock.now) -> TimeInterval? {
        guard let start else { return nil }
        let delay = start.addingTimeInterval(Self.longFeedAfter).timeIntervalSince(now)
        return delay > 0 ? delay : nil
    }

    /// One request id serves every running breastfeed, so it is always
    /// rebuilt from the store's newest one rather than kept or dropped by
    /// whatever entry changed.
    private func repostLongFeedAlert(runningBreastfeedStart start: Date?) {
        cancel(.feedingActiveBF)
        guard let delay = longFeedDelay(runningBreastfeedStart: start) else { return }
        post(id: .feedingActiveBF,
             title: .init("notification.feeding_long_title"),
             body:  .init("notification.feeding_long_body"),
             in:    delay,
             timeSensitive: true)
    }

    private func postFeedingReminder(in delay: TimeInterval?) {
        guard let delay else { return }
        post(id: .feedingReminder,
             title: .init("notification.feeding_title"),
             body:  .init("notification.feeding_body"),
             in:    delay)
    }

    // MARK: - Sleep events

    /// Call when a sleep timer starts or a manual sleep entry is saved (active).
    /// With the day plan on, the sleep reminders are `SleepReminderSync`'s:
    /// the save that started the sleep rebuilds them.
    func onSleepStarted(ageMonths: Int, babyName: String, isNight: Bool, dayPlanOn: Bool = DayPlanFlag.isOn) {
        storeBabyName(babyName)
        let isFirst = !UserDefaults.standard.bool(forKey: kFirstSleep)
        if isFirst {
            UserDefaults.standard.set(true, forKey: kFirstSleep)
            scheduleDiaperReminderIfNeeded(ageMonths: ageMonths, babyName: babyName, isFirstActivation: isFirst)
        }
        guard !dayPlanOn else { return }
        cancel(.sleepWakeWindow)
        cancel(.sleepActive)
        post(id: .sleepActive,
             title: .init("notification.sleep_active_title"),
             body:  .init("notification.sleep_active_body"),
             in:    activeSleepInterval(isNight: isNight, ageMonths: ageMonths),
             timeSensitive: true)
    }

    /// Call when sleep ends (timer stopped or manual entry with endTime).
    /// The wake-window reminder is scheduled relative to `endedAt`, not "now",
    /// so a sleep logged after the fact still fires at the correct moment.
    /// With the day plan on, nothing here: the plan's reminders replace it.
    func onSleepEnded(ageMonths: Int, endedAt: Date, dayPlanOn: Bool = DayPlanFlag.isOn) {
        guard !dayPlanOn else { return }
        cancel(.sleepActive)
        cancel(.sleepWakeWindow)
        guard let ww = wakeWindow(ageMonths: ageMonths) else { return }
        let remaining = ww - AppClock.now.timeIntervalSince(endedAt)
        guard remaining > 0 else { return }
        post(id: .sleepWakeWindow,
             title: .init("notification.sleep_title"),
             body:  .init("notification.sleep_body"),
             in:    remaining)
    }

    // MARK: - Diaper events

    /// Call every time a diaper entry is saved.
    func onDiaperSaved(ageMonths: Int, babyName: String) {
        storeBabyName(babyName)
        scheduleDiaperReminder(ageMonths: ageMonths, babyName: babyName)
    }

    // MARK: - Delete events

    /// Delay from `now` for a reminder that belongs to a PAST event — the
    /// interval runs from when the event happened, not from when an entry was
    /// deleted. Returns nil when reminders are off for this age (`interval` is
    /// nil), when nothing survives to anchor on, or when the moment has already
    /// gone by: a reminder for a feeding four hours ago is noise, not help.
    ///
    /// Deleting one entry must never leave the parent with NO reminder until
    /// they happen to log the next one — that is the bug this exists to close.
    func reanchoredDelay(interval: TimeInterval?, anchor: Date?, now: Date = Date()) -> TimeInterval? {
        guard let interval, let anchor else { return nil }
        let remaining = interval - now.timeIntervalSince(anchor)
        return remaining > 0 ? remaining : nil
    }

    /// Call when a feeding entry is deleted.
    /// - Parameters:
    ///   - runningBreastfeedStart: the start of the newest breastfeed that
    ///     survives the delete and still runs; the long-feed alert follows it.
    ///   - remainingFeedingTimes: start times of the feedings that SURVIVE the
    ///     delete, newest first. The generic reminder is re-anchored on the
    ///     newest of them; with the day plan on, on their forecast.
    func onFeedingDeleted(ageMonths: Int, runningBreastfeedStart: Date?, remainingFeedingTimes: [Date],
                          dayPlanOn: Bool = DayPlanFlag.isOn) {
        cancel(.feedingReminder)
        repostLongFeedAlert(runningBreastfeedStart: runningBreastfeedStart)
        postFeedingReminder(in: dayPlanOn
            ? forecastDelay(newestFirst: remainingFeedingTimes, ageMonths: ageMonths)
            : reanchoredDelay(
                interval: feedingReminderInterval(ageMonths: ageMonths,
                                                  recentFeedingTimes: remainingFeedingTimes),
                anchor: remainingFeedingTimes.max()))
    }

    /// Call when a sleep entry is deleted.
    /// - Parameters:
    ///   - remainingActive: whether an active sleep session still exists. While
    ///     one does, it governs the reminders and nothing is recomputed.
    ///   - lastRemainingSleepEnd: end time of the newest FINISHED sleep that
    ///     survives the delete; the wake window is re-anchored on it.
    ///   - dayPlanOn: with the day plan on, nothing here: the delete's save
    ///     rebuilds the plan's reminders.
    func onSleepDeleted(ageMonths: Int, remainingActive: Bool, lastRemainingSleepEnd: Date?,
                        dayPlanOn: Bool = DayPlanFlag.isOn) {
        guard !dayPlanOn, !remainingActive else { return }
        cancel(.sleepActive)
        cancel(.sleepWakeWindow)
        guard let endedAt = lastRemainingSleepEnd else { return }
        onSleepEnded(ageMonths: ageMonths, endedAt: endedAt, dayPlanOn: false)
    }

    /// Call when a diaper entry is deleted.
    /// - Parameter lastRemainingDiaperTime: time of the newest diaper that
    ///   survives the delete; the reminder is re-anchored on it.
    func onDiaperDeleted(ageMonths: Int, babyName: String, lastRemainingDiaperTime: Date?) {
        cancel(.diaperReminder)
        guard let delay = reanchoredDelay(interval: diaperInterval(ageMonths: ageMonths),
                                          anchor: lastRemainingDiaperTime) else { return }
        post(id: .diaperReminder,
             title: .init("notification.diaper_title"),
             body:  .init("notification.diaper_body", babyName),
             in:    delay)
    }

    // MARK: - Growth events

    /// Call when the first GrowthEntry is saved.
    func onFirstGrowthEntrySaved() {
        cancel(.engageMeasurements)
        UserDefaults.standard.set(true, forKey: kFirstGrowth)
        // Weigh-in reminders are scheduled by `onGrowthDataChanged`, which knows
        // the baby's age and when it was last weighed.
    }

    /// Recomputes every growth-driven notification from the current data.
    ///
    /// Call after any change to the weight history and whenever the growth screen
    /// appears. Every path here is cancel-before-add, so calling it repeatedly is
    /// safe and — more importantly — a signal that no longer applies gets taken
    /// down rather than left to fire.
    func onGrowthDataChanged(
        babyName: String,
        birthDate: Date,
        correctedBirthDate: Date,
        birthWeightKg: Double?,
        isMale: Bool,
        measurements: [WeightMeasurement],
        isPremium: Bool,
        now: Date = Date()
    ) {
        storeBabyName(babyName)
        scheduleWeighInReminder(birthDate: birthDate, measurements: measurements, babyName: babyName, now: now)
        scheduleNewbornFlagIfNeeded(
            birthDate: birthDate,
            birthWeightKg: birthWeightKg,
            measurements: measurements,
            now: now
        )
        scheduleGainSignalIfNeeded(
            birthDate: birthDate,
            birthWeightKg: birthWeightKg,
            correctedBirthDate: correctedBirthDate,
            isMale: isMale,
            measurements: measurements,
            isPremium: isPremium,
            now: now
        )
    }

    // MARK: - Private: Growth reminders

    /// How often it is worth weighing, by age. Newborns change fast enough that
    /// a few days matter; a nine-month-old does not.
    func weighInIntervalDays(ageDays: Int) -> Int {
        switch ageDays {
        case ..<14:  return 3
        case ..<90:  return 7
        case ..<365: return 14
        default:     return 30
        }
    }

    private func scheduleWeighInReminder(
        birthDate: Date,
        measurements: [WeightMeasurement],
        babyName: String,
        now: Date
    ) {
        cancel(.growthWeighIn)
        // Replaces the old fixed monthly reminder, which nagged every 1st of the
        // month regardless of age or of whether the parent had just weighed.
        // Cancelled here too so it stops firing for users who already have it.
        cancel(.engageMonthlyGrowth)

        let ageDays = days(from: birthDate, to: now)
        guard ageDays >= 0 else { return }
        let interval = TimeInterval(weighInIntervalDays(ageDays: ageDays) * 24 * 3600)

        // Measure from the last weighing, so a parent who just weighed is not
        // reminded tomorrow.
        let last = measurements.map(\.date).max() ?? birthDate
        let due = last.addingTimeInterval(interval)
        let delay = max(due.timeIntervalSince(now), 3600)
        post(id: .growthWeighIn,
             title: .init("notification.weigh_in_title"),
             body:  .init("notification.weigh_in_body", babyName),
             in:    delay)
    }

    /// The one growth signal that is free for everyone. It is about safety, and
    /// paywalling it would be indefensible.
    private func scheduleNewbornFlagIfNeeded(
        birthDate: Date,
        birthWeightKg: Double?,
        measurements: [WeightMeasurement],
        now: Date
    ) {
        cancel(.growthNewbornFlag)
        guard let status = NewbornWeightLoss.analyse(
            birthWeightKg: birthWeightKg,
            birthDate: birthDate,
            measurements: measurements,
            now: now
        ), let flag = status.flags.first else { return }

        // A few hours out, not instantly: the card already says this on screen,
        // so the notification's job is to catch a parent who has closed the app.
        post(id: .growthNewbornFlag,
             title: .init("notification.newborn_flag_title"),
             body:  .init(flag == .lossExceeds10Percent ? "newborn.flag_loss" : "newborn.flag_not_regained"),
             in:    4 * 3600)
    }

    /// Premium: analysis rather than safety.
    ///
    /// **Gated at this call site rather than inside
    /// `consecutiveBelowReference`.** That function is part of `WeightVelocity`,
    /// which knows nothing about birth weight and should not: it is a WHO
    /// increment table with a walk over it, and pushing a newborn-period policy
    /// into it would make the two Core/Growth modules depend on each other and
    /// bury a clinical rule inside arithmetic. The gate belongs where a verdict
    /// is EMITTED, and this is the emitting site — the same shape
    /// `FeedingAdequacy.assess` and `WeightGainCard` use, all three reading the
    /// one predicate in `NewbornWeightLoss`.
    private func scheduleGainSignalIfNeeded(
        birthDate: Date,
        birthWeightKg: Double?,
        correctedBirthDate: Date,
        isMale: Bool,
        measurements: [WeightMeasurement],
        isPremium: Bool,
        now: Date
    ) {
        cancel(.growthGainLow)
        guard isPremium else { return }
        guard shouldRaiseGainSignal(
            birthDate: birthDate,
            birthWeightKg: birthWeightKg,
            correctedBirthDate: correctedBirthDate,
            isMale: isMale,
            measurements: measurements,
            now: now
        ) else { return }

        // At most one of these a week. An app about a worrying subject must not
        // become the thing generating the worry.
        let last = UserDefaults.standard.object(forKey: kLastGainSignal) as? Date
        if let last, now.timeIntervalSince(last) < 7 * 24 * 3600 { return }
        UserDefaults.standard.set(now, forKey: kLastGainSignal)

        post(id: .growthGainLow,
             title: .init("notification.gain_low_title"),
             body:  .init("notification.gain_low_body"),
             in:    4 * 3600)
    }

    /// Whether the weight history warrants the low-gain signal at all — the
    /// premium check and the once-a-week throttle stay above, since neither is
    /// about the data.
    ///
    /// Split out for the reason the primitive-taking `onGrowthDataChanged` is:
    /// the decision is testable without a notification centre, and a clinical
    /// gate that cannot be asserted is a gate nobody knows they have.
    func shouldRaiseGainSignal(
        birthDate: Date,
        birthWeightKg: Double?,
        correctedBirthDate: Date,
        isMale: Bool,
        measurements: [WeightMeasurement],
        now: Date = Date()
    ) -> Bool {
        // A newborn's dip chains two below-reference intervals in the first
        // fortnight without anything being wrong, and this signal would land on
        // exactly the parents least able to hear it calmly.
        // `scheduleNewbornFlagIfNeeded` still speaks for this period, on the two
        // thresholds that genuinely warrant a review.
        //
        // The same predicate the cards read, so the notification cannot fire on
        // a screen that is deferring — including on day 22, where the window has
        // closed but the newest weighing is still inside it.
        guard NewbornWeightLoss.gainDeferral(birthWeightKg: birthWeightKg,
                                             birthDate: birthDate,
                                             measurements: measurements,
                                             now: now) == nil else { return false }
        // The gate above covers the newest interval; this covers the ones the
        // chain reaches back through. Without it a single genuinely slow month
        // after the dip could be "confirmed" by the dip itself.
        return WeightVelocity.consecutiveBelowReference(
            measurements: measurements,
            correctedBirthDate: correctedBirthDate,
            isMale: isMale,
            intervalsMustEndAfter: NewbornWeightLoss.observationWindowEnd(birthDate: birthDate)
        )
    }

    private func days(from: Date, to: Date) -> Int {
        Calendar.current.dateComponents([.day], from: from, to: to).day ?? 0
    }

    /// Bridge from the SwiftData layer. Kept separate from the primitive-taking
    /// method above so the scheduling logic stays testable without a model
    /// container, matching how the rest of this service is built.
    func onGrowthDataChanged(baby: Baby, entries: [GrowthEntry], isPremium: Bool) {
        onGrowthDataChanged(
            babyName: baby.name,
            birthDate: baby.birthDate,
            correctedBirthDate: baby.correctedBirthDate,
            birthWeightKg: baby.birthWeightKg,
            isMale: baby.gender == .male,
            measurements: entries.weightMeasurements,
            isPremium: isPremium
        )
    }

    // MARK: - Private: Diaper

    /// Start diaper reminders once, on the first feeding OR sleep activation.
    /// The caller passes `isFirstActivation` because the `kFirstFeeding`/`kFirstSleep`
    /// flags are already set by the time this runs, so they can't be checked here.
    private func scheduleDiaperReminderIfNeeded(ageMonths: Int, babyName: String, isFirstActivation: Bool) {
        guard isFirstActivation else { return }
        scheduleDiaperReminder(ageMonths: ageMonths, babyName: babyName)
    }

    private func scheduleDiaperReminder(ageMonths: Int, babyName: String) {
        cancel(.diaperReminder)
        guard let interval = diaperInterval(ageMonths: ageMonths) else { return }
        post(id: .diaperReminder,
             title: .init("notification.diaper_title"),
             body:  .init("notification.diaper_body", babyName),
             in:    interval)
    }

    // MARK: - Private: Engagement

    private func scheduleMeasurementsPrompt(babyName: String) {
        guard !UserDefaults.standard.bool(forKey: kFirstGrowth) else { return }
        cancel(.engageMeasurements)
        post(id: .engageMeasurements,
             title: .init("notification.measurements_title", babyName),
             body:  .init("notification.measurements_body"),
             in:    3 * 24 * 3600)
    }

    /// The Monday notification: ONE pending request under
    /// the old id, so the Sunday 20:00 repeating request of earlier builds is
    /// replaced on the first pass, never doubled. See `WeeklyNotificationPlan`.
    @MainActor
    func rescheduleWeeklySummary() {
        cancel(.engageWeekly)
        let now = AppClock.now
        let enabled = UserDefaults.standard.object(forKey: WeeklyNotificationPlan.enabledKey) as? Bool ?? true
        let title = NotificationWords.Line("notification.weekly_title")
        let body = NotificationWords.Line("notification.weekly_body")
        let content      = UNMutableNotificationContent()
        content.title    = title.resolved
        content.body     = body.resolved
        content.sound    = .default
        content.userInfo = NotificationWords(title: title, body: body, fireAt: nil).userInfo

        #if targetEnvironment(simulator)
        // `-BBWeeklyNotifyIn 5` shows the banner in five seconds, whatever
        // the week holds, so its text can be looked at without waiting a week.
        let fireIn = UserDefaults.standard.integer(forKey: "BBWeeklyNotifyIn")
        if fireIn > 0 {
            content.userInfo = NotificationWords(title: title, body: body,
                                                 fireAt: Date().addingTimeInterval(TimeInterval(fireIn))).userInfo
            add(content, UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(fireIn), repeats: false))
            Self.log.info("weekly summary: lever, fires in \(fireIn, privacy: .public) s")
            return
        }
        #endif

        guard let input = WeeklySummary.Input.load(in: SharedStore.container.mainContext, now: now),
              let fire = WeeklyNotificationPlan.fireDate(now: now, enabled: enabled, hasEntries: {
                  WeeklySummary.hasEntries(in: $0, input: input)
              })
        else {
            Self.log.info("weekly summary: none pending (switch \(enabled, privacy: .public), or an empty week)")
            logPendingIfAsked()
            return
        }
        let parts = WeeklySummary.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
        add(content, UNCalendarNotificationTrigger(dateMatching: parts, repeats: false))
        Self.log.info("weekly summary: pending for \(fire.ISO8601Format(), privacy: .public)")
    }

    /// The pending list is logged only once the add has landed: read straight
    /// after it, the first launch could list nothing for the weekly id.
    @MainActor
    private func add(_ content: UNNotificationContent, _ trigger: UNNotificationTrigger) {
        let request = UNNotificationRequest(identifier: NID.engageWeekly.rawValue, content: content, trigger: trigger)
        touch(request.identifier)
        center.add(request) {
            Task { @MainActor in self.logPendingIfAsked() }
        }
    }

    /// A simulator lever for checking reminder rows: `-BBLogPendingNotifications
    /// true` logs every pending request and when it will fire, so a delivery
    /// time is read rather than waited for.
    @MainActor
    func logPendingIfAsked() {
        #if targetEnvironment(simulator)
        guard UserDefaults.standard.bool(forKey: "BBLogPendingNotifications") else { return }
        Task {
            let pending = await center.pending()
            for request in pending {
                let next: Date? = switch request.trigger {
                case let calendar as UNCalendarNotificationTrigger: calendar.nextTriggerDate()
                case let interval as UNTimeIntervalNotificationTrigger: interval.nextTriggerDate()
                default: nil
                }
                let kind = PendingNotificationKind.of(request.identifier).rawValue
                Self.log.info("pending \(request.identifier, privacy: .public) [\(kind, privacy: .public)] at \(next?.ISO8601Format() ?? "-", privacy: .public)")
            }
            // One line for the 64-request ceiling, across every family.
            let summary = PendingNotificationKind.summary(of: pending.map(\.identifier))
            Self.log.info("pending \(summary, privacy: .public)")
        }
        #endif
    }

    // MARK: - Private: Baby name storage

    /// The name as a notification argument. The default is a marker, not
    /// the word: it lands in text the parent reads, written again in the new
    /// language after a switch (see `NotificationWords.arg`).
    private var storedBabyName: String {
        UserDefaults.standard.string(forKey: kBabyName) ?? NotificationWords.arg("baby.default_name".l)
    }

    private func storeBabyName(_ name: String) {
        UserDefaults.standard.set(NotificationWords.arg(name), forKey: kBabyName)
    }

    // MARK: - Average interval

    /// Average interval (in minutes) between the most recent feedings.
    /// Delegates to `FeedingRhythm` so the widget shares the exact same
    /// arithmetic — see that type for the windowing and gap rules.
    func calculateAverageIntervalMinutes(times: [Date]) -> Double {
        FeedingRhythm.averageGapMinutes(times)
    }

    // MARK: - Interval tables (internal for @testable access)

    /// Resolved feeding-reminder interval: the measured average (+10 min buffer)
    /// when ≥3 recent feedings are available, otherwise the age-based table.
    /// Returns nil when reminders are disabled for this age group.
    func feedingReminderInterval(ageMonths: Int, recentFeedingTimes: [Date]) -> TimeInterval? {
        FeedingRhythm.interval(ageMonths: ageMonths, recentFeedings: recentFeedingTimes)
    }

    /// Returns nil when reminders should be disabled for this age group.
    func feedingInterval(ageMonths: Int) -> TimeInterval? {
        FeedingRhythm.interval(ageMonths: ageMonths)
    }

    /// The six bands of 1.4.0, for its wake-window reminder; with the day
    /// plan on, the plan's reminders replace that one.
    func wakeWindow(ageMonths: Int) -> TimeInterval? {
        switch ageMonths {
        case 0:       return 1.0 * 3600
        case 1...2:   return 1.5 * 3600
        case 3...5:   return 2.0 * 3600
        case 6...7:   return 2.5 * 3600
        case 8...11:  return 3.0 * 3600
        case 12...17: return 4.0 * 3600
        default:      return nil
        }
    }

    func diaperInterval(ageMonths: Int) -> TimeInterval? {
        switch ageMonths {
        case 0:      return 4 * 3600
        case 1...5:  return 6 * 3600
        case 6...11: return 8 * 3600
        default:     return nil
        }
    }

    private func activeSleepInterval(isNight: Bool, ageMonths: Int) -> TimeInterval {
        if isNight { return 9 * 3600 }
        return ageMonths <= 2 ? 2.5 * 3600 : 2.0 * 3600
    }

    // MARK: - Private: Core post / cancel

    private func post(id: NID, title: NotificationWords.Line, body: NotificationWords.Line,
                      in seconds: TimeInterval, timeSensitive: Bool = false) {
        let delay        = max(1, SleepReminderFireLever.delay(for: id.rawValue, requested: seconds,
                                                           lever: SleepReminderFireLever.lever))
        let content      = UNMutableNotificationContent()
        content.title    = title.resolved
        content.body     = body.resolved
        content.sound    = .default
        content.userInfo = NotificationWords(title: title, body: body,
                                             fireAt: Date().addingTimeInterval(delay)).userInfo
        if timeSensitive {
            content.interruptionLevel = .timeSensitive
        }
        let trigger  = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
        touch(id.rawValue)
        // Logged once the add has landed, as the weekly add does.
        center.add(UNNotificationRequest(identifier: id.rawValue, content: content, trigger: trigger)) {
            Task { @MainActor in self.logPendingIfAsked() }
        }
    }

    private func cancel(_ id: NID) {
        touch(id.rawValue)
        center.remove([id.rawValue])
    }
}
