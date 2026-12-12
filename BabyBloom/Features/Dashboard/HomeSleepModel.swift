import Foundation
import Observation
import SwiftData

/// What Home's card and notice show, read together, and what their buttons
/// do. A reading writes to this phone's settings, so it is made when
/// something changes, never while a view is drawn.
///
/// One for the app: a notice shown once stays until it is closed, also when
/// a new language builds Home again.
@MainActor
@Observable
final class HomeSleepModel {
    static let shared = HomeSleepModel()

    /// One moment's reading, so the state, its running sleep and the notice
    /// cannot come from different ones.
    struct Reading: Equatable {
        let babyID: UUID
        let now: SleepNow
        let schedule: SleepSchedule
        let age: SleepNoticeContent.Age
        let running: SleepPiece?
        let continuable: SleepPiece?
        let summary: SleepDaySummary?
        /// Under the card: the next feeding, or the last one once it is due.
        let feeding: FeedingLine?
        /// The start of the day it was read on: a reading left from the last
        /// session is not today's.
        let day: Date
        /// The plan screen's "Tomorrow", from noon; nil before.
        let tomorrow: SleepBasePlan?
        /// Which plan the day follows, and what the plan screen says of the
        /// fit (nil in the table's mode).
        let mode: SleepPlanMode
        let fitStatus: SleepFitStatus?
        var girl: Bool? = nil

        var card: SleepCardContent { SleepCardContent(now, schedule: schedule, girl: girl) }
        /// The day-plan screen's list, from the same moment as the card.
        var list: SleepPlanList { SleepPlanList(now, summary: summary) }

        /// What Home shows of the day plan, for the day's analytics report.
        var dayPlanUses: [AnalyticsEvent.DayPlanUse] {
            [.cardSeen(.init(now.card.state))] + (feeding.map { [.feedingLineShown(.init($0))] } ?? [])
        }

        struct DayPlanSeen: Equatable {
            let day: Date
            let uses: [AnalyticsEvent.DayPlanUse]
        }

        var dayPlanSeen: DayPlanSeen { DayPlanSeen(day: day, uses: dayPlanUses) }

        /// The uses to record now: none from a reading made on another day,
        /// such as the one left from last night until Home reads again.
        func dayPlanUses(at now: Date) -> [AnalyticsEvent.DayPlanUse] {
            Calendar.current.isDate(day, inSameDayAs: now) ? dayPlanUses : []
        }

        var notice: SleepNoticeContent? {
            now.notice.map {
                SleepNoticeContent(notice: $0, plan: now.plan, schedule: schedule, age: age,
                                   weakEvidence: now.card.weakEvidence)
            }
        }
    }

    /// nil before the first reading, and while there is no baby.
    private(set) var reading: Reading?

    @ObservationIgnored private var kept = SleepNoticesKept()
    /// The baby `kept` is about.
    @ObservationIgnored private var keptFor: UUID?
    private let settings: SleepPlanDeviceSettings
    private let context: @MainActor () -> ModelContext
    private let storePutDown: @MainActor (SleepPutDown) -> Void
    private let mode: () -> SleepPlanMode
    /// The week the hints of the history read, asked in the fitted mode
    /// only.
    private let week: @MainActor (SleepPlanReading, Date) -> SleepWeek?

    init(settings: SleepPlanDeviceSettings = SleepPlanDeviceSettings(),
         context: @escaping @MainActor () -> ModelContext = { SharedStore.container.mainContext },
         storePutDown: @escaping @MainActor (SleepPutDown) -> Void = { SleepReminderSync.shared.putDownNow($0) },
         mode: @escaping () -> SleepPlanMode = { SleepPlanModeSource.shared.mode },
         week: @escaping @MainActor (SleepPlanReading, Date) -> SleepWeek? = HomeSleepModel.storedWeek) {
        self.settings = settings
        self.context = context
        self.storePutDown = storePutDown
        self.mode = mode
        self.week = week
    }

