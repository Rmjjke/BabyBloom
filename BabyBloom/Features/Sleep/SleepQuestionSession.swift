import Foundation
import Observation
import SwiftData

/// The questions about one saved sleep, while their sheet is up. The sleep is
/// in the store before the first is asked, so closing the sheet at any point
/// keeps it, with the answers given so far.
@MainActor
@Observable
final class SleepQuestionSession: Identifiable {
    /// What an answered question's line says is saved.
    enum Answer: Equatable {
        case start(Date)
        case end(Date)
        case type(SleepEntry.SleepType)
    }

    struct Item: Equatable, Identifiable {
        var question: SleepQuestions.Question
        /// nil: still asked.
        var answer: Answer?

        var id: SleepQuestions.Question.Topic { question.topic }
    }

    private(set) var items: [Item]
    /// The sleep as the store has it.
    private(set) var sleep: SleepPiece
    /// Whether "Continue Timer" can be offered.
    private(set) var canContinue: Bool
    /// Nothing is left to ask: the sheet closes, and keeps what it shows
    /// while it does.
    private(set) var isFinished = false
    private(set) var didContinue = false
    /// Asked when the app is next opened, when which sleep it was may no
    /// longer be clear.
    let namesRecord: Bool
    /// This sleep's save still has to ask for the review prompt.
    var owesReviewPrompt = false

    /// Kept after the alert has gone, so its title does not blank during the
    /// dismiss animation. `showsProblem` alone says whether it is up.
    private(set) var problem: SleepRecordProblem?
    var showsProblem = false
    private var refused: Refused?
    /// After an answer nothing more is saved until `release`: the next
    /// question has just moved up under the finger.
    private(set) var isHeld = false
    /// A save is heard before its answer is in `items`.
    @ObservationIgnored private var isSaving = false

    private enum Refused {
        /// nil: a time the clocks skip.
        case time(Date?)
        case type(SleepEntry.SleepType)
    }

    var isAboutStop: Bool { time == .stop }

    private let time: SleepPlanReading.QuestionTime
    private let settings: SleepPlanDeviceSettings
    private let calendar: Calendar

    /// nil when there is nothing to ask.
    init?(about id: UUID, after time: SleepPlanReading.QuestionTime, namesRecord: Bool = false,
          settings: SleepPlanDeviceSettings = SleepPlanDeviceSettings(), now: Date = AppClock.now,
          calendar: Calendar = .current, in context: ModelContext) {
        let due = SleepPlanReading.questions(about: id, after: time, in: context, settings: settings,
                                             now: now, calendar: calendar)
        guard !due.isEmpty, let entry = TimerActions.sleep(id: id, in: context) else { return nil }
        items = due.map { Item(question: $0) }
        sleep = SleepPiece(entry)
        canContinue = SleepPlanReading.canContinue(id, in: context, now: now)
        self.time = time
        self.namesRecord = namesRecord
        self.settings = settings
        self.calendar = calendar
    }

    /// The question about the last stop from a Live Activity. That stop is
    /// asked about once: it is forgotten here, also when it has become too
    /// old or its record has changed.
    static func afterLiveActivityStop(settings: SleepPlanDeviceSettings = SleepPlanDeviceSettings(),
                                      now: Date = AppClock.now, calendar: Calendar = .current,
                                      in context: ModelContext) -> SleepQuestionSession? {
        guard let stop = settings.stopToCheck else { return nil }
        settings.setStopToCheck(nil)
        let record = TimerActions.sleep(id: stop.id, in: context).map { SleepPiece($0) }
        guard stop.isRecent(now: now), stop.isUnchanged(record) else { return nil }
        return SleepQuestionSession(about: stop.id, after: .stop, namesRecord: true, settings: settings,
                                    now: now, calendar: calendar, in: context)
    }

    /// The start's questions about the last sleep started from the widget,
    /// asked once like the stop's: forgotten here too. Only while it runs as
    /// it began: a sleep stopped since has no start questions left, and one
    /// changed in the app was looked at there.
    static func afterWidgetStart(settings: SleepPlanDeviceSettings = SleepPlanDeviceSettings(),
                                 now: Date = AppClock.now, calendar: Calendar = .current,
                                 in context: ModelContext) -> SleepQuestionSession? {
        guard let start = settings.startToCheck else { return nil }
        settings.setStartToCheck(nil)
        let record = TimerActions.sleep(id: start.id, in: context).map { SleepPiece($0) }
        guard start.isRecent(now: now), start.isUnchanged(record) else { return nil }
        return SleepQuestionSession(about: start.id, after: .start(viaEarlier: false), namesRecord: true,
                                    settings: settings, now: now, calendar: calendar, in: context)
    }

    /// Also after a change made elsewhere: a question that no longer applies
    /// goes. Never adds one.
    func refresh(now: Date = AppClock.now, in context: ModelContext) {
        guard !isSaving, !isFinished else { return }
        update(items, now: now, in: context)
    }

    func release() {
        isHeld = false
    }

    // MARK: Answers

