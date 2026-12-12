import SwiftData
import SwiftUI

/// The Sleep screen's card: the logging block, with the running sleep above
/// it. The block's sheets and alerts are on the screen's root.
struct SleepLogCard: View {
    let active: SleepEntry?
    /// Those "Continue Timer" is chosen among.
    let recent: [SleepPiece]
    let model: SleepLogModel
    let deleter: SleepRecordDeleter

    @Environment(\.modelContext) private var modelContext
    @AccessibilityFocusState private var isTitleFocused: Bool

    var body: some View {
        // The actions keep this copy: a menu can stay open after its sleep
        // has been stopped or deleted.
        let running = active.map { SleepPiece($0) }
        // One stack for both states, so the button stays the same view (and
        // keeps VoiceOver's focus) as it changes its word.
        VStack(alignment: .leading, spacing: BBTheme.Spacing.md) {
            if let running {
                titleAndTimer(running)
                SleepTypeControl(type: running.type) { type in
                    TimerActions.setType(type, ofRunning: running.id, in: modelContext)
                }
            }
            // In both states too, or the button would be a new view and lose
            // the focus. By the minute: a sleep can be continued for a while
            // only.
            TimelineView(.everyMinute) { _ in
                // Not the tick: it is the minute's start, and a stop made in
                // that minute is after it.
                let continuable = SleepContinue.candidate(among: recent, now: AppClock.now)
                SleepLogControls(running: running, continuable: continuable, model: model, deleter: deleter)
            }
        }
        // The running card keeps the larger padding and corners of its timer
        // card.
        .padding(running == nil ? BBTheme.Spacing.md : BBTheme.Spacing.lg)
        .background { SleepCardBox(isAsleep: running != nil, asleepRadius: BBTheme.Radius.lg) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(active == nil ? "sleep.log.card" : "timer.card.sleep")
        .sleepTitleFocus(model, $isTitleFocused)
    }

    private func titleAndTimer(_ running: SleepPiece) -> some View {
        // A sleep becomes the night going on as the plan's day moves.
        TimelineView(.everyMinute) { context in
            SleepTimerHeading(title: title(at: AppClock.ticking(context.date)), start: running.start,
                              isFocused: $isTitleFocused, identifier: "sleep.log.title")
        }
    }

    private func title(at now: Date) -> String {
        let reading = SleepPlanReading(in: modelContext, now: now)
        return SleepPlanText.sleepingTitle(nightContinues: reading?.isNightContinuing == true)
    }
}

/// A sleep card's box. A background, not a wrapper: around the content it
/// would make the logging block another view in each state.
struct SleepCardBox: View {
    let isAsleep: Bool
    var asleepRadius: CGFloat = BBTheme.Radius.md

    var body: some View {
        if isAsleep {
            let shape = RoundedRectangle(cornerRadius: asleepRadius)
            shape
                .fill(BBTheme.Colors.sleep.opacity(0.08))
                .background(BBTheme.Colors.background, in: shape)
                .overlay(shape.stroke(BBTheme.Colors.sleep.opacity(0.3), lineWidth: 1.5))
        } else {
            Color.clear.bbCard(padding: 0)
        }
    }
}

/// A running sleep's title beside its timer, or above it.
struct SleepTimerHeading: View {
    let title: String
    let start: Date
    var isFocused: AccessibilityFocusState<Bool>.Binding
    let identifier: String
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        BBTimerFit(startTime: start) {
            heading
                .foregroundStyle(BBTheme.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused(isFocused)
                .accessibilityIdentifier(identifier)
        }
    }

    @ViewBuilder
    private var heading: some View {
        if dynamicTypeSize.isAccessibilitySize {
            // Always above the timer here, so only a word can miss the width.
            BBSteppedText(title)
        } else {
            // Plain, so that its ideal width is the whole line: the stepped
            // text's is its widest word, and it would wrap beside the timer.
            BBTheme.Typography.title3(title).wordFitTypesetting()
        }
    }
}

/// The logging block, wired to its screen's model.
struct SleepLogControls: View {
    /// The actions keep these copies.
    let running: SleepPiece?
    /// The stopped sleep "Continue Timer" brings back.
    let continuable: SleepPiece?
    let model: SleepLogModel
    let deleter: SleepRecordDeleter
    /// After a tap that saves at once, also one that saved nothing.
    var onLogged: () -> Void = {}

    @Environment(\.modelContext) private var modelContext
    @Environment(\.reviewPrompt) private var reviewPrompt
    @Query(sort: \Baby.createdAt) private var babies: [Baby]

    var body: some View {
        let action = running.map(SleepLogAction.wokeUp) ?? .fellAsleep
        BBSleepLogBlock(isAsleep: running != nil, onLog: {
            log(action)
        }, onEarlier: {
            model.sheet = SleepLogSheet(action: action)
        }, onChangeStart: {
            guard let running else { return }
            model.sheet = SleepLogSheet(action: .changeStart(running))
        }, onCancelSleep: {
            guard let running else { return }
            deleter.requestCancel(running.id, in: modelContext)
        }, onContinue: continuable.map { sleep in
            {
                model.continueSleep(sleep.id, in: modelContext)
                onLogged()
            }
        }, girl: babies.first?.isGirl)
    }

    private func log(_ action: SleepLogAction) {
        let attempt = SleepLogAttempt(action: action, time: AppClock.now)
        let result = model.saver.save(attempt, in: modelContext)
        model.logged(attempt, result, inSheet: false, review: reviewPrompt, in: modelContext)
        onLogged()
    }
}

extension View {
    /// Moves VoiceOver to the card's title once `model` asks for it.
    func sleepTitleFocus(_ model: SleepLogModel, _ isFocused: AccessibilityFocusState<Bool>.Binding) -> some View {
        task(id: model.titleFocusDelay) {
            guard let delay = model.titleFocusDelay else { return }
            try? await Task.sleep(for: .seconds(delay))
            if !Task.isCancelled { isFocused.wrappedValue = true }
            model.forgetTitleFocus()
        }
    }
}

/// The running sleep's type. A change is saved at once.
struct SleepTypeControl: View {
    let type: SleepEntry.SleepType
    let onChange: (SleepEntry.SleepType) -> Void

    var body: some View {
        BBValueRow(shape: .byFit) {
            // The menu carries the label for VoiceOver, so it is read once.
            Text("form.sleep_type".l)
                .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded))
                .foregroundStyle(BBTheme.Colors.textPrimary)
                .accessibilityHidden(true)
        } value: {
            Menu {
                ForEach(SleepEntry.SleepType.allCases, id: \.self) { option in
                    // A toggle has the menu's checkmark for the current type.
                    Toggle(option.displayName.l, isOn: Binding(get: { option == type },
                                                              set: { _ in onChange(option) }))
                        .accessibilityIdentifier("sleep.type.\(option.rawValue)")
                }
            } label: {
                HStack(spacing: BBTheme.Spacing.xs) {
                    Text(type.displayName.l)
                        .font(BBTheme.Typography.scaled(17, relativeTo: .body, weight: .medium, design: .rounded))
                        .multilineTextAlignment(.leading)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.footnote)
                        .accessibilityHidden(true)
                }
                .foregroundStyle(BBTheme.Colors.primary)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel("form.sleep_type".l)
            .accessibilityValue(type.displayName.l)
            .accessibilityIdentifier("sleep.type.menu")
        }
        .frame(minHeight: 44)
    }
}
