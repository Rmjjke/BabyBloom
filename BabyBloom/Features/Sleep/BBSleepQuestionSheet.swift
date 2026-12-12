import SwiftData
import SwiftUI

/// Asks about a sleep that is already saved, and says why. Two questions
/// share the sheet, each with its own title, reason and buttons.
struct BBSleepQuestionSheet: View {
    let session: SleepQuestionSession

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var detent: PresentationDetent
    @State private var times: SleepFormTimes
    @AccessibilityFocusState private var focusedTitle: TitleFocus?
    @AccessibilityFocusState private var focusedPicker: SleepTimeFocus?

    private typealias Topic = SleepQuestions.Question.Topic

    private enum TitleFocus: Hashable {
        case sheet
        case question(Topic)
    }

    init(session: SleepQuestionSession, opensLarge: Bool) {
        self.session = session
        _detent = State(initialValue: opensLarge ? .large : .medium)
        _times = State(initialValue: Self.times(of: session.sleep))
    }

    /// Large at the accessibility sizes, and in regular width: on the iPad
    /// the medium detent floats as a short card with the second action at
    /// its lower edge. The presenter passes its width: a detent changed on
    /// appear could show the medium one for a moment first.
    static func opensLarge(at size: DynamicTypeSize, width: UserInterfaceSizeClass?) -> Bool {
        size.isAccessibilitySize || width == .regular
    }

    private static func times(of sleep: SleepPiece) -> SleepFormTimes {
        SleepFormTimes(start: sleep.start, end: sleep.end ?? sleep.start)
    }

