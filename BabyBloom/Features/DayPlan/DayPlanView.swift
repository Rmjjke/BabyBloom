import SwiftUI

/// The day plan as its own screen: what is now, what comes next, what is
/// done. It draws `DayPlanContent` from the reading Home's card shows and
/// computes nothing; it reads the model again on the card's minute tick.
struct DayPlanView: View {
    @State private var screen = HomeSleepScreen()
    @Environment(SubscriptionManager.self) private var store
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AccessibilityFocusState private var focusedHeader: Header?
    /// The schedule screen's switch, read again each time the screen shows.
    @State private var balanceOn = SleepPlanDeviceSettings().balanceOn
    @State private var showsHow = false
    @State private var showsSchedule = false
    @State private var showsPaywall = false

    private enum Header: Hashable { case top, energy, summary, next, done, balance, tomorrow }

    /// Which row opened it, for the analytics report.
    private let entry: AnalyticsEvent.PlanEntry

    init(from entry: AnalyticsEvent.PlanEntry) {
        self.entry = entry
    }

    private var home: HomeSleepModel { .shared }

    /// What moves when it changes: a section coming or going, a row moving
    /// between them. A minute passing moves nothing.
    private struct Shape: Equatable {
        let state: SleepCard.State?
        let notes: [String]
        let summary: Bool
        let next: Int
        let done: Int
        let balance: Bool
        let strip: Int?
        let mark: Bool
        let tomorrow: Bool
        let locked: Bool
        let energy: DayPlanEnergy.Kind?
    }

