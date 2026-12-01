import SwiftUI

/// The logging block in its card, with the running sleep above it, on Home
/// and on the Sleep screen. The block's sheets and alerts are on each
/// screen's root.
struct SleepLogCard: View {
    enum Place { case home, sleepScreen }

    let place: Place
    let active: SleepEntry?
    let model: SleepLogModel
    let deleter: SleepRecordDeleter

    @Environment(\.modelContext) private var modelContext
    @Environment(\.reviewPrompt) private var reviewPrompt
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AccessibilityFocusState private var isTitleFocused: Bool

    var body: some View {
        // The actions keep this copy: a menu can stay open after its sleep
        // has been stopped or deleted.
        let running = active.map { SleepPiece($0) }
        // One stack for both states, so the button stays the same view (and
        // keeps VoiceOver's focus) as it changes its word.
        VStack(alignment: .leading, spacing: BBTheme.Spacing.md) {
            if let running {
                VStack(alignment: .leading,
                       spacing: place == .home ? BBTheme.Spacing.sm : BBTheme.Spacing.md) {
                    titleAndTimer(running)
                    SleepTypeControl(type: running.type) { type in
                        TimerActions.setType(type, ofRunning: running.id, in: modelContext)
                    }
                }
            }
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
            })
        }
        .padding(isLargeBox ? BBTheme.Spacing.lg : BBTheme.Spacing.md)
        .background { box }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(active == nil ? "sleep.log.card" : "timer.card.sleep")
        .task(id: model.titleFocusDelay) {
            guard let delay = model.titleFocusDelay else { return }
            try? await Task.sleep(for: .seconds(delay))
            if !Task.isCancelled { isTitleFocused = true }
            model.forgetTitleFocus()
        }
    }

    /// The Sleep screen's running card keeps the larger padding and corners
    /// of its timer card.
    private var isLargeBox: Bool { active != nil && place == .sleepScreen }

    @ViewBuilder
    private var box: some View {
        if active == nil {
            // The card's own look, without its padding: the padding above
            // changes with the state, and the block has to stay one view.
            Color.clear.bbCard(padding: 0)
        } else {
            let shape = RoundedRectangle(cornerRadius: isLargeBox ? BBTheme.Radius.lg : BBTheme.Radius.md)
            shape
                .fill(BBTheme.Colors.sleep.opacity(0.08))
                .background(BBTheme.Colors.background, in: shape)
                .overlay(shape.stroke(BBTheme.Colors.sleep.opacity(0.3), lineWidth: 1.5))
        }
    }

    private func titleAndTimer(_ running: SleepPiece) -> some View {
        // A sleep becomes the night going on as the plan's day moves.
        TimelineView(.everyMinute) { context in
            let title = title(at: AppClock.ticking(context.date))
            BBTimerFit(startTime: running.start, showsHours: true) {
                heading(title)
                    .foregroundStyle(BBTheme.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($isTitleFocused)
            }
        }
    }

    @ViewBuilder
    private func heading(_ title: String) -> some View {
        if dynamicTypeSize.isAccessibilitySize {
            // Always above the timer here, so only a word can miss the width.
            BBSteppedText(title)
        } else {
            // Plain, so that its ideal width is the whole line: the stepped
            // text's is its widest word, and it would wrap beside the timer.
            BBTheme.Typography.title3(title).wordFitTypesetting()
        }
    }

    private func title(at now: Date) -> String {
        let reading = SleepPlanReading(in: modelContext, now: now)
        return (reading?.isNightContinuing == true ? "nextsleep.night_continues" : "status.sleeping_now").l
    }

    private func log(_ action: SleepLogAction) {
        let attempt = SleepLogAttempt(action: action, time: AppClock.now)
        let result = model.saver.save(attempt, in: modelContext)
        reviewPrompt.sleepLogged(attempt, result)
        model.logged(attempt, result, inSheet: false)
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
