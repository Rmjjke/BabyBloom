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
    @State private var held: [SleepScheduleEdit.Time: Int] = [:]
    /// What was stored when the times were held. Once something else is, by
    /// the same screen open in another tab, that newer choice wins.
    @State private var heldOver: SleepScheduleEdit.Saved?
    @State private var now = AppClock.now
    @State private var hiddenHints = SleepPlanDeviceSettings().hiddenHints
    @State private var earlierMinutes = SleepPlanDeviceSettings().earlierMinutes
    @State private var balanceOn = SleepPlanDeviceSettings().balanceOn
    @AccessibilityFocusState private var focusedTime: SleepScheduleEdit.Time?
    @AccessibilityFocusState private var napsFocused: Bool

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
            }
            preview(edit)
            hints
            planSettings
        }
        .bbScreenTitle("schedule.title".l)
        .onAppear(perform: refresh)
        // A new day can be a new age, with other defaults and limits.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            refresh()
        }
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
                                                     note: napNote(edit)),
                      valueFocus: $napsFocused,
                      onDecrease: { change(saysNaps: true) { $0.decreaseNaps() } },
                      onIncrease: { change(saysNaps: true) { $0.increaseNaps() } },
                      onAuto: {
                          change { $0.backToAuto() }
                          afterVoiceOverMoves { napsFocused = true }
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
                                                save()
                                            }))
                .tint(BBTheme.Colors.primary)
                .accessibilityIdentifier("schedule.hints")
            NavigationLink(destination: HiddenHintsView(hidden: $hiddenHints, hintsOn: hintsOn)) {
                SettingsValueRowLabel(title: "planhint.hidden_title".l,
                                      value: "\(HiddenHintsView.kinds(hiddenHints).count)",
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
                                      value: earlierMinutes.isEmpty
                                          ? "sleeplog.earlier_times_none".l
                                          : earlierMinutes.map(String.init).joined(separator: ", "),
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
                                 held: saved == heldOver ? held : [:],
                                 ageMonths: SleepUsualTable.correctedAgeMonths(birthDate: baby.birthDate,
                                                                               gestationalWeeks: baby.gestationalWeeks,
                                                                               now: moment))
    }

    /// Applies one change at today's age, stores what it saved and keeps what
    /// it held. Only the changed fields are written, so the other time can
    /// still move with the age.
    private func change(saysNaps: Bool = false, _ make: (inout SleepScheduleEdit) -> Void) {
        let moment = AppClock.now
        let before = edit(at: moment)
        var after = before
        make(&after)
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
            now = moment
            store(after.saved, over: before.saved)
            held = after.held
            heldOver = after.saved
        }
        announce(after, saysNaps: saysNaps, saysFit: before.misfit == nil && after.misfit != nil)
    }

    private func store(_ saved: SleepScheduleEdit.Saved, over old: SleepScheduleEdit.Saved) {
        guard saved != old else { return }
        if saved.wakeMinutes != old.wakeMinutes { baby.sleepWakeMinutes = saved.wakeMinutes }
        if saved.bedtimeMinutes != old.bedtimeMinutes { baby.sleepBedtimeMinutes = saved.bedtimeMinutes }
        if saved.napCount != old.napCount { baby.sleepNapCountManual = saved.napCount }
        save()
    }

    private func save() {
        try? modelContext.save()
        WidgetRefresh.profileChanged()
    }

    /// A pushed list, or another screen, can change what is read here.
    private func refresh() {
        let settings = SleepPlanDeviceSettings()
        now = AppClock.now
        hiddenHints = settings.hiddenHints
        earlierMinutes = settings.earlierMinutes
        balanceOn = settings.balanceOn
    }

    // MARK: VoiceOver

    /// One announcement for both: a second one can cut the first off.
    private func announce(_ edit: SleepScheduleEdit, saysNaps: Bool, saysFit: Bool) {
        var parts: [String] = []
        if saysNaps { parts.append(napsText(edit.napCount)) }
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