    var body: some View {
        let reading = home.reading
        let content = reading.map(planContent)
        let energy = reading.flatMap(energyContent)
        ScrollView {
            VStack(alignment: .leading, spacing: BBTheme.Spacing.lg) {
                BBScreenHeading(title: "dayplan.title".l, topPadding: 0)
                if let content { sections(content, energy: energy) }
                lastCard
            }
            .padding(.horizontal, BBTheme.Spacing.md)
            .padding(.top, BBTheme.Spacing.md)
            .padding(.bottom, BBTheme.Spacing.xl)
            .bbReadableColumn()
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25),
                       value: content.map {
                           Shape(state: reading?.now.card.state, notes: $0.notes.map(\.id), summary: $0.summary != nil,
                                 next: $0.next.count, done: $0.done.count, balance: balanceOn && $0.balance != nil,
                                 strip: $0.strip?.filled, mark: $0.showsMark, tomorrow: $0.tomorrow != nil,
                                 locked: $0.locked, energy: energy?.kind)
                       })
        }
        .background(BBTheme.Colors.background.ignoresSafeArea())
        .accessibilityIdentifier("dayplan.screen")
        .bbScreenTitle("dayplan.title".l)
        .sleepPlanRefresh()
        .onAppear {
            balanceOn = SleepPlanDeviceSettings().balanceOn
            home.refresh()
            DayPlanUsage.record(.planOpened(entry))
        }
        // Keyed on what shows: a strip step or Tomorrow coming in while the
        // screen is open is that day's use too.
        .onChange(of: Self.uses(content, energy: energy), initial: true) { _, uses in
            uses.forEach { DayPlanUsage.record($0) }
        }
        .sheet(isPresented: $showsHow) { DayPlanHowSheet(mode: home.reading?.mode ?? .table) }
        // A sheet, so closing it leaves the screen where it was scrolled.
        .sheet(isPresented: $showsPaywall) { PaywallView(source: .lockedCard) }
        .navigationDestination(isPresented: $showsSchedule) { SleepScheduleView() }
        .homeSleepPresentations(screen)
        .task(id: screen.focus) { await moveFocus() }
    }

    /// What the screen shows of 1.6, for the day's report: the strip's step,
    /// Tomorrow, the energy's state.
    private static func uses(_ content: DayPlanContent?, energy: DayPlanEnergy?) -> [AnalyticsEvent.DayPlanUse] {
        var uses: [AnalyticsEvent.DayPlanUse] = []
        if let filled = content?.strip?.filled, let step = AnalyticsEvent.StripStep(filled: filled) {
            uses.append(.stripSeen(step))
        }
        if content?.tomorrow != nil { uses.append(.tomorrowSeen) }
        if let energy { uses.append(.energySeen(.init(energy.kind))) }
        return uses
    }

    private func planContent(_ reading: HomeSleepModel.Reading) -> DayPlanContent {
        DayPlanContent(reading, premium: store.rhythmPremium)
    }

    /// Free for everyone, so it reads nothing of Premium; 1.6 only.
    private func energyContent(_ reading: HomeSleepModel.Reading) -> DayPlanEnergy? {
        ReleaseFlag.rhythm.isOn ? DayPlanEnergy(reading.now) : nil
    }

    @ViewBuilder
    private func sections(_ content: DayPlanContent, energy: DayPlanEnergy?) -> some View {
        if let strip = content.strip {
            BBPlanStrip(filled: strip.filled, texts: strip.texts)
                .accessibilityIdentifier("dayplan.strip")
                .transition(.opacity)
        }
        if content.showsMark || !content.notes.isEmpty {
            VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
                if content.showsMark {
                    BBPlanMark(text: "dayplan.mark".l)
                        .accessibilityIdentifier("dayplan.mark")
                        .transition(.opacity)
                }
                ForEach(content.notes, id: \.id) { note in
                    Text(note.text)
                        .font(Self.textFont)
                        .foregroundStyle(BBTheme.Colors.textSecondary)
                        .wordFitTypesetting()
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier(note.id)
                    // With no top section the action stands under the line it
                    // answers, the first one, before the softer line.
                    if content.top == nil, note.id == content.notes.first?.id, let action = content.action {
                        own(action)
                    }
                }
            }
        }
        // After the fit's strip or mark, before the day's summary and Now.
        if let energy {
            section("energy.title".l, .energy, id: "dayplan.energy") { DayPlanEnergyCard(energy: energy) }
        }
        if let summary = content.summary {
            section("dayplan.summary_title".l, .summary, id: "dayplan.summary") {
                VStack(alignment: .leading, spacing: BBTheme.Spacing.md) {
                    ForEach(summary, id: \.label) { value($0) }
                    if let note = content.summaryNote { text(SpokenText(note)) }
                }
            }
        }
        if let top = content.top {
            section(top.header, .top, id: "dayplan.now") {
                // The action swaps with the parts: left outside, its button would
                // go at the tap and shorten the card under the old text.
                BBInPlaceSwap(value: NowFace(state: home.reading?.now.card.state, parts: top.parts,
                                             action: content.action), key: \.key) { face in
                    VStack(alignment: .leading, spacing: BBTheme.Spacing.md) {
                        VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
                            ForEach(Array(face.parts.enumerated()), id: \.offset) { _, part in self.part(part) }
                        }
                        if let action = face.action { own(action) }
                    }
                }
            }
        }
        if !content.next.isEmpty {
            section("dayplan.next".l, .next, id: "dayplan.next") { rows(content.next, prefix: "dayplan.next") }
        }
        if !content.done.isEmpty {
            section("dayplan.done".l, .done, id: "dayplan.done") { rows(content.done, prefix: "dayplan.done") }
        }
        if balanceOn, let balance = content.balance {
            section("dayplan.balance_title".l, .balance, id: "dayplan.balance") {
                VStack(alignment: .leading, spacing: BBTheme.Spacing.md) {
                    ForEach(balance.rows, id: \.label) { value($0) }
                    if let sentence = balance.sentence { text(SpokenText(sentence)) }
                }
            }
        }
        // After the balance, which is about today.
        if let tomorrow = content.tomorrow {
            VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
                section("dayplan.tomorrow_title".l, .tomorrow, id: "dayplan.tomorrow") {
                    rows(tomorrow, prefix: "dayplan.tomorrow")
                }
                text(SpokenText("dayplan.tomorrow_note".l))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityIdentifier("dayplan.tomorrow.note")
            }
            .transition(.opacity)
        }
        // Only the name of what is sold: no figure of it behind the lock.
        if content.locked {
            BBLockedCard(title: "dayplan.locked_title".l, teaser: "dayplan.locked_teaser".l) {
                Analytics.shared.track(.lockedCardTapped(.plan))
                showsPaywall = true
            }
                .accessibilityIdentifier("dayplan.locked")
                .transition(.opacity)
        }
    }

    /// The last card: the way to the schedule, then "How the Plan Works".
    private var lastCard: some View {
        VStack(spacing: 0) {
            if ReleaseFlag.rhythm.isOn {
                scheduleRow
                Divider()
            }
            how
        }
        .bbCard()
    }

    /// The schedule screen, pushed in this screen's stack; the row has its
    /// name in Settings.
    private var scheduleRow: some View {
        Button { showsSchedule = true } label: {
            HStack(spacing: BBTheme.Spacing.sm) {
                Text("schedule.title".l)
                    .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .semibold, design: .rounded))
                    .foregroundStyle(BBTheme.Colors.primary)
                    .multilineTextAlignment(.leading)
                    .wordFitTypesetting()
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: BBTheme.Spacing.sm)
                Image(systemName: "chevron.forward")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(BBTheme.Colors.textSecondary)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(BBScaleButtonStyle())
        .accessibilityIdentifier("dayplan.schedule")
    }

    /// "How the Plan Works": a whole-row button with no chevron, since it
    /// opens a sheet. The sheet takes the focus.
    private var how: some View {
        Button { showsHow = true } label: {
            Text("dayplan.how.title".l)
                .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .semibold, design: .rounded))
                .foregroundStyle(BBTheme.Colors.primary)
                .multilineTextAlignment(.leading)
                .wordFitTypesetting()
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(BBScaleButtonStyle())
        .accessibilityIdentifier("dayplan.how")
    }

    // MARK: Parts

    private func section<Content: View>(_ title: String, _ header: Header, id: String,
                                        @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
            // Now's header changes with the state, as its rows do.
            BBInPlaceSwap(value: title) { BBTheme.Typography.title3($0) }
                .foregroundStyle(BBTheme.Colors.textPrimary)
                .wordFitTypesetting()
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .accessibilityFocused($focusedHeader, equals: header)
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
                .bbCard()
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(id)
        .transition(.opacity)
    }

    @ViewBuilder
    private func part(_ part: DayPlanContent.Part) -> some View {
        switch part {
        case .title(let title):
            BBSteppedText(title)
                .foregroundStyle(BBTheme.Colors.textPrimary)
        case .value(let value):
            self.value(value)
        case .text(let text):
            self.text(text)
        }
    }

    /// The label over the value at every size, as on the notice.
    private func value(_ value: DayPlanContent.Value) -> some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
            Text(value.label)
                .font(Self.textFont)
                .foregroundStyle(BBTheme.Colors.textSecondary)
                .wordFitTypesetting()
            BBTheme.Typography.metricSmall(value.value.shown)
                .foregroundStyle(BBTheme.Colors.textPrimary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value.label), \(value.value.spoken)")
    }

    private func text(_ text: SpokenText) -> some View {
        Text(text.shown)
            .font(Self.textFont)
            .foregroundStyle(BBTheme.Colors.textSecondary)
            .wordFitTypesetting()
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(text.spoken)
    }

    private func rows(_ rows: [DayPlanContent.Row], prefix: String) -> some View {
        DayPlanRows(rows: rows, prefix: prefix)
    }

    /// The card's own action, with its words and what it does.
    private func own(_ action: SleepCardContent.Action) -> some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
            if let explanation = action.explanation { text(SpokenText(explanation)) }
            BBSecondaryButton(action.title) { act(action) }
                .accessibilityIdentifier("dayplan.action")
        }
    }

    private func act(_ action: SleepCardContent.Action) {
        switch action {
        case .addSleep(let type):
            // The sheet takes the focus.
            screen.sheet = .add(type)
        case .changeToNight(let id):
            screen.changeToNight(id, in: home)
        case .putDown:
            home.putDown()
            screen.focus = .title
        }
    }

    // MARK: VoiceOver

    /// After an action, to the top section's header, or the first header on
    /// the screen when that section has gone. The tapped button may be gone,
    /// so VoiceOver moves by itself first.
    private func moveFocus() async {
        guard let target = screen.focus else { return }
        try? await Task.sleep(for: .seconds(SavedRowCueModel.focusDelay))
        if !Task.isCancelled, let reading = home.reading {
            let content = planContent(reading)
            focusedHeader = content.top != nil ? .top
                : energyContent(reading) != nil ? .energy
                : content.summary != nil ? .summary
                : !content.next.isEmpty ? .next
                : !content.done.isEmpty ? .done
                : balanceOn && content.balance != nil ? .balance
                : content.tomorrow != nil ? .tomorrow : nil
        }
        if screen.focus == target { screen.focus = nil }
    }

    private static var textFont: Font {
        BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded)
    }
}