    func refresh(now: Date = AppClock.now) {
        guard let plan = SleepPlanReading(in: context(), settings: settings, mode: mode(), now: now) else {
            reading = nil
            return
        }
        let baby = plan.baby
        if keptFor != baby.id { (kept, keptFor) = (SleepNoticesKept(), baby.id) }
        let read = settings.readNow(today: plan.today, babyID: baby.id, correctedMonth: plan.month,
                                    schedule: { baby.sleepSchedule(correctedAgeMonths: $0) },
                                    fit: plan.fit, mode: plan.mode, kept: kept,
                                    week: plan.mode == .fitted ? week(plan, now) : nil)
        // Not `isPreterm`: the correction stops at two years.
        let corrected = Baby.correctedBirthDate(birthDate: baby.birthDate,
                                                gestationalWeeks: baby.gestationalWeeks, now: now)
        let new = Reading(babyID: baby.id, now: read, schedule: plan.schedule,
                          age: SleepNoticeContent.Age(month: plan.month, isCorrected: corrected != baby.birthDate),
                          running: plan.running, continuable: plan.continuable, summary: plan.summary,
                          feeding: feedingLine(baby, now: now), day: Calendar.current.startOfDay(for: now),
                          tomorrow: plan.showsTomorrow ? plan.tomorrow : nil,
                          mode: plan.mode, fitStatus: plan.fitStatus, girl: baby.isGirl)
        if new != reading { reading = new }
    }

    /// The week from the store, in the context the reading came from.
    static func storedWeek(_ plan: SleepPlanReading, now: Date) -> SleepWeek? {
        plan.baby.modelContext.map { SleepWeek.read(in: $0, baby: plan.baby, now: now, calendar: .current) }
    }

    /// The widget's forecast from the same feedings the feeding reminder
    /// reads. From 12 months by the birth date the forecast ends, so does the
    /// line.
    private func feedingLine(_ baby: Baby, now: Date) -> FeedingLine? {
        let starts = TimerActions.recentFeedingTimes(in: context())
        let forecast = FeedingRhythm.forecast(newestFirst: starts, ageMonths: Baby.months(from: baby.birthDate, to: now))
        return FeedingLine.read(forecast, now: now)
    }

    /// For a refresh nobody asked for: the clock, or a save made elsewhere.
    /// Returns the title to announce when the card's state has changed.
    func refreshByItself(now: Date = AppClock.now) -> String? {
        let before = reading
        refresh(now: now)
        guard let before, let reading, before.babyID == reading.babyID,
              before.now.card.state != reading.now.card.state else { return nil }
        return reading.card.title
    }

    // MARK: The notice

    // Each takes the notice it was drawn with: another can be due by the tap.

    /// Marks a notice that is shown once; it stays until it is closed. One
    /// already closed can still report itself while it leaves the screen.
    func wasOnScreen(_ notice: SleepNotice) {
        guard let reading, reading.now.notice == notice else { return }
        if case .hint(let hint) = notice, let week = AnalyticsEvent.WeekHint(hint.kind) {
            DayPlanUsage.record(.weekHintShown(week))
        }
        switch notice {
        case .checkSchedule:
            kept.scheduleCheck = true
            settings.markScheduleCheckDone()
        case .newAge(let step):
            kept.newAgeReference = kept.newAgeReference ?? settings.newAgeReference(babyID: reading.babyID)
            settings.markNewAgeShown(babyID: reading.babyID, month: step.month)
        case .lapse:
            kept.lapse = true
            settings.setLapseNoticeDue(false)
        case .hint(.bedtimeAdvice):
            // Its 7 days run from the date it first showed.
            settings.markBedtimeAdviceShown(on: reading.now.today.day, babyID: reading.babyID)
        case .scheduleMisfit, .addSleeps, .hint:
            break
        }
    }

