import SwiftData
import SwiftUI

/// What the logging block and its sheets save. A running sleep is the piece
/// as it was when the parent began.
enum SleepLogAction: Equatable {
    case fellAsleep
    case wokeUp(SleepPiece)
    case changeStart(SleepPiece)
}

/// One save, with the time it was made for. "Save" on the length alert saves
/// this time, not the moment the alert was answered.
struct SleepLogAttempt: Equatable {
    let action: SleepLogAction
    /// nil: a time the clocks skip.
    let time: Date?
    /// Chosen in the time sheet, not the moment of a tap.
    var picked = false

    @MainActor
    func run(lengthConfirmed: Bool, now: Date, in context: ModelContext) -> TimerActions.SleepLogResult {
        switch action {
        case .fellAsleep:
            TimerActions.startSleep(at: time, lengthConfirmed: lengthConfirmed, now: now, in: context)
        case .wokeUp(let sleep):
            TimerActions.stopSleep(id: sleep.id, at: time, picked: picked, lengthConfirmed: lengthConfirmed, now: now, in: context)
        case .changeStart(let sleep):
            TimerActions.setStart(time, ofRunning: sleep.id, lengthConfirmed: lengthConfirmed, now: now, in: context)
        }
    }

    /// Where "Change the Time" goes once this save was refused over `field`;
    /// nil when the sleep is no longer running.
    @MainActor
    func sheetToFix(_ field: SleepRecordField, in context: ModelContext) -> SleepLogSheet? {
        switch action {
        case .fellAsleep:
            return SleepLogSheet(action: .fellAsleep, fixing: time)
        case .wokeUp(let sleep):
            return Self.running(sleep, in: context).map { sleep in
                // No wake time can fix a start that is inside another sleep.
                field == .start
                    ? SleepLogSheet(action: .changeStart(sleep), fixing: sleep.start)
                    : SleepLogSheet(action: .wokeUp(sleep), fixing: time.map { max($0, sleep.start) })
            }
        case .changeStart(let sleep):
            return Self.running(sleep, in: context).map { SleepLogSheet(action: .changeStart($0), fixing: time) }
        }
    }

    @MainActor
    private static func running(_ sleep: SleepPiece, in context: ModelContext) -> SleepPiece? {
        TimerActions.sleep(id: sleep.id, in: context).flatMap { $0.isActive ? SleepPiece($0) : nil }
    }
}

struct SleepLogSheet: Identifiable, Equatable {
    let action: SleepLogAction
    /// The time "Change the Time" came with: the sheet opens on its picker.
    var fixing: Date?

    /// Without the time: "Change the Time" in an open sheet stays in it.
    var id: String {
        switch action {
        case .fellAsleep: "fellAsleep"
        case .wokeUp(let sleep): "wokeUp-\(sleep.id)"
        case .changeStart(let sleep): "changeStart-\(sleep.id)"
        }
    }
}

/// Saves from one place, the block or a sheet, and keeps what its alert needs.
@MainActor
@Observable
final class SleepLogSaver {
    /// Longer than a double tap, short enough for a parent not to wait.
    static let holdSeconds = 0.6

    /// Kept after the alert has gone, so its title does not blank during the
    /// dismiss animation. `showsProblem` alone says whether it is up.
    private(set) var problem: SleepRecordProblem?
    var showsProblem = false
    private(set) var refused: SleepLogAttempt?
    /// After a save nothing more is saved from here until `release`: the
    /// block's button has just turned into its opposite, and the second tap
    /// of a double tap would end the sleep the first one began.
    private(set) var isHeld = false

    /// nil while held.
    @discardableResult
    func save(_ attempt: SleepLogAttempt, lengthConfirmed: Bool = false, now: Date = AppClock.now,
              in context: ModelContext) -> TimerActions.SleepLogResult? {
        guard !isHeld else { return nil }
        let result = attempt.run(lengthConfirmed: lengthConfirmed, now: now, in: context)
        switch result {
        case .refused(let found):
            problem = found
            refused = attempt
            showsProblem = true
        case .saved, .gone:
            isHeld = true
        }
        return result
    }

    func release() {
        isHeld = false
    }
}

/// The logging block's state on one screen: the sheet it opened, the saves
/// made with one tap, and the question a save raised.
@MainActor
@Observable
final class SleepLogModel {
    let saver = SleepLogSaver()
    var sheet: SleepLogSheet?
    /// The question that is up.
    var question: SleepQuestionSession?
    /// Raised in a sheet, which has to close first.
    private var nextQuestion: SleepQuestionSession?
    /// `question` is nil again when its sheet has closed. Kept after that: a
    /// swipe let go of reports a sheet as closed while it is still up, and it
    /// closes once more.
    private var shownQuestion: SleepQuestionSession?
    /// How long until VoiceOver moves to the card's title, after a saved
    /// "Fell Asleep" and, where the card has a title for the baby awake, a
    /// saved "Woke Up", and after a sleep is continued; nil: it stays where
    /// it is. With a question, once that has closed.
    private(set) var titleFocusDelay: Double?
    private let hasAwakeTitle: Bool
    /// Home's block, whose saves the analytics report counts.
    private let isOnHome: Bool

    init(hasAwakeTitle: Bool = false, isOnHome: Bool = false) {
        self.hasAwakeTitle = hasAwakeTitle
        self.isOnHome = isOnHome
    }

    /// A sheet or an alert of the block is up.
    var isPresenting: Bool {
        sheet != nil || question != nil || nextQuestion != nil || saver.showsProblem
    }