/// A section's rows, read only: none of them is a button.
struct DayPlanRows: View {
    let rows: [DayPlanContent.Row]
    let prefix: String

    var body: some View {
        BBInPlaceSwap(value: rows) { rows in
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 { Divider() }
                    Group {
                        switch row {
                        case .sleep(let type, let time, let duration, let inSchedule):
                            BBPlanRow(type: type, time: time, duration: duration,
                                      footer: inSchedule.map { BBPlanRow.Footer(label: $0.label, value: $0.value) })
                        case .awake(let label, let value):
                            BBPlanAwakeRow(label: label, value: value)
                        }
                    }
                    .accessibilityIdentifier("\(prefix).\(index)")
                }
            }
        }
    }
}

/// "Day Plan" with its chevron: the way to the plan screen from Home's card
/// and from the Sleep tab; on the Sleep tab "Rhythm" takes the same row. The
/// whole row is the target.
struct DayPlanLinkRow: View {
    var title = "dayplan.title"
    let identifier: String
    let action: () -> Void

    /// Points along the reading order, so a right-to-left layout mirrors it.
    private var chevron: String { "chevron.forward" }

    var body: some View {
        Button(action: action) {
            HStack(spacing: BBTheme.Spacing.sm) {
                Text(title.l)
                    .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .semibold, design: .rounded))
                    .foregroundStyle(BBTheme.Colors.primary)
                    .multilineTextAlignment(.leading)
                    .wordFitTypesetting()
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: BBTheme.Spacing.sm)
                Image(systemName: chevron)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(BBTheme.Colors.textSecondary)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(BBScaleButtonStyle())
        .accessibilityIdentifier(identifier)
    }
}

/// What the Now section shows, swapped as one.
private struct NowFace: Equatable {
    let state: SleepCard.State?
    let parts: [DayPlanContent.Part]
    let action: SleepCardContent.Action?

    /// Another card is another state, action, or part title or label; a
    /// line's words and a value's time (the minutes to go) change in place.
    var key: Key {
        Key(state: state, action: action, parts: parts.map {
            switch $0 {
            case .title(let title): "title:" + title
            case .value(let value): "value:" + value.label
            case .text: "text"
            }
        })
    }

    struct Key: Equatable {
        let state: SleepCard.State?
        let action: SleepCardContent.Action?
        let parts: [String]
    }
}