    var body: some View {
        @Bindable var session = session
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: BBTheme.Spacing.md) {
                    BBSheetHeading(title: title, placement: .content)
                        .accessibilityFocused($focusedTitle, equals: .sheet)
                        .accessibilityIdentifier("sleep.question.\(isPair ? "title" : firstTopic)")
                    if session.namesRecord {
                        text(recordLine.shown)
                            .accessibilityLabel(recordLine.spoken)
                            .accessibilityIdentifier("sleep.question.record")
                    }
                    if isPair {
                        pair
                    } else if let item = session.items.first {
                        question(item)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(BBTheme.Spacing.md)
            }
            .background(BBTheme.Colors.background.ignoresSafeArea())
            .bbSheetTitle(title, placement: .content)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    BBBarButton(.close) { dismiss() }
                }
            }
        }
        .accessibilityAction(.escape) { dismiss() }
        .presentationDragIndicator(.visible)
        .presentationDetents([.medium, .large], selection: $detent)
        .sleepProblemAlert(session.problem, isPresented: $session.showsProblem) {
            change { session.confirmLength(in: modelContext) }
        } onChangeTime: { _ in
            Task {
                // A refused time is still in the picker. A refused type can be
                // asked about with none on the sheet.
                if hasPicker {
                    try? await Task.sleep(for: .seconds(SavedRowCueModel.focusDelay))
                    focusedPicker = SleepTimeFocus(field: timeField, hasClock: true)
                } else if let openTitle {
                    await focus(openTitle)
                }
            }
        }
        .onReceive(ModelSaves.publisher) { change { session.refresh(in: modelContext) } }
        .onChange(of: session.isFinished, initial: true) { _, isFinished in
            if isFinished { dismiss() }
        }
        // Changed elsewhere, such as from the Lock Screen: the picker must not
        // put the old time back.
        .onChange(of: [session.sleep.start, session.sleep.end]) {
            times = Self.times(of: session.sleep)
        }
        .task { await focus(.sheet) }
        .task(id: session.isHeld) {
            guard session.isHeld else { return }
            try? await Task.sleep(for: .seconds(SleepLogSaver.holdSeconds))
            session.release()
        }
        .onChange(of: answeredCount) {
            guard let openTitle else { return }
            Task { await focus(openTitle) }
        }
    }

    private var isPair: Bool { session.items.count > 1 }

    private var firstTopic: String { session.items.first?.id.rawValue ?? "" }

    private var answeredCount: Int { session.items.filter { $0.answer != nil }.count }

    /// The title of the first question still asked.
    private var openTitle: TitleFocus? {
        session.items.first { $0.answer == nil }.map { isPair ? .question($0.id) : .sheet }
    }

    private var hasPicker: Bool {
        session.items.contains { $0.answer == nil && ($0.id == .start || $0.id == .wake) }
    }

    private var title: String {
        isPair ? "sleepcheck.two_title".l : session.items.first.map { Self.title($0.question) } ?? ""
    }

    private var recordLine: SpokenText { SleepRecordMessage.name(session.sleep, now: AppClock.now) }

    private var pair: some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.lg) {
            ForEach(session.items) { item in
                if item.id != session.items.first?.id { Divider() }
                VStack(alignment: .leading, spacing: BBTheme.Spacing.md) {
                    BBSheetHeading(title: Self.title(item.question), placement: .content)
                        .accessibilityFocused($focusedTitle, equals: .question(item.id))
                        .accessibilityIdentifier("sleep.question.\(item.id.rawValue)")
                    question(item)
                }
            }
        }
    }

    // MARK: One question

    /// Once answered, a line with what is saved takes the place of the
    /// reason and the controls.
    @ViewBuilder
    private func question(_ item: SleepQuestionSession.Item) -> some View {
        if let answer = item.answer {
            text(Self.saved(answer))
                .accessibilityIdentifier("sleep.question.\(item.id.rawValue).saved")
        } else {
            text(why(item.question))
            controls(item.question)
        }
    }

    @ViewBuilder
    private func controls(_ question: SleepQuestions.Question) -> some View {
        switch question {
        case .fellAsleepEarlier:
            picker
            primary("button.save".l, .start) { savePicked() }
        case .confirmWake:
            picker
            buttons {
                primary("button.save".l, .wake) { savePicked() }
                if session.canContinue { continueTimer(.wake) }
            }
        case .wokeEarly:
            buttons {
                secondary("sleepcheck.early_yes".l, .early) { session.confirmAwake(in: modelContext) }
                continueTimer(.early)
            }
        case .napOrNight(let napBedtime):
            napOrNight(napBedtime)
        case .logAsNight:
            buttons {
                secondary("sleepcheck.midnight_change".l, .midnight) { session.choose(.night, in: modelContext) }
                secondary("sleepcheck.midnight_keep".l, .midnight, isFirst: false) {
                    session.choose(.nap, in: modelContext)
                }
            }
        }
    }

    @ViewBuilder
    private func napOrNight(_ napBedtime: Int) -> some View {
        let planned = SleepPlanText.plannedTime(napBedtime)
        let nap = "sleepcheck.type_nap_fmt".l
        choice("sleep.type.nap".l, isFirst: true,
               line: SpokenText(String(format: nap, planned.shown), spoken: String(format: nap, planned.spoken))) {
            session.choose(.nap, in: modelContext)
        }
        choice("sleep.type.night".l, isFirst: false,
               line: SpokenText(String(format: "sleepcheck.type_night_fmt".l,
                                       SleepPlanText.clock(session.sleep.start)))) {
            session.choose(.night, in: modelContext)
        }
        text("sleepcheck.type_note".l, color: BBTheme.Colors.textSecondary)
    }

    /// The line under the button is the button's value for VoiceOver.
    private func choice(_ title: String, isFirst: Bool, line: SpokenText,
                        action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
            secondary(title, .type, isFirst: isFirst, action: action)
                .accessibilityValue(line.spoken)
            text(line.shown, color: BBTheme.Colors.textSecondary)
                .accessibilityHidden(true)
        }
    }

    private var timeField: SleepRecordField { session.sleep.isRunning ? .start : .end }

    private var picker: some View {
        SleepTimeField(field: timeField, times: $times, focus: $focusedPicker)
    }

    private func continueTimer(_ topic: Topic) -> some View {
        secondary("sleeplog.continue_timer".l, topic, isFirst: false) {
            session.continueTimer(in: modelContext)
        }
    }

    private func savePicked() {
        guard TypedTimeEntry.endForSave() else { return }
        session.save(times.picked(timeField, now: AppClock.now), in: modelContext)
    }

    // MARK: Parts

    private func buttons<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: BBTheme.Spacing.sm) { content() }
    }

    private func primary(_ title: String, _ topic: Topic, action: @escaping () -> Void) -> some View {
        BBPrimaryButton(title) { change(action) }
            .accessibilityIdentifier("sleep.question.\(topic.rawValue).first")
    }

    private func secondary(_ title: String, _ topic: Topic, isFirst: Bool = true,
                           action: @escaping () -> Void) -> some View {
        BBSecondaryButton(title) { change(action) }
            .accessibilityIdentifier("sleep.question.\(topic.rawValue).\(isFirst ? "first" : "second")")
    }

    private func text(_ text: String, color: Color = BBTheme.Colors.textPrimary) -> some View {
        Text(text)
            .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded))
            .foregroundStyle(color)
            .wordFitTypesetting()
            .fixedSize(horizontal: false, vertical: true)
    }

    /// What an answered question showed gives way to its line.
    private func change(_ action: () -> Void) {
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25), action)
    }

    /// After a pause: the sheet, or the buttons of the question before, have
    /// to go first, and iOS then moves the focus by itself.
    private func focus(_ target: TitleFocus) async {
        try? await Task.sleep(for: .seconds(SavedRowCueModel.focusDelay))
        if !Task.isCancelled { focusedTitle = target }
    }

    // MARK: Texts

    private static func title(_ question: SleepQuestions.Question) -> String {
        switch question {
        case .fellAsleepEarlier: "sleepcheck.start_title".l
        case .napOrNight: "sleepcheck.type_title".l
        case .confirmWake: "sleepcheck.wake_title".l
        case .wokeEarly: "sleepcheck.early_title".l
        case .logAsNight: "sleepcheck.midnight_title".l
        }
    }

    private func why(_ question: SleepQuestions.Question) -> String {
        switch question {
        case .fellAsleepEarlier: "sleepcheck.start_why".l
        case .napOrNight: "sleepcheck.type_why".l
        case .confirmWake(.overPlan): "sleepcheck.wake_why_plan".l
        case .confirmWake(.overLongest): "sleepcheck.wake_why_long".l
        case .confirmWake(.overLongestNightOnly): "sleepcheck.wake_why_long_night_only".l
        case .wokeEarly:
            ReportFormat.sentence("sleepcheck.early_why_fmt".l,
                                  value: DurationText.minutes(SleepQuestions.minutes(of: session.sleep)))
        case .logAsNight: "sleepcheck.midnight_why".l
        }
    }

    private static func saved(_ answer: SleepQuestionSession.Answer) -> String {
        switch answer {
        case .start(let date): String(format: "sleepcheck.saved_start_fmt".l, SleepPlanText.clock(date))
        case .end(let date): String(format: "sleepcheck.saved_end_fmt".l, SleepPlanText.clock(date))
        case .type(let type): String(format: "sleepcheck.saved_type_fmt".l, type.displayName.l)
        }
    }
}