    /// "Save" under a time. The time it already has writes nothing: a picker
    /// that was turned and turned back would only drop its seconds.
    /// - Parameter picked: nil: a time the clocks skip.
    func save(_ picked: Date?, lengthConfirmed: Bool = false, now: Date = AppClock.now, in context: ModelContext) {
        answer(now: now, in: context) {
            switch time {
            case .start:
                if !Self.isSame(picked, sleep.start) {
                    let result = TimerActions.setStart(picked, ofRunning: sleep.id, lengthConfirmed: lengthConfirmed,
                                                       now: now, in: context)
                    if case .refused(let found) = result { refuse(found, .time(picked)) }
                    guard result == .saved else { return nil }
                }
                return stored(in: context).map { (.start, .start($0.start)) }
            case .stop:
                guard let entry = TimerActions.sleep(id: sleep.id, in: context), let end = entry.endTime else {
                    return nil
                }
                if !Self.isSame(picked, end) {
                    let draft = SleepRecordDraft(id: entry.id, start: entry.startTime, end: .at(picked),
                                                 type: entry.type)
                    if let found = TimerActions.save(draft, location: entry.location, answersStop: true,
                                                     lengthConfirmed: lengthConfirmed, now: now, in: context) {
                        refuse(found, .time(picked))
                        return nil
                    }
                }
                return stored(in: context)?.end.map { (.wake, .end($0)) }
            }
        }
    }

    /// "Save" on the length alert saves the time or the type it was about.
    func confirmLength(now: Date = AppClock.now, in context: ModelContext) {
        switch refused {
        case .time(let picked): save(picked, lengthConfirmed: true, now: now, in: context)
        case .type(let type): choose(type, lengthConfirmed: true, now: now, in: context)
        case nil: break
        }
    }

    /// "Yes, Awake": the end is right as it is.
    func confirmAwake(now: Date = AppClock.now, in context: ModelContext) {
        answer(now: now, in: context) { sleep.end.map { (.early, .end($0)) } }
    }

    /// Nap or night, for a running sleep and for one that went past midnight.
    func choose(_ type: SleepEntry.SleepType, lengthConfirmed: Bool = false, now: Date = AppClock.now,
                in context: ModelContext) {
        answer(now: now, in: context) {
            switch time {
            case .start:
                TimerActions.setType(type, ofRunning: sleep.id, in: context)
                return (.type, .type(type))
            case .stop:
                if let found = TimerActions.setType(type, ofStopped: sleep.id, answersStop: true,
                                                    lengthConfirmed: lengthConfirmed, now: now, in: context) {
                    refuse(found, .type(type))
                    return nil
                }
                if type == .nap { settings.keepAsNap(sleep.id, day: now, calendar: calendar) }
                return (.midnight, .type(type))
            }
        }
    }

    /// Closes the sheet, whatever else it asks, and also when the sleep can
    /// no longer be continued.
    func continueTimer(now: Date = AppClock.now, in context: ModelContext) {
        guard !isHeld, !isFinished else { return }
        isSaving = true
        didContinue = TimerActions.continueSleep(id: sleep.id, settings: settings, now: now, in: context)
        isSaving = false
        isFinished = true
    }

    // MARK: -

    /// - Parameter work: makes the save and returns what it answered; nil
    ///   when nothing was saved.
    private func answer(now: Date, in context: ModelContext,
                        _ work: () -> (SleepQuestions.Question.Topic, Answer)?) {
        guard !isHeld, !isFinished else { return }
        let before = sleep
        isSaving = true
        let answered = work()
        isSaving = false
        var items = items
        if let (topic, answer) = answered, let index = items.firstIndex(where: { $0.id == topic }) {
            items[index].answer = answer
            isHeld = true
            DayPlanUsage.record(.questionAnswered(.init(topic), Self.reported(answer, before: before)))
        }
        update(items, now: now, in: context)
    }

    private func update(_ items: [Item], now: Date, in context: ModelContext) {
        let due = SleepPlanReading.questions(about: sleep.id, after: time, in: context, settings: settings,
                                             now: now, calendar: calendar)
        let kept = items.compactMap { item in
            if item.answer != nil { return item }
            return due.first { $0.topic == item.id }.map { Item(question: $0) }
        }
        guard let stored = stored(in: context), kept.contains(where: { $0.answer == nil }) else {
            showsProblem = false
            isFinished = true
            return
        }
        self.items = kept
        sleep = stored
        canContinue = SleepPlanReading.canContinue(sleep.id, in: context, now: now)
    }

    private func refuse(_ found: SleepRecordProblem, _ answer: Refused) {
        (problem, refused) = (found, answer)
        showsProblem = true
    }

    private func stored(in context: ModelContext) -> SleepPiece? {
        TimerActions.sleep(id: sleep.id, in: context).map { SleepPiece($0) }
    }

    /// What the analytics report says of an answer: whether a time stayed
    /// the record's own, by the minute, never the time.
    private static func reported(_ answer: Answer, before: SleepPiece) -> AnalyticsEvent.QuestionAnswer {
        switch answer {
        case .start(let start): return isSame(start, before.start) ? .timeKept : .timeChanged
        case .end(let end): return before.end.map { isSame(end, $0) } == true ? .timeKept : .timeChanged
        case .type(let type): return type == .night ? .night : .nap
        }
    }

    private static func isSame(_ picked: Date?, _ saved: Date) -> Bool {
        picked.map { SleepRecordCheck.minute($0) == SleepRecordCheck.minute(saved) } ?? false
    }
}
