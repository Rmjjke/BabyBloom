import SwiftUI
import SwiftData

/// The baby's sleep schedule: the times, whether the plan fits them, the nap
/// count, the plan they give, and the plan's settings. Takes no baby, so any
/// stack can push it, and deleting the profile cannot leave it on a deleted one.
struct SleepScheduleView: View {
    @Query(sort: \Baby.createdAt) private var babies: [Baby]

    var body: some View {
        if let baby = babies.first {
            SleepScheduleForm(baby: baby)
                .id(baby.id)
        } else {
            BBTheme.Colors.background.ignoresSafeArea()
        }
    }
}

/// Everything applies at once; only times that do not fit the plan wait.
/// They are this view's state: going back drops them, another tab does not.
private struct SleepScheduleForm: View {
    let baby: Baby

    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(SubscriptionManager.self) private var store
    @State private var held = SleepScheduleEdit.Held()
    @State private var now = AppClock.now
    @State private var hiddenHints = SleepPlanDeviceSettings().hiddenHints
    @State private var earlierMinutes = SleepPlanDeviceSettings().earlierMinutes
    @State private var balanceOn = SleepPlanDeviceSettings().balanceOn
    // The mode is not observable and a pinned clock never moves `now`, so
    // both are read into state: at the start, on a refresh and on a switch.
    @State private var fitOn = SleepPlanDeviceSettings().fitsPlan
    @State private var fit: SleepFit?
    @AccessibilityFocusState private var focusedTime: SleepScheduleEdit.Time?
    @AccessibilityFocusState private var napsFocused: Bool
    @AccessibilityFocusState private var focusedNapPoint: Int?

