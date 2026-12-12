import SwiftUI

/// One of the parent's own sleep reminders: its text and the time it comes
/// every day. Nothing is stored until Save; a saved reminder can be deleted
/// here, after a question.
struct SleepReminderEditor: View {
    typealias Own = SleepPlanDeviceSettings.OwnReminder

    let isNew: Bool
    let onSave: (Own) -> Void
    let onDelete: (UUID) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var reminder: Own
    @State private var confirmDelete = false
    @TimeEntryChoice private var entry
    @State private var reason: String?

    init(reminder: Own, isNew: Bool, onSave: @escaping (Own) -> Void, onDelete: @escaping (UUID) -> Void) {
        self.isNew = isNew
        self.onSave = onSave
        self.onDelete = onDelete
        _reminder = State(initialValue: reminder)
    }

    private var title: String {
        isNew ? "sleepreminders.own_new_title".l : "sleepreminders.own_edit_title".l
    }

    private var canSave: Bool {
        SleepRemindersEdit.canSave(text: reminder.text)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: BBTheme.Spacing.lg) {
                        BBSheetHeading(title: title)
                        fields
                        if !isNew {
                            Button(role: .destructive) { confirmDelete = true } label: {
                                Text("sleepreminders.own_delete".l)
                                    .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .medium, design: .rounded))
                                    .multilineTextAlignment(.leading)
                                    .frame(minHeight: 44, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .accessibilityIdentifier("sleepreminders.edit.delete")
                        }
                    }
                    .padding(BBTheme.Spacing.md)
                }
                BBSheetFooter {
                    // BBPrimaryButton has no disabled look of its own.
                    BBPrimaryButton("button.save".l, icon: "checkmark") { save() }
                        .disabled(!canSave)
                        .opacity(canSave ? 1 : 0.4)
                        .accessibilityIdentifier("sleepreminders.edit.save")
                }
            }
            .background(BBTheme.Colors.background.ignoresSafeArea())
            .bbSheetTitle(title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    BBBarButton(.cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    BBBarButton(.save) { save() }
                        .disabled(!canSave)
                        .accessibilityIdentifier("sleepreminders.edit.bar_save")
                }
            }
            .alert("sleepreminders.own_delete_title".l, isPresented: $confirmDelete) {
                Button("button.delete".l, role: .destructive) {
                    onDelete(reminder.id)
                    dismiss()
                }
                Button("button.cancel".l, role: .cancel) {}
            }
        }
        .presentationDragIndicator(.visible)
    }

    private var fields: some View {
        VStack(alignment: .leading, spacing: 0) {
            fieldLabel("sleepreminders.own_text".l)
                .padding(.bottom, BBTheme.Spacing.xs)
            // Vertical, so a long text grows instead of scrolling sideways.
            TextField("sleepreminders.own_placeholder".l, text: $reminder.text, axis: .vertical)
                .bbPlaceholderLabel("sleepreminders.own_placeholder".l, text: reminder.text)
                .oneParagraph($reminder.text)
                .accessibilityLabel(Text("sleepreminders.own_text".l))
                .accessibilityIdentifier("sleepreminders.edit.text")
            Divider().padding(.vertical, BBTheme.Spacing.sm)
            timeRow
        }
        .medicationField()
    }

    /// One picker while it fits beside its label: each one here is a
    /// UIDatePicker. Under the label at the accessibility sizes.
    @ViewBuilder
    private var timeRow: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                timeStacked
            } else {
                BBFirstFit {
                    HStack(spacing: 0) {
                        timeLabel
                        Spacer(minLength: BBTheme.Spacing.sm)
                        timePicker
                    }
                } otherwise: {
                    timeStacked
                }
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        if let reason {
            BBTypedTimeReason(text: reason, identifier: "sleepreminders.edit.time")
        }
    }

    private var timeStacked: some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
            timeLabel.fixedSize(horizontal: false, vertical: true)
            timePicker
        }
    }

    /// The picker has the label for VoiceOver, so it is read once.
    private var timeLabel: some View {
        Text("form.time".l)
            .font(BBTheme.Typography.scaled(17, relativeTo: .body, weight: .regular, design: .rounded))
            .foregroundStyle(BBTheme.Colors.textPrimary)
            .accessibilityHidden(true)
    }

    @ViewBuilder
    private var timePicker: some View {
        if entry == .keypad {
            BBTypedTimeField(target: .minutes(value: reminder.minutes, range: { 0...(24 * 60 - 1) }) {
                reminder.minutes = $0
            }, identifier: "sleepreminders.edit.time", label: "form.time".l) { reason = $0 }
            .fixedSize()
        } else {
            wheels
        }
    }

    private var wheels: some View {
        DatePicker("form.time".l,
                   selection: Binding(get: { Self.date(reminder.minutes) },
                                      set: { reminder.minutes = Self.minutes($0) }),
                   in: Self.date(0)...Self.date(24 * 60 - 1),
                   displayedComponents: .hourAndMinute)
            .datePickerStyle(.compact)
            .labelsHidden()
            .fixedSize()
            .tint(BBTheme.Colors.primary)
            .accessibilityIdentifier("sleepreminders.edit.time")
            .sleepWallClock()
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .font(BBTheme.Typography.scaled(13, relativeTo: .footnote, weight: .regular, design: .rounded))
            .foregroundStyle(BBTheme.Colors.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func save() {
        guard TypedTimeEntry.endForSave(), canSave else { return }
        var saved = reminder
        saved.text = SleepRemindersEdit.trimmed(saved.text)
        onSave(saved)
        dismiss()
    }

    /// Minutes after midnight on one fixed GMT day, which no clock change
    /// shifts; the picker counts in GMT too.
    private static func date(_ minutes: Int) -> Date {
        Date(timeIntervalSinceReferenceDate: TimeInterval(minutes * 60))
    }

    private static func minutes(_ date: Date) -> Int {
        Int(date.timeIntervalSinceReferenceDate / 60) % (24 * 60)
    }
}
