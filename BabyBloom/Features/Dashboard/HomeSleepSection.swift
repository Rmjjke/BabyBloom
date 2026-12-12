import SwiftData
import SwiftUI

/// Home's day group: the sleep card, the next-feeding line and at most one
/// notice under them. Empty, with no gap, while there is no baby to plan
/// for.
struct HomeSleepSection: View {
    let screen: HomeSleepScreen
    let log: SleepLogModel
    let deleter: SleepRecordDeleter
    /// Nothing covers Home.
    let isInFront: Bool

    @Environment(\.modelContext) private var modelContext
    @AccessibilityFocusState private var isTitleFocused: Bool
    @AccessibilityFocusState private var isNoticeFocused: Bool

    private var home: HomeSleepModel { .shared }

    var body: some View {
        if let reading = home.reading {
            VStack(spacing: BBTheme.Spacing.md) {
                card(reading)
                if let line = reading.feeding?.text {
                    feedingLine(line)
                }
                if let notice = reading.now.notice, let content = reading.notice {
                    self.notice(notice, content)
                        .id(content.id)
                        .transition(.opacity)
                }
            }
            .sleepTitleFocus(log, $isTitleFocused)
            .task(id: screen.focus) { await moveFocus() }
            .onChange(of: seen(reading), initial: true) { _, notice in
                if let notice { home.wasOnScreen(notice) }
            }
            // Keyed on the day too: the same state read again on a new day is
            // that day's use.
            .onChange(of: isInFront ? reading.dayPlanSeen : nil, initial: true) { _, seen in
                if seen != nil { reading.dayPlanUses(at: AppClock.now).forEach { DayPlanUsage.record($0) } }
            }
        }
    }

    // MARK: The card

    private func card(_ reading: HomeSleepModel.Reading) -> some View {
        // The actions keep this copy: a menu can stay open after its sleep
        // has been stopped or deleted.
        let running = reading.running
        return BBNextSleepCard(
            card: reading.card, progress: reading.now.figures.progress, running: running,
            isTitleFocused: $isTitleFocused,
            onTypeChange: { type in
                guard let running else { return }
                TimerActions.setType(type, ofRunning: running.id, in: modelContext)
                home.refresh()
            },
            onAction: act,
            onOpenPlan: { screen.showsPlan = true }
        ) {
            // Read at once, so the title and the button change together.
            SleepLogControls(running: running, continuable: reading.continuable, model: log,
                             deleter: deleter) { home.refresh() }
        }
    }

    // MARK: The next feeding

    /// Not a button: feeding is logged from the quick actions.
    private func feedingLine(_ line: SleepCardContent.Value) -> some View {
        BBValueRow(shape: .byFit) {
            Text(line.label)
                .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded))
                .foregroundStyle(BBTheme.Colors.textSecondary)
                .wordFitTypesetting()
        } value: {
            BBTheme.Typography.metricSmall(line.value.shown)
                .foregroundStyle(BBTheme.Colors.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .bbCard()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(line.label), \(line.value.spoken)")
        .accessibilityIdentifier("home.next_feeding")
    }

    private func act(_ action: SleepCardContent.Action) {
        switch action {
        case .addSleep(let type):
            screen.sheet = .add(type)
        case .changeToNight(let id):
            screen.changeToNight(id, in: home)
        case .putDown:
            home.putDown()
            screen.focus = .title
        }
    }

    // MARK: The notice

    private func notice(_ notice: SleepNotice, _ content: SleepNoticeContent) -> some View {
        BBNoticeCard(
            notice: content, isFocused: $isNoticeFocused,
            onAction: { act($0, on: notice) },
            onClose: {
                home.close(notice)
                screen.focus = .notice
            },
            onHideForToday: { kind in
                home.hideForToday(kind)
                screen.focus = .notice
            },
            onTurnOff: { kind in
                home.turnOff(kind)
                screen.focus = .notice
            },
            onDecline: {
                if case .hint(let hint) = notice { home.decline(hint) }
                screen.focus = .notice
            }
        )
        .onGeometryChange(for: Bool.self) { proxy in
            guard let viewport = proxy.bounds(of: .scrollView) else { return false }
            let visible = viewport.intersection(CGRect(origin: .zero, size: proxy.size))
            return SeenOnScreen.isSeen(height: proxy.size.height, visible: visible.height,
                                       viewport: viewport.height)
        } action: { isInView in
            screen.notice(content.id, isInView: isInView)
        }
    }

    /// The action also answers a notice that is shown once, except "Add
    /// Sleep": that notice goes when a sleep has been added.
    private func act(_ action: SleepNoticeContent.Action, on notice: SleepNotice) {
        if case .hint(let hint) = notice, let week = AnalyticsEvent.WeekHint(hint.kind) {
            DayPlanUsage.record(.weekHintTapped(week, .action))
        }
        switch action {
        case .moveBedtime(let minutes):
            home.moveBedtime(to: minutes)
            home.close(notice)
            screen.focus = .notice
        case .setNaps(let count):
            home.setNaps(count)
            home.close(notice)
            screen.focus = .notice
        case .moveBoth(let wake, let bedtime):
            home.moveBoth(wake: wake, bedtime: bedtime)
            home.close(notice)
            screen.focus = .notice
        case .openSchedule:
            screen.showsSchedule = true
            home.close(notice)
        case .addSleep:
            screen.sheet = .add(.nap)
        }
    }

    private func seen(_ reading: HomeSleepModel.Reading) -> SleepNotice? {
        isInFront && screen.seenNotice == reading.now.notice?.id ? reading.now.notice : nil
    }

    // MARK: VoiceOver

    /// The tapped button is gone, so VoiceOver moves by itself first and
    /// would override a focus set at once. With no notice left it goes to
    /// the card's title.
    private func moveFocus() async {
        guard let target = screen.focus else { return }
        try? await Task.sleep(for: .seconds(SavedRowCueModel.focusDelay))
        if !Task.isCancelled {
            if target == .notice, home.reading?.now.notice != nil {
                isNoticeFocused = true
            } else {
                isTitleFocused = true
            }
        }
        // Kept, it would move the focus again when Home comes back; a newer
        // one stays.
        if screen.focus == target { screen.focus = nil }
    }
}