    var body: some View {
        let edit = edit(at: now)
        List {
            BBScreenListHeading(title: "schedule.title".l)
            times(edit)
            if let misfit = edit.misfit {
                Section {
                    BBScheduleFit(misfit: misfit, isHeld: edit.isHeld) { bedtime in
                        change { $0.applyFix(bedtime: bedtime) }
                        afterVoiceOverMoves { focusedTime = .bedtime }
                    }
                }
            }
            if edit.row != nil {
                Section { naps(edit) }
                if store.showsRhythmPremium {
                    fitted(paused: edit.shown.hasFixedTimes)
                }
            }
            if let content = SleepNapTimesContent(edit) {
                napTimes(content)
            }
            preview(edit)
            hints
            planSettings
        }
        .bbReadableList()
        .bbScreenTitle("schedule.title".l)
        .onAppear(perform: refresh)
        // A new day can be a new age, with other defaults and limits.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            refresh()
        }
        // A store answer can change the mode while the screen is open: a lapse
        // must take the fitted preview away, a purchase bring it.
        .onReceive(SleepPlanModeSync.publisher) { refresh() }
        .onChange(of: edit.ageMonths) { change { $0.settle() } }
    }

    // MARK: Sections

    private func times(_ edit: SleepScheduleEdit) -> some View {
        Section {
            BBScheduleTimes(schedule: edit.shown, focus: $focusedTime) { time, minutes in
                change { $0.set(time, to: minutes) }
            }
        } footer: {
            SleepScheduleFooter(BBScheduleTimes.limits)
        }
    }

    private func naps(_ edit: SleepScheduleEdit) -> some View {
        BBNapCountRow(content: BBNapCountRow.Content(value: napsText(edit.napCount),
                                                     isAuto: edit.isAutoNaps,
                                                     canDecrease: edit.canDecreaseNaps,
                                                     canIncrease: edit.canIncreaseNaps,
                                                     note: napNote(edit),
                                                     canGoBackToAuto: edit.canGoBackToAuto),
                      valueFocus: $napsFocused,
                      onDecrease: { change(saysNaps: true) { $0.decreaseNaps() } },
                      onIncrease: { change(saysNaps: true) { $0.increaseNaps() } },
                      onAuto: {
                          change { $0.backToAuto() }
                          afterVoiceOverMoves { napsFocused = true }
                      })
    }

    /// - Parameter paused: nap times are fixed by hand, so the fit waits.
    private func fitted(paused: Bool) -> some View {
        Section {
            SettingsSwitchRow(title: "schedule.fitted_switch".l,
                              hint: "schedule.fitted_hint".l,
                              systemImage: "sparkles",
                              isOn: Binding(get: { fitOn },
                                            set: { isOn in
                                                DayPlanUsage.record(.fitSwitched(isOn: isOn))
                                                SleepPlanModeSync.apply(SleepPlanModeSource.shared.setFitSwitch(isOn))
                                                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                                                    refresh()
                                                }
                                            }))
                .tint(BBTheme.Colors.primary)
                .accessibilityIdentifier("schedule.fitted")
        } footer: {
            if paused {
                SleepScheduleFooter("schedule.fitted_paused".l)
                    .accessibilityIdentifier("schedule.fitted.paused")
            }
        }
    }

    private func napTimes(_ content: SleepNapTimesContent) -> some View {
        SleepNapTimesSection(content: content,
                             focus: $focusedNapPoint,
                             onSet: { point in
                                 change(saysMoved: true) { $0.setNapTime(point) }
                                 afterVoiceOverMoves { focusedNapPoint = point }
                             },
                             onFix: { point, minutes in
                                 change(saysMoved: true) { $0.fixNapTime(point, at: minutes) }
                             },
                             onClear: { point in change(saysMoved: true) { $0.clearNapTime(point) } },
                             onClearAll: {
                                 change { $0.clearAllNapTimes() }
                                 afterVoiceOverMoves { focusedNapPoint = 0 }
                             },
                             onFreeNamed: {
                                 let point = content.noFit?.point
                                 change(saysMoved: true) { $0.freeNamedNapTime() }
                                 afterVoiceOverMoves { focusedNapPoint = point }
                             })
    }

    private func preview(_ edit: SleepScheduleEdit) -> some View {
        let plan = edit.plan
        return Section {
            SleepPlanPreview(plan: plan)
        } header: {
            Text("schedule.preview_title".l)
        } footer: {
            VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
                if plan.isNightOnly {
                    SleepScheduleFooter("nextsleep.night_only_body".l)
                } else {
                    if edit.row?.weakEvidence == true {
                        SleepScheduleFooter("dayplan.note_soft".l)
                    }
                    SleepScheduleFooter("schedule.preview_footer".l)
                }
            }
        }
    }

    private var hints: some View {
        let hintsOn = baby.sleepSchedule.hintsOn
        return Section {
            SettingsSwitchRow(title: "planhint.switch".l,
                              hint: "planhint.switch_hint".l,
                              systemImage: "lightbulb.fill",
                              isOn: Binding(get: { hintsOn },
                                            set: { isOn in
                                                baby.sleepHintsOn = isOn
                                                try? modelContext.save()
                                                WidgetRefresh.profileChanged()
                                            }))
                .tint(BBTheme.Colors.primary)
                .accessibilityIdentifier("schedule.hints")
            NavigationLink(destination: HiddenHintsView(hidden: $hiddenHints, hintsOn: hintsOn,
                                                        premium: store.showsRhythmPremium)) {
                SettingsValueRowLabel(title: "planhint.hidden_title".l,
                                      value: "\(HiddenHintsView.kinds(hiddenHints, premium: store.showsRhythmPremium).count)",
                                      systemImage: "eye.slash.fill")
            }
            .accessibilityIdentifier("schedule.hidden")
        } footer: {
            SleepScheduleFooter("planhint.switch_footer".l)
        }
    }

    private var planSettings: some View {
        Section {
            SettingsSwitchRow(title: "schedule.balance_switch".l,
                              hint: "schedule.balance_hint".l,
                              systemImage: "equal.circle.fill",
                              isOn: Binding(get: { balanceOn },
                                            set: { isOn in
                                                SleepPlanDeviceSettings().setBalanceOn(isOn)
                                                balanceOn = isOn
                                            }))
                .tint(BBTheme.Colors.primary)
                .accessibilityIdentifier("schedule.balance")
            NavigationLink(destination: EarlierTimesView(minutes: $earlierMinutes)) {
                SettingsValueRowLabel(title: "sleeplog.earlier_times".l,
                                      value: SleepScheduleView.earlierSummary(earlierMinutes),
                                      systemImage: "clock.arrow.circlepath")
            }
            .accessibilityIdentifier("schedule.earlier")
        }
    }

    private func napsText(_ count: Int) -> String {
        count == 0 ? "schedule.naps_none".l : "\(count)"
    }

    private func napNote(_ edit: SleepScheduleEdit) -> SpokenText? {
        switch edit.napNote {
        case .doesNotFit:
            return SpokenText("schedule.naps_not_fit".l)
        case .usual(let range):
            let numbers = SleepPlanText.numbers(range)
            return SpokenText(String(format: "schedule.naps_usual_fmt".l, numbers.shown),
                              spoken: String(format: "schedule.naps_usual_fmt".l, numbers.spoken))
        case nil:
            return nil
        }
    }

    // MARK: Changes

    private func edit(at moment: Date) -> SleepScheduleEdit {
        let saved = SleepScheduleEdit.Saved(baby)
        return SleepScheduleEdit(saved: saved,
                                 held: held.times(over: saved),
                                 heldNaps: held.naps(over: saved),
                                 ageMonths: SleepUsualTable.correctedAgeMonths(birthDate: baby.birthDate,
                                                                               gestationalWeeks: baby.gestationalWeeks,
                                                                               now: moment),
                                 fit: fit)
    }

    /// Applies one change at today's age, stores what it saved and keeps what
    /// it held.
    /// - Parameter saysMoved: a nap time changed, so the first plan time it
    ///   moved is said.
    private func change(saysNaps: Bool = false, saysMoved: Bool = false,
                        _ make: (inout SleepScheduleEdit) -> Void) {
        let moment = AppClock.now
        let before = edit(at: moment)
        var after = before
        make(&after)
        var newFit: SleepFit?
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
            now = moment
            SleepScheduleStore.save(after.saved, to: baby, from: .schedule, in: modelContext)
            held = SleepScheduleEdit.Held(times: after.held, naps: after.heldNaps, over: after.saved)
            // The saved times are part of what the fit reads.
            newFit = readFit(at: moment)
            fit = newFit
        }
        // What the screen now draws: a cleared last time brings the fit back.
        after.fit = newFit
        let times = (before: SleepNapTimesContent(before), after: SleepNapTimesContent(after))
        let noFit = times.after?.noFitNews(since: times.before)
        let moved = saysMoved && noFit == nil ? times.after?.firstMoved(since: times.before) : nil
        announce(after, saysNaps: saysNaps, saysFit: before.misfit == nil && after.misfit != nil,
                 moved: moved, noFit: noFit)
    }

    /// A pushed list, or another screen, can change what is read here.
    private func refresh() {
        let settings = SleepPlanDeviceSettings()
        now = AppClock.now
        hiddenHints = settings.hiddenHints
        earlierMinutes = settings.earlierMinutes
        balanceOn = settings.balanceOn
        fitOn = settings.fitsPlan
        fit = readFit(at: now)
    }

    private func readFit(at moment: Date) -> SleepFit? {
        SleepFitSource.fit(mode: SleepPlanModeSource.shared.mode, in: modelContext, baby: baby, now: moment,
                           calendar: .current)
    }

    // MARK: VoiceOver

    /// One announcement for both: a second one can cut the first off.
    private func announce(_ edit: SleepScheduleEdit, saysNaps: Bool, saysFit: Bool,
                          moved: SleepNapTimesContent.Row? = nil, noFit: String? = nil) {
        var parts: [String] = []
        if saysNaps { parts.append(napsText(edit.napCount)) }
        if let noFit { parts.append(noFit) }
        if let moved { parts.append([moved.label, moved.shown.spoken].joined(separator: ", ")) }
        if saysFit { parts.append("schedule.fit_title".l) }
        guard !parts.isEmpty else { return }
        AccessibilityNotification.Announcement(parts.joined(separator: ", ")).post()
    }

    /// The tapped button is gone, so VoiceOver moves by itself first and
    /// would override a focus set at once.
    private func afterVoiceOverMoves(_ setFocus: @escaping @MainActor () -> Void) {
        Task {
            try? await Task.sleep(for: .seconds(SavedRowCueModel.focusDelay))
            setFocus()
        }
    }
}

extension SleepScheduleView {
    /// The chosen "a little earlier" times, each with its unit and kept on it,
    /// on the app's list dot: bare «5, 10» named no unit and put a Latin comma
    /// into Japanese and Chinese.
    static func earlierSummary(_ minutes: [Int]) -> String {
        minutes.isEmpty
            ? "sleeplog.earlier_times_none".l
            : ReportFormat.countList(minutes.map(DurationText.minutes))
    }
}
