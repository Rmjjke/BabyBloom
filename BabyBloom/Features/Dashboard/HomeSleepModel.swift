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

        var card: SleepCardContent { SleepCardContent(now, schedule: schedule) }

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
    private let storePutDown: @MainActor (Date) -> Void
    private let calendar: () -> Calendar

    init(settings: SleepPlanDeviceSettings = SleepPlanDeviceSettings(),
         context: @escaping @MainActor () -> ModelContext = { SharedStore.container.mainContext },
         storePutDown: @escaping @MainActor (Date) -> Void = { SleepReminderSync.shared.putDownNow(at: $0) },
         calendar: @escaping () -> Calendar = { .current }) {
        self.settings = settings
        self.context = context
        self.storePutDown = storePutDown
        self.calendar = calendar
    }

    func refresh(now: Date = AppClock.now) {
        guard let plan = SleepPlanReading(in: context(), settings: settings, now: now, calendar: calendar()) else {
            reading = nil
            return
        }
        let baby = plan.baby
        if keptFor != baby.id { (kept, keptFor) = (SleepNoticesKept(), baby.id) }
        let read = settings.readNow(today: plan.today, babyID: baby.id, correctedMonth: plan.month,
                                    schedule: { baby.sleepSchedule(correctedAgeMonths: $0) },
                                    kept: kept, calendar: calendar())
        // Not `isPreterm`: the correction stops at two years.
        let corrected = Baby.correctedBirthDate(birthDate: baby.birthDate,
                                                gestationalWeeks: baby.gestationalWeeks, now: now)
        let new = Reading(babyID: baby.id, now: read, schedule: plan.schedule,
                          age: SleepNoticeContent.Age(month: plan.month, isCorrected: corrected != baby.birthDate),
                          running: plan.running)
        if new != reading { reading = new }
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
        switch notice {
        case .checkSchedule:
            kept.scheduleCheck = true
            settings.markScheduleCheckDone()
        case .newAge(let step):
            kept.newAgeReference = kept.newAgeReference ?? settings.newAgeReference(babyID: reading.babyID)
            settings.markNewAgeShown(babyID: reading.babyID, month: step.month)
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
        case .addSleeps:
            settings.closeAccuracyNotice(day: reading.now.today.day, calendar: calendar())
        case .scheduleMisfit, .hint:
            return
        }
        refresh(now: now)
    }

    func hideForToday(_ hint: SleepHint.Kind, now: Date = AppClock.now) {
        guard let reading else { return }
        settings.dismissUntilTomorrow(hint.rawValue, day: reading.now.today.day, calendar: calendar())
        refresh(now: now)
    }

    func turnOff(_ hint: SleepHint.Kind, now: Date = AppClock.now) {
        settings.hide(hint.rawValue)
        refresh(now: now)
    }

    /// Saves the bedtime the button named, also where it is the age's
    /// default: the parent chose it by name. Home holds no unsaved times, so
    /// one that has stopped fitting brings the notice back with a new time.
    func moveBedtime(to minutes: Int, now: Date = AppClock.now) {
        let context = context()
        if let baby = SleepPlanReading(in: context, settings: settings, now: now, calendar: calendar())?.baby,
           baby.id == reading?.babyID {
            var saved = SleepScheduleEdit.Saved(baby)
            saved.bedtimeMinutes = minutes
            SleepScheduleStore.save(saved, to: baby, in: context)
        }
        refresh(now: now)
    }

    // MARK: The card

    /// The nap the button was shown for; the reminders move with it.
    func putDown(now: Date = AppClock.now) {
        storePutDown(now)
        refresh(now: now)
    }

    /// Changes only the named sleep's type, through the check every saved
    /// sleep takes. Returns what stopped it; a deleted sleep is no problem.
    func changeToNight(_ id: UUID, lengthConfirmed: Bool = false, now: Date = AppClock.now) -> SleepRecordProblem? {
        let context = context()
        defer { refresh(now: now) }
        guard let entry = TimerActions.sleep(id: id, in: context), let end = entry.endTime else { return nil }
        return TimerActions.save(SleepRecordDraft(id: id, start: entry.startTime, end: .at(end), type: .night),
                                 location: entry.location, lengthConfirmed: lengthConfirmed, now: now, in: context)
    }
}