    /// Also for the action of a notice shown once: the parent has answered it.
    func close(_ notice: SleepNotice, now: Date = AppClock.now) {
        guard let reading else { return }
        switch notice {
        case .checkSchedule:
            kept.scheduleCheck = false
            settings.markScheduleCheckDone()
        case .newAge(let step):
            kept.newAgeReference = nil
            settings.markNewAgeShown(babyID: reading.babyID, month: step.month)
        case .lapse:
            kept.lapse = false
            settings.setLapseNoticeDue(false)
        case .addSleeps:
            settings.closeAccuracyNotice(day: reading.now.today.day)
        case .scheduleMisfit, .hint:
            // A hint has no close of its own (its menu dismisses it), and this
            // also runs after a notice's action: a "no" here would be one the
            // parent never gave. Its "no" is `decline`.
            return
        }
        refresh(now: now)
    }

    /// The "no" of a hint of the week ("Keep 8:00 PM"): it rests that hint
    /// on this phone, apart from the dismissals, and is not counted as one.
    func decline(_ hint: SleepHint, now: Date = AppClock.now) {
        guard let reading else { return }
        if let week = AnalyticsEvent.WeekHint(hint.kind) { DayPlanUsage.record(.weekHintTapped(week, .no)) }
        settings.declineWeekHint(hint, on: reading.now.today.day, babyID: reading.babyID)
        refresh(now: now)
    }

    func hideForToday(_ hint: SleepHint.Kind, now: Date = AppClock.now) {
        guard let reading else { return }
        settings.dismissUntilTomorrow(hint.rawValue, day: reading.now.today.day)
        // "Until tomorrow" on the bedtime shift is also its "no".
        if case .hint(let shown)? = reading.now.notice, shown.kind == .weekBedtime, hint == .weekBedtime {
            settings.declineWeekHint(shown, on: reading.now.today.day, babyID: reading.babyID)
        }
        DayPlanUsage.record(.hintDismissed(.init(hint), .today))
        refresh(now: now)
    }

    func turnOff(_ hint: SleepHint.Kind, now: Date = AppClock.now) {
        settings.hide(hint.rawValue)
        DayPlanUsage.record(.hintDismissed(.init(hint), .forGood))
        refresh(now: now)
    }

    /// Saves the bedtime the button named, also where it is the age's
    /// default: the parent chose it by name. Home holds no unsaved times, so
    /// one that has stopped fitting brings the notice back with a new time.
    func moveBedtime(to minutes: Int, now: Date = AppClock.now) {
        save(now: now) { $0.bedtimeMinutes = minutes }
    }

    func setNaps(_ count: Int, now: Date = AppClock.now) {
        save(now: now) { $0.napCount = count }
    }

    func moveBoth(wake: Int, bedtime: Int, now: Date = AppClock.now) {
        save(now: now) {
            $0.wakeMinutes = wake
            $0.bedtimeMinutes = bedtime
        }
    }

    /// Only to the baby the notice was read for: another may be first by now.
    private func save(now: Date, _ change: (inout SleepScheduleEdit.Saved) -> Void) {
        let context = context()
        if let baby = SleepPlanReading(in: context, settings: settings, now: now)?.baby,
           baby.id == reading?.babyID {
            var saved = SleepScheduleEdit.Saved(baby)
            change(&saved)
            SleepScheduleStore.save(saved, to: baby, from: .home, in: context)
        }
        refresh(now: now)
    }

    // MARK: The card

    /// Read again first: the button can be a minute old, and by the tap the
    /// nap may not be offered. The reminders move with the card.
    func putDown(now: Date = AppClock.now) {
        refresh(now: now)
        guard let read = reading?.now, read.card.offersPutDown else { return }
        storePutDown(SleepPutDown(at: now, lastSleepEnd: read.today.lastFinished?.end))
        refresh(now: now)
    }

    /// Changes only the named sleep's type, through the check every saved
    /// sleep takes. Returns what stopped it; a deleted sleep is no problem.
    func changeToNight(_ id: UUID, lengthConfirmed: Bool = false, now: Date = AppClock.now) -> SleepRecordProblem? {
        defer { refresh(now: now) }
        return TimerActions.setType(.night, ofStopped: id, lengthConfirmed: lengthConfirmed, now: now, in: context())
    }
}
