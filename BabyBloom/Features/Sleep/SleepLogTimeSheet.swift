import SwiftUI

/// A past time for the sleep timer. "Earlier…" offers "N min ago" rows, each
/// a save of its own, and "Exact Time", a picker with Save. Change Start Time
/// is the picker alone.
struct SleepLogTimeSheet: View {
    let sheet: SleepLogSheet
    /// Its `sheet` opens another of the block's sheets in this one's place.
    let model: SleepLogModel

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.reviewPrompt) private var reviewPrompt
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var detent: PresentationDetent
    @State private var saver = SleepLogSaver()
    /// Set as the sheet opens: while a baby sleeps more rows become possible,
    /// and one that appeared later would move the others under a finger.
    @State private var rows: [Int]
    /// nil until the picker first opens, and kept when it closes.
    @State private var times: SleepFormTimes?
    @State private var isExactOpen: Bool
    /// Counts the times the picker has to be shown: it has just opened, or
    /// "Change the Time" has come back to it.
    @State private var pickerCues = 0
    @AccessibilityFocusState private var focusedPicker: SleepTimeFocus?
    @ScaledMetric(relativeTo: .footnote) private var chevron: CGFloat = 13

    private static let pickerID = "picker"

    init(sheet: SleepLogSheet, model: SleepLogModel, opensLarge: Bool) {
        self.sheet = sheet
        self.model = model
        let now = AppClock.now
        let rows = switch sheet.action {
        case .fellAsleep: SleepEarlier.rows(SleepPlanDeviceSettings().earlierMinutes, after: nil, now: now)
        case .wokeUp(let sleep):
            SleepEarlier.rows(SleepPlanDeviceSettings().earlierMinutes, after: sleep.start, now: now)
        case .changeStart: [Int]()
        }
        let opensPicker = rows.isEmpty || sheet.fixing != nil
        _detent = State(initialValue: opensLarge ? .large : .medium)
        _rows = State(initialValue: rows)
        _isExactOpen = State(initialValue: opensPicker)
        _times = State(initialValue: opensPicker ? Self.times(for: sheet, at: sheet.fixing ?? now) : nil)
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: BBTheme.Spacing.md) {
                        BBSheetHeading(title: title)
                        if !isChangeStart {
                            choices
                        }
                        if isExactOpen, times != nil {
                            SleepTimeField(field: field, times: shownTimes, focus: $focusedPicker)
                                .id(Self.pickerID)
                                .transition(.opacity)
                        }
                    }
                    .padding(BBTheme.Spacing.md)
                }
                // Below the rows, the picker can be under the pinned Save on a
                // short screen.
                .onChange(of: pickerCues) { showPicker(proxy) }
                .onAppear {
                    if sheet.fixing != nil { showPicker(proxy) }
                }
            }
            .background(BBTheme.Colors.background.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) {
                if isExactOpen {
                    BBSheetFooter {
                        BBPrimaryButton("button.save".l, icon: "checkmark") { savePicked() }
                            .accessibilityIdentifier(isChangeStart ? "sleep.start.save" : "sleep.earlier.save")
                    }
                }
            }
            .bbSheetTitle(title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    BBBarButton(.cancel) { dismiss() }
                }
                if isExactOpen {
                    ToolbarItem(placement: .confirmationAction) {
                        BBBarButton(.save) { savePicked() }
                    }
                }
            }
        }
        .presentationDragIndicator(.visible)
        .presentationDetents([.medium, .large], selection: $detent)
        .sleepProblemAlert(saver.problem, isPresented: $saver.showsProblem) {
            if let attempt = saver.refused { save(attempt, lengthConfirmed: true) }
        } onChangeTime: { changeTime($0) }
    }

    // MARK: Rows

    private var choices: some View {
        // The clock times move on with the minute; a tap saves what is shown.
        TimelineView(.everyMinute) { context in
            VStack(spacing: 0) {
                ForEach(rows, id: \.self) { minutes in
                    agoRow(minutes, time: SleepEarlier.time(minutes, before: AppClock.ticking(context.date)))
                    Divider().padding(.horizontal, BBTheme.Spacing.md)
                }
                exactRow
            }
            .background(BBTheme.Colors.surface)
            .cornerRadius(BBTheme.Radius.md)
            .bbShadow(BBTheme.Shadow.card)
        }
    }

    private func agoRow(_ minutes: Int, time: Date) -> some View {
        Button {
            save(SleepLogAttempt(action: sheet.action, time: SleepEarlier.time(minutes, before: AppClock.now)))
        } label: {
            BBValueRow(shape: .byFit) {
                Text(PluralFamily.sleepLogAgo.text(minutes).gluingNumbersToUnits)
                    .font(Self.valueFont)
                    .foregroundStyle(BBTheme.Colors.textPrimary)
            } value: {
                Text(ReportFormat.glued(time.appTimeOfDay))
                    .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded))
                    .foregroundStyle(BBTheme.Colors.textSecondary)
            }
            .multilineTextAlignment(.leading)
            .sleepChoiceRow()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("sleep.earlier.\(minutes)")
    }

    private var exactRow: some View {
        Button { toggleExact() } label: {
            HStack(spacing: BBTheme.Spacing.sm) {
                Text("sleeplog.exact_time".l)
                    .font(Self.valueFont)
                    .foregroundStyle(BBTheme.Colors.textPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Image(systemName: "chevron.down")
                    .font(.system(size: chevron, weight: .semibold))
                    .foregroundStyle(BBTheme.Colors.textSecondary)
                    .rotationEffect(.degrees(isExactOpen ? 180 : 0))
                    .accessibilityHidden(true)
            }
            .sleepChoiceRow()
        }
        .buttonStyle(.plain)
        .accessibilityValue(isExactOpen ? "weekly.a11y_expanded".l : "weekly.a11y_collapsed".l)
        .accessibilityIdentifier("sleep.earlier.exact")
    }

    private static var valueFont: Font {
        BBTheme.Typography.scaled(17, relativeTo: .body, weight: .medium, design: .rounded)
    }

    // MARK: The picker

    private var isChangeStart: Bool {
        if case .changeStart = sheet.action { return true }
        return false
    }

    /// The time this sheet sets.
    private var field: SleepRecordField {
        if case .wokeUp = sheet.action { return .end }
        return .start
    }

    private var title: String {
        switch sheet.action {
        case .fellAsleep: "sleeplog.fell_asleep_earlier".l
        case .wokeUp: "sleeplog.woke_up_earlier".l
        case .changeStart: "sleeplog.change_start".l
        }
    }

    /// A wake's start is the sleep's own and is not on screen.
    private static func times(for sheet: SleepLogSheet, at time: Date) -> SleepFormTimes {
        switch sheet.action {
        case .fellAsleep: SleepFormTimes(start: time, end: time)
        case .wokeUp(let sleep): SleepFormTimes(start: sleep.start, end: max(time, sleep.start))
        case .changeStart(let sleep):
            SleepFormTimes(start: sheet.fixing == nil ? sleep.start : time, end: time)
        }
    }

    /// Only drawn once `times` is set.
    private var shownTimes: Binding<SleepFormTimes> {
        Binding {
            times ?? Self.times(for: sheet, at: AppClock.now)
        } set: {
            times = $0
        }
    }

    private func toggleExact() {
        if times == nil { times = Self.times(for: sheet, at: AppClock.now) }
        let opens = !isExactOpen
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { isExactOpen = opens }
        if opens { pickerCues += 1 }
    }

    /// After a pause: the picker has just been added, or the closing alert is
    /// about to give the focus back to what opened it.
    private func showPicker(_ proxy: ScrollViewProxy) {
        Task {
            try? await Task.sleep(for: .seconds(SavedRowCueModel.focusDelay))
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                proxy.scrollTo(Self.pickerID, anchor: .bottom)
            }
            focusedPicker = SleepTimeFocus(field: field, hasClock: true)
        }
    }

    // MARK: Saving

    private func savePicked() {
        guard let times else { return }
        let picked: Date?
        switch field {
        case .start:
            picked = times.resolved(isOpen: true, now: AppClock.now).start
        case .end:
            if case .at(let end) = times.resolved(isOpen: false, now: AppClock.now).end {
                picked = end
            } else {
                picked = nil
            }
        }
        save(SleepLogAttempt(action: sheet.action, time: picked))
    }

    private func save(_ attempt: SleepLogAttempt, lengthConfirmed: Bool = false) {
        let result = saver.save(attempt, lengthConfirmed: lengthConfirmed, in: modelContext)
        reviewPrompt.sleepLogged(attempt, result)
        model.logged(attempt, result, inSheet: true)
        switch result {
        case .saved, .gone: dismiss()
        case .refused, nil: break
        }
    }

    private func changeTime(_ refusedField: SleepRecordField) {
        guard let attempt = saver.refused,
              let fix = attempt.sheetToFix(refusedField, in: modelContext) else {
            dismiss()
            return
        }
        guard fix.id == sheet.id else {
            model.sheet = fix
            return
        }
        // A skipped time has no date to set: the picker keeps showing it.
        if let time = fix.fixing { times = Self.times(for: fix, at: time) }
        if isExactOpen {
            pickerCues += 1
        } else {
            toggleExact()
        }
    }
}

private extension View {
    /// A row of the sheet's list: the whole row is the target, its side
    /// padding too.
    func sleepChoiceRow() -> some View {
        padding(.horizontal, BBTheme.Spacing.md)
            .padding(.vertical, BBTheme.Spacing.sm)
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .contentShape(Rectangle())
    }
}