    /// What follows a save: a finished sleep is counted, and the save's
    /// question comes up, or the review prompt and the title's focus come
    /// at once. A changed start, and a stop that someone else made first,
    /// raise none of it.
    /// - Parameters:
    ///   - inSheet: the parent picked the time there. The sheet has to close
    ///     first, and iOS then gives the focus back to what opened it.
    ///   - review: the trigger where the save was made.
    func logged(_ attempt: SleepLogAttempt, _ result: TimerActions.SleepLogResult?, inSheet: Bool,
                review: ReviewPromptTrigger, settings: SleepPlanDeviceSettings = SleepPlanDeviceSettings(),
                now: Date = AppClock.now, calendar: Calendar = .current, in context: ModelContext) {
        guard result == .saved else { return }
        let id: UUID?
        let time: SleepPlanReading.QuestionTime
        var isCounted = false
        switch attempt.action {
        case .fellAsleep:
            id = Self.runningSleep(in: context)
            time = .start(viaEarlier: inSheet)
        case .wokeUp(let sleep):
            id = sleep.id
            time = .stop
            isCounted = settings.countsStop(of: sleep.id)
        case .changeStart:
            return
        }
        if isOnHome { DayPlanUsage.record(.homeSleepLogged(time == .stop ? .wokeUp : .fellAsleep)) }
        if isCounted { review.logged(.sleep) }
        if let id, let raised = SleepQuestionSession(about: id, after: time, settings: settings, now: now,
                                                     calendar: calendar, in: context) {
            raised.owesReviewPrompt = isCounted
            if inSheet { nextQuestion = raised } else { show(raised) }
            return
        }
        if isCounted { review.askAfterSave() }
        if time != .stop || hasAwakeTitle { moveTitleFocus(afterSheet: inSheet) }
    }

    /// The time sheet has closed.
    /// - Parameter review: the screen's own, also in `questionClosed`.
    func sheetClosed(review: ReviewPromptTrigger, now: Date = AppClock.now, in context: ModelContext) {
        guard let next = nextQuestion else { return }
        nextQuestion = nil
        next.refresh(now: now, in: context)
        if next.isFinished { finish(next, review: review) } else { show(next) }
    }

    func questionClosed(review: ReviewPromptTrigger) {
        if let shownQuestion { finish(shownQuestion, review: review) }
    }

    /// "Continue Timer" in "More". Nothing when it is no longer possible: the
    /// menu can stay open past that.
    func continueSleep(_ id: UUID, settings: SleepPlanDeviceSettings = SleepPlanDeviceSettings(),
                       now: Date = AppClock.now, in context: ModelContext) {
        guard TimerActions.continueSleep(id: id, settings: settings, now: now, in: context) else { return }
        moveTitleFocus(afterSheet: false)
    }

    private func show(_ session: SleepQuestionSession) {
        question = session
        shownQuestion = session
    }

    private func finish(_ session: SleepQuestionSession, review: ReviewPromptTrigger) {
        if session.owesReviewPrompt {
            session.owesReviewPrompt = false
            review.askAfterSave()
        }
        if !session.isAboutStop || session.didContinue || hasAwakeTitle { moveTitleFocus(afterSheet: true) }
    }

    private func moveTitleFocus(afterSheet: Bool) {
        titleFocusDelay = SavedRowCueModel.focusDelay * (afterSheet ? 2 : 1)
    }

    /// After a saved start, the sleep it began: no other may run then.
    private static func runningSleep(in context: ModelContext) -> UUID? {
        var newest = FetchDescriptor<SleepEntry>(predicate: #Predicate { $0.endTime == nil },
                                                 sortBy: [SortDescriptor(\.startTime, order: .reverse)])
        newest.fetchLimit = 1
        return (try? context.fetch(newest))?.first?.id
    }

    /// Kept, it would move the focus again each time the card comes back.
    func forgetTitleFocus() {
        titleFocusDelay = nil
    }
}

extension View {
    /// The block's sheets, its one-tap saves' alert and the question a save
    /// raised, for the screen's root.
    func sleepLogPresentations(_ model: SleepLogModel) -> some View {
        modifier(SleepLogPresentations(model: model))
    }
}

private struct SleepLogPresentations: ViewModifier {
    @Bindable var model: SleepLogModel
    @Environment(\.modelContext) private var modelContext
    @Environment(\.reviewPrompt) private var reviewPrompt
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    func body(content: Content) -> some View {
        @Bindable var saver = model.saver
        content
            .entrySheet(item: $model.sheet, onDismiss: {
                model.sheetClosed(review: reviewPrompt, in: modelContext)
            }) { sheet in
                SleepLogTimeSheet(sheet: sheet, model: model, opensLarge: dynamicTypeSize.isAccessibilitySize)
            }
            .entrySheet(item: $model.question, onDismiss: {
                model.questionClosed(review: reviewPrompt)
            }) { session in
                BBSleepQuestionSheet(session: session,
                                     opensLarge: BBSleepQuestionSheet.opensLarge(at: dynamicTypeSize, width: horizontalSizeClass))
            }
            .sleepProblemAlert(saver.problem, isPresented: $saver.showsProblem) {
                guard let attempt = saver.refused else { return }
                let result = saver.save(attempt, lengthConfirmed: true, in: modelContext)
                model.logged(attempt, result, inSheet: false, review: reviewPrompt, in: modelContext)
            } onChangeTime: { field in
                model.sheet = saver.refused?.sheetToFix(field, in: modelContext)
            }
            .task(id: saver.isHeld) {
                guard saver.isHeld else { return }
                try? await Task.sleep(for: .seconds(SleepLogSaver.holdSeconds))
                saver.release()
            }
    }
}
