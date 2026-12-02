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

    @MainActor
    func run(lengthConfirmed: Bool, now: Date, in context: ModelContext) -> TimerActions.SleepLogResult {
        switch action {
        case .fellAsleep:
            TimerActions.startSleep(at: time, lengthConfirmed: lengthConfirmed, now: now, in: context)
        case .wokeUp(let sleep):
            TimerActions.stopSleep(id: sleep.id, at: time, lengthConfirmed: lengthConfirmed, now: now, in: context)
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

/// The logging block's state on one screen: the sheet it opened and the
/// saves made with one tap.
@MainActor
@Observable
final class SleepLogModel {
    let saver = SleepLogSaver()
    var sheet: SleepLogSheet?
    /// How long until VoiceOver moves to the card's title, after a saved
    /// "Fell Asleep" and, where the card has a title for the baby awake, a
    /// saved "Woke Up"; nil: it stays where it is.
    private(set) var titleFocusDelay: Double?
    private let hasAwakeTitle: Bool

    init(hasAwakeTitle: Bool = false) {
        self.hasAwakeTitle = hasAwakeTitle
    }

    /// A sheet or an alert of the block is up.
    var isPresenting: Bool { sheet != nil || saver.showsProblem }

    /// - Parameter inSheet: the sheet has to close first, and iOS then gives
    ///   the focus back to the button that opened it.
    func logged(_ attempt: SleepLogAttempt, _ result: TimerActions.SleepLogResult?, inSheet: Bool) {
        guard result == .saved else { return }
        switch attempt.action {
        case .fellAsleep: break
        case .wokeUp where hasAwakeTitle: break
        case .wokeUp, .changeStart: return
        }
        titleFocusDelay = SavedRowCueModel.focusDelay * (inSheet ? 2 : 1)
    }

    /// Kept, it would move the focus again each time the card comes back.
    func forgetTitleFocus() {
        titleFocusDelay = nil
    }
}

extension ReviewPromptTrigger {
    /// Counts a finished sleep. A start, a changed start and a stop that
    /// someone else made first count nothing.
    @MainActor
    func sleepLogged(_ attempt: SleepLogAttempt, _ result: TimerActions.SleepLogResult?) {
        guard result == .saved, case .wokeUp = attempt.action else { return }
        entrySaved(.sleep)
    }
}

extension View {
    /// The block's sheets and its one-tap saves' alert, for the screen's root.
    func sleepLogPresentations(_ model: SleepLogModel) -> some View {
        modifier(SleepLogPresentations(model: model))
    }
}

private struct SleepLogPresentations: ViewModifier {
    @Bindable var model: SleepLogModel
    @Environment(\.modelContext) private var modelContext
    @Environment(\.reviewPrompt) private var reviewPrompt
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        @Bindable var saver = model.saver
        content
            .entrySheet(item: $model.sheet) { sheet in
                SleepLogTimeSheet(sheet: sheet, model: model, opensLarge: dynamicTypeSize.isAccessibilitySize)
            }
            .sleepProblemAlert(saver.problem, isPresented: $saver.showsProblem) {
                guard let attempt = saver.refused else { return }
                let result = saver.save(attempt, lengthConfirmed: true, in: modelContext)
                reviewPrompt.sleepLogged(attempt, result)
                model.logged(attempt, result, inSheet: false)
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
