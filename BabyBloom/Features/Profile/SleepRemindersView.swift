import SwiftUI
import SwiftData
import UIKit

/// The sleep reminders: the plan's three, each with its lead time, and the
/// parent's own, at most five. These settings belong to this phone, not to
/// the baby; every change applies at once and rebuilds the pending reminders.
/// Takes no baby, as the schedule screen does.
struct SleepRemindersView: View {
    @Query(sort: \Baby.createdAt) private var babies: [Baby]

    var body: some View {
        if let baby = babies.first {
            SleepRemindersForm(baby: baby)
                .id(baby.id)
        } else {
            BBTheme.Colors.background.ignoresSafeArea()
        }
    }
}

private struct SleepRemindersForm: View {
    typealias Kind = SleepPlanDeviceSettings.ReminderKind
    typealias Own = SleepPlanDeviceSettings.OwnReminder

    enum Focus: Hashable {
        case notice
        case plan(Kind)
        case own(UUID)
        case add
    }

    /// The editor's sheet: a saved reminder, or a new one not in the list yet.
    struct Editing: Identifiable {
        let reminder: Own
        let isNew: Bool
        var id: UUID { reminder.id }
    }

    let baby: Baby

    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.scenePhase) private var scenePhase
    @State private var permission = NotificationPermission.shared
    @State private var plan: [Kind: SleepPlanDeviceSettings.Reminder] = [:]
    @State private var own: [Own] = []
    @State private var now = AppClock.now
    @State private var editing: Editing?
    /// Set while the app's request is out, so its answer can move VoiceOver.
    @State private var asking = false
    /// Where VoiceOver goes once the editor has closed after a delete.
    @State private var pendingFocus: Focus?
    @AccessibilityFocusState private var focus: Focus?

    private var noticeKind: SleepRemindersEdit.Notice {
        SleepRemindersEdit.notice(state: permission.state, isRead: permission.isRead)
    }
    private var denied: Bool { noticeKind == .refused }
    private var notAsked: Bool { noticeKind == .notAsked }

    var body: some View {
        List {
            BBScreenListHeading(title: "sleepreminders.title".l)
            if denied || notAsked {
                Section { notice }
            }
            planSection
            ownSection
        }
        .bbReadableList()
        .bbScreenTitle("sleepreminders.title".l)
        .animation(motion, value: denied)
        .animation(motion, value: notAsked)
        .onAppear(perform: reload)
        .task { await NotificationPermission.shared.refresh() }
        // The footer reads the plan in use: a new mode reads it again.
        .onReceive(SleepPlanModeSync.publisher) { reload() }
        // Back from iOS Settings the answer may be another.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            reload()
            Task { await NotificationPermission.shared.refresh() }
        }
        .onChange(of: permission.state) { _, state in
            guard asking, state != .notAsked else { return }
            asking = false
            afterVoiceOverMoves { focus = state == .denied ? .notice : .plan(.beforeNap) }
        }
        // Set while the sheet still slides away, the focus would be lost
        // to the system's own move back to the deleted row.
        .sheet(item: $editing, onDismiss: {
            guard let next = pendingFocus else { return }
            pendingFocus = nil
            afterVoiceOverMoves { focus = next }
        }) { editing in
            SleepReminderEditor(reminder: editing.reminder, isNew: editing.isNew,
                                onSave: save, onDelete: delete)
        }
    }

    private var motion: Animation? {
        reduceMotion ? nil : .easeInOut(duration: 0.25)
    }

    // MARK: Notice

    /// No close, no red and no icon: whether reminders come is the parent's
    /// choice.
    @ViewBuilder
    private var notice: some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
            if denied {
                BBSteppedText("sleepreminders.off_title".l)
                    .foregroundStyle(BBTheme.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($focus, equals: .notice)
                noticeText("sleepreminders.off_body".l)
                noticeButton("medication.open_settings".l, chevron: true, id: "sleepreminders.open_settings") {
                    guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else { return }
                    UIApplication.shared.open(url)
                }
            } else {
                noticeText("sleepreminders.not_asked".l)
                    .accessibilityFocused($focus, equals: .notice)
                noticeButton("sleepreminders.allow".l, chevron: false, id: "sleepreminders.allow", action: ask)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, BBTheme.Spacing.xs)
    }

    private func noticeText(_ text: String) -> some View {
        Text(text)
            .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded))
            .foregroundStyle(BBTheme.Colors.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func noticeButton(_ title: String, chevron: Bool, id: String,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: BBTheme.Spacing.xs) {
                Text(title)
                    .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .semibold, design: .rounded))
                    .multilineTextAlignment(.leading)
                if chevron {
                    Image(systemName: "chevron.forward")
                        .font(BBTheme.Typography.scaled(13, relativeTo: .footnote, weight: .semibold, design: .default))
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(BBTheme.Colors.primary)
            .frame(minWidth: 44, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }

    // MARK: Plan reminders

    private var planSection: some View {
        Section {
            planRows(.beforeNap, icon: "moon.zzz.fill", id: "before_nap")
            planRows(.beforeBedtime, icon: "bed.double.fill", id: "before_bedtime")
            planRows(.beforeWake, icon: "alarm.fill", id: "before_wake")
        } footer: {
            VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
                SleepScheduleFooter("sleepreminders.reach".l)
                if !hasNaps {
                    SleepScheduleFooter("sleepreminders.reach_no_naps".l)
                }
            }
        }
    }

    /// The switch, and its lead time only while it is on. Refused by iOS,
    /// every switch shows off and the lead times hide; the saved choices stay.
    @ViewBuilder
    private func planRows(_ kind: Kind, icon: String, id: String) -> some View {
        let value = reminder(kind)
        SettingsSwitchRow(title: title(kind), hint: nil, systemImage: icon,
                          isOn: Binding(get: { value.isOn && !denied }, set: { turn(kind, $0) }))
            .tint(BBTheme.Colors.primary)
            .disabled(denied)
            .accessibilityFocused($focus, equals: .plan(kind))
            .accessibilityIdentifier("sleepreminders.\(id)")
        if value.isOn && !denied {
            leadRow(kind, value.leadMinutes, id: id)
        }
    }

    private func leadRow(_ kind: Kind, _ lead: Int, id: String) -> some View {
        BBValueRow(shape: .byFit) {
            // The menu carries the label for VoiceOver, with the reminder's
            // name: the label alone is the same on all three.
            Text("sleepreminders.lead".l)
                .font(BBTheme.Typography.scaled(17, relativeTo: .body, weight: .regular, design: .rounded))
                .foregroundStyle(BBTheme.Colors.textPrimary)
                .accessibilityHidden(true)
        } value: {
            Menu {
                ForEach(SleepRemindersEdit.choices(kind, saved: lead), id: \.self) { minutes in
                    // A toggle has the menu's checkmark for the current lead.
                    Toggle(DurationText.minutes(minutes),
                           isOn: Binding(get: { minutes == lead }, set: { _ in setLead(kind, minutes) }))
                }
            } label: {
                HStack(spacing: BBTheme.Spacing.xs) {
                    Text(DurationText.minutes(lead))
                        .font(BBTheme.Typography.scaled(17, relativeTo: .body, weight: .medium, design: .rounded))
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.footnote)
                        .accessibilityHidden(true)
                }
                .foregroundStyle(BBTheme.Colors.primary)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
            }
            .accessibilityLabel(String(format: "sleepreminders.a11y_lead_fmt".l, title(kind)))
            .accessibilityValue(DurationText.minutes(lead))
            .accessibilityIdentifier("sleepreminders.\(id).lead")
        }
        .frame(minHeight: 44)
    }

    private func title(_ kind: Kind) -> String {
        switch kind {
        case .beforeNap: "sleepreminders.before_nap".l
        case .beforeBedtime: "sleepreminders.before_bedtime".l
        case .beforeWake: "sleepreminders.before_wake".l
        }
    }

    private func reminder(_ kind: Kind) -> SleepPlanDeviceSettings.Reminder {
        plan[kind] ?? SleepPlanDeviceSettings().reminder(kind)
    }

    /// The footer's extra line: with no naps in the plan only the bedtime
    /// reminder can come. The nap rows stay, so nothing is lost if naps return.
    private var hasNaps: Bool {
        let months = SleepUsualTable.correctedAgeMonths(birthDate: baby.birthDate,
                                                        gestationalWeeks: baby.gestationalWeeks, now: now)
        // The chain follows the plan in use, so the footer reads the same fit.
        let fit = SleepFitSource.fit(mode: SleepPlanModeSource.shared.mode, in: modelContext, baby: baby,
                                     now: now, calendar: .current)
        return SleepRemindersEdit.hasNaps(row: SleepUsualTable.row(month: months),
                                          schedule: baby.sleepSchedule(correctedAgeMonths: months), fit: fit)
    }

    // MARK: Own reminders

    private var ownSection: some View {
        Section {
            ForEach(Array(own.enumerated()), id: \.element.id) { index, reminder in
                ownRow(reminder, index: index)
            }
            // Gone at five: no dead button is left, and the footer says why.
            if SleepRemindersEdit.canAdd(own) {
                addButton
            }
        } header: {
            Text("sleepreminders.own_title".l)
        } footer: {
            SleepScheduleFooter("sleepreminders.own_limit".l)
        }
    }

    /// The text over its time is one button that opens the editor; the
    /// switch is a target of its own, beside while every word keeps whole
    /// there, else under, and always under at the accessibility sizes.
    @ViewBuilder
    private func ownRow(_ reminder: Own, index: Int) -> some View {
        let isOn = Binding(get: { reminder.isOn && !denied }, set: { setOwnOn(reminder.id, $0) })
        if dynamicTypeSize.isAccessibilitySize {
            ownUnder(reminder, index: index, isOn: isOn)
        } else {
            ViewThatFits(in: .horizontal) {
                ProbedIdealWidth {
                    HStack(spacing: BBTheme.Spacing.sm) {
                        ownButton(reminder, index: index)
                        ownSwitch(reminder, index: index, isOn: isOn)
                    }
                    // The same row one word a line: its ideal width is the
                    // narrowest the drawn row keeps every word whole at.
                    HStack(spacing: BBTheme.Spacing.sm) {
                        ownTexts(reminder.text.oneWordALine, minutes: reminder.minutes)
                        Toggle(isOn: .constant(false)) { EmptyView() }.labelsHidden()
                    }
                    .hidden()
                    .accessibilityHidden(true)
                }
                ownUnder(reminder, index: index, isOn: isOn)
            }
            .wordFitTypesetting()
        }
    }

    private func ownUnder(_ reminder: Own, index: Int, isOn: Binding<Bool>) -> some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
            ownButton(reminder, index: index)
            ownSwitch(reminder, index: index, isOn: isOn)
        }
    }

    private func ownButton(_ reminder: Own, index: Int) -> some View {
        Button {
            editing = Editing(reminder: reminder, isNew: false)
        } label: {
            ownTexts(reminder.text, minutes: reminder.minutes)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityFocused($focus, equals: .own(reminder.id))
        .accessibilityIdentifier("sleepreminders.own.\(index)")
    }

    private func ownTexts(_ text: String, minutes: Int) -> some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
            Text(text)
                .font(BBTheme.Typography.scaled(17, relativeTo: .body, weight: .regular, design: .rounded))
                .foregroundStyle(BBTheme.Colors.textPrimary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
            Text(SleepPlanText.clock(minutes))
                .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded))
                .foregroundStyle(BBTheme.Colors.textSecondary)
        }
    }

    /// Labelled with the reminder's text for VoiceOver, so the two elements
    /// of a row are read as one reminder.
    private func ownSwitch(_ reminder: Own, index: Int, isOn: Binding<Bool>) -> some View {
        Toggle(reminder.text, isOn: isOn)
            .labelsHidden()
            .fixedSize()
            .tint(BBTheme.Colors.primary)
            .disabled(denied)
            .accessibilityIdentifier("sleepreminders.own.\(index).switch")
    }

    private var addButton: some View {
        Button {
            let minutes = SleepRemindersEdit.newMinutes(now: AppClock.now, calendar: .current)
            editing = Editing(reminder: Own(text: "", minutes: minutes), isNew: true)
        } label: {
            Label {
                Text("sleepreminders.own_add".l)
                    .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .semibold, design: .rounded))
                    .multilineTextAlignment(.leading)
            } icon: {
                Image(systemName: "plus.circle.fill")
                    .accessibilityHidden(true)
            }
            .foregroundStyle(BBTheme.Colors.primary)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityFocused($focus, equals: .add)
        .accessibilityIdentifier("sleepreminders.add")
    }

    // MARK: Changes

    private func reload() {
        let settings = SleepPlanDeviceSettings()
        now = AppClock.now
        plan = Dictionary(uniqueKeysWithValues: Kind.allCases.map { ($0, settings.reminder($0)) })
        own = SleepRemindersEdit.sorted(settings.ownReminders)
    }

    /// Turning a switch on also asks, through the app's one request, while
    /// iOS has not been asked yet.
    private func turn(_ kind: Kind, _ isOn: Bool) {
        var value = reminder(kind)
        value.isOn = isOn
        store(kind, value)
        DayPlanUsage.record(.reminderSwitched(.init(kind), isOn: isOn))
        if isOn { askIfNotAsked() }
    }

    private func setLead(_ kind: Kind, _ minutes: Int) {
        var value = reminder(kind)
        value.leadMinutes = minutes
        store(kind, value)
    }

    private func store(_ kind: Kind, _ value: SleepPlanDeviceSettings.Reminder) {
        SleepPlanDeviceSettings().setReminder(kind, value)
        withAnimation(motion) { plan[kind] = value }
        SleepReminderSync.shared.rebuild()
    }

    private func setOwnOn(_ id: UUID, _ isOn: Bool) {
        guard var reminder = own.first(where: { $0.id == id }) else { return }
        reminder.isOn = isOn
        save(reminder)
        DayPlanUsage.record(.reminderSwitched(.own, isOn: isOn))
        if isOn { askIfNotAsked() }
    }

    private func save(_ reminder: Own) {
        guard let list = SleepRemindersEdit.saving(reminder, in: own),
              SleepPlanDeviceSettings().setOwnReminders(list) else { return }
        own = list
        SleepReminderSync.shared.rebuild()
    }

    /// Focus goes to the next row, or to "Add Reminder" after the last.
    private func delete(_ id: UUID) {
        let index = own.firstIndex { $0.id == id } ?? own.count
        let list = SleepRemindersEdit.deleting(id, from: own)
        guard SleepPlanDeviceSettings().setOwnReminders(list) else { return }
        own = list
        SleepReminderSync.shared.rebuild()
        pendingFocus = index < list.count ? .own(list[index].id) : .add
    }

    private func askIfNotAsked() {
        if notAsked { ask() }
    }

    private func ask() {
        asking = true
        NotificationManager.shared.requestPermission()
    }

    /// The tapped element is gone, so VoiceOver moves by itself first and
    /// would override a focus set at once.
    private func afterVoiceOverMoves(_ setFocus: @escaping @MainActor () -> Void) {
        Task {
            try? await Task.sleep(for: .seconds(SavedRowCueModel.focusDelay))
            setFocus()
        }
    }
}
