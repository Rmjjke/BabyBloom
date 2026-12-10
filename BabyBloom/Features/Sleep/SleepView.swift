import SwiftUI
import SwiftData

struct SleepView: View {
    @Query(sort: \SleepEntry.startTime, order: .reverse) private var entries: [SleepEntry]
    @Query(sort: \Baby.createdAt) private var babies: [Baby]
    @Environment(\.modelContext) private var modelContext
    @Environment(\.reviewPrompt) private var reviewPrompt
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var showAddSheet = false
    @State private var historyFilter: HistoryFilter = .day
    @State private var deleter = SleepRecordDeleter()
    @State private var sleepLog = SleepLogModel()
    @State private var editedSleep: SleepRecordEdit?
    @State private var showsPlan = false
    /// False inside a sheet that already has a `NavigationStack`.
    var ownsStack = true
    /// Two things sell from here: the history list's free window and the
    /// weekly chart; nothing else on this screen is gated.
    @Environment(SubscriptionManager.self) private var store
    @State private var paywallSource: AnalyticsEvent.PaywallSource?

    private var baby: Baby? { babies.first }

    /// The Today tiles and the weekly bars; built once per read, so the
    /// chart's seven days share one flag check.
    private var counts: SleepTabCounts {
        SleepTabCounts.current(entries: entries, baby: baby)
    }

    private var activeEntry: SleepEntry? {
        entries.first(where: { $0.isActive })
    }

    /// Not only those that ended in the last two hours: one that began
    /// later or still runs rules out "Continue Timer".
    private var recentSleeps: [SleepPiece] {
        let since = AppClock.now.addingTimeInterval(-SleepDays.lookBack)
        return entries.filter { $0.isActive || $0.startTime >= since }.map { SleepPiece($0) }
    }

    var body: some View {
        stacked
        .entrySheet(isPresented: $showAddSheet) {
            AddSleepSheet()
        }
        .entrySheet(item: $editedSleep) { AddSleepSheet(editing: $0) }
        .sleepDeletionAlerts(deleter, in: modelContext)
        .sleepLogPresentations(sleepLog)
        .onDisappear { deleter.dropLine() }
        .sheet(item: $paywallSource) { source in
            PaywallView(source: source, tracker: source == .weeklyChart ? .sleep : nil)
        }
    }

    /// The tab owns its stack. The quick sheet brings its own, so the plan
    /// pushes inside the sheet's stack rather than a second one nested in it.
    @ViewBuilder private var stacked: some View {
        if ownsStack {
            NavigationStack { screen }
        } else {
            screen
        }
    }

    private var screen: some View {
        ScrollView {
            VStack(spacing: BBTheme.Spacing.lg) {
                BBScreenHeading(title: "tab.sleep".l, horizontalPadding: BBTheme.Spacing.md)

                if DayPlanFlag.isOn {
                    VStack(spacing: BBTheme.Spacing.md) {
                        SleepLogCard(active: activeEntry, recent: recentSleeps, model: sleepLog, deleter: deleter)
                        if baby != nil {
                            DayPlanLinkRow(identifier: "sleep.day_plan") { showsPlan = true }
                                .bbCard()
                        }
                    }
                    .padding(.horizontal, BBTheme.Spacing.md)
                } else if let active = activeEntry {
                    SleepTimerCard(entry: active) {
                        stopSleep(active)
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("timer.card.sleep")
                    .padding(.horizontal, BBTheme.Spacing.md)
                } else {
                    startSleepSection
                        .padding(.horizontal, BBTheme.Spacing.md)
                }

                // Today stats
                todaySection
                    .padding(.horizontal, BBTheme.Spacing.md)

                // Weekly chart
                weeklyChartSection
                    .padding(.horizontal, BBTheme.Spacing.md)

                // History list
                historySection
                    .padding(.horizontal, BBTheme.Spacing.md)
            }
            // Extra bottom clearance so the history period-selector / delete-all
            // button never tucks under the tab bar.
            .padding(.bottom, BBFab.contentInset)
        }
        .background(BBTheme.Colors.background.ignoresSafeArea())
        .overlay(alignment: .bottomTrailing) {
            BBFab { showAddSheet = true }
                .accessibilityIdentifier("sleep.add")
                .padding(.trailing, BBTheme.Spacing.md)
                .padding(.bottom, BBTheme.Spacing.md)
        }
        .bbScreenTitle("tab.sleep".l)
        .navigationDestination(isPresented: $showsPlan) { DayPlanView(from: .sleep) }
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showAddSheet = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(BBTheme.Colors.primary)
                }
                // Icon only: unnamed, VoiceOver reads the symbol in the
                // device's language, not the app's.
                .accessibilityLabel(Text("sheet.add_sleep".l))
            }
        }
    }

    // MARK: - Start Sleep
    private var startSleepSection: some View {
        VStack(spacing: BBTheme.Spacing.md) {
            // One column from xxxLarge: in half a 320-pt row «Дневной» keeps
            // 4.8 pt there (83.2 in 88), under the 8-pt spare.
            let tileColumns = BBTileColumns(large: 2, xLarge: 2, xxLarge: 2, xxxLarge: 1, accessibility: 1)
            if tileColumns.count(at: dynamicTypeSize) == 1 {
                VStack(spacing: BBTheme.Spacing.md) {
                    sleepTypeButton(.nap)
                    sleepTypeButton(.night)
                }
            } else {
                HStack(spacing: BBTheme.Spacing.md) {
                    sleepTypeButton(.nap)
                    sleepTypeButton(.night)
                }
            }
        }
    }

    private func sleepTypeButton(_ type: SleepEntry.SleepType) -> some View {
        Button {
            startSleep(type: type)
        } label: {
            VStack(spacing: BBTheme.Spacing.sm) {
                Image(systemName: type.icon)
                    .font(BBTheme.Typography.scaled(30, relativeTo: .body, weight: .regular, design: .default))
                    .foregroundStyle(BBTheme.Colors.sleep)
                Text(type.displayName.l)
                    .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .semibold, design: .rounded))
                    .foregroundStyle(BBTheme.Colors.textPrimary)
                Text("button.start".l)
                    .font(BBTheme.Typography.scaled(13, relativeTo: .body, weight: .regular, design: .rounded))
                    .foregroundStyle(BBTheme.Colors.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(BBTheme.Spacing.lg)
            .background(BBTheme.Colors.sleep.opacity(0.1))
            .cornerRadius(BBTheme.Radius.lg)
            .overlay(
                RoundedRectangle(cornerRadius: BBTheme.Radius.lg)
                    .stroke(BBTheme.Colors.sleep.opacity(0.4), lineWidth: 1.5)
            )
        }
        .buttonStyle(BBScaleButtonStyle())
    }

    // MARK: - Today
    private var todaySection: some View {
        let counts = counts
        return VStack(alignment: .leading, spacing: BBTheme.Spacing.md) {
            VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
                BBSectionHeader(title: "section.today")
                // Only with the plan: the tiles then count the sleep day, last
                // night included, while the history below goes by start time.
                if DayPlanFlag.isOn {
                    Text("sleep.today_caption".l)
                        .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded))
                        .foregroundStyle(BBTheme.Colors.textSecondary)
                        .multilineTextAlignment(.leading)
                        .wordFitTypesetting()
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("sleep.today.caption")
                }
            }
            BBStatGrid {
                BBStatCard(
                    title: "stat.sleep_episodes",
                    value: "\(counts.episodesToday)",
                    icon: "moon.fill",
                    color: BBTheme.Colors.sleep
                )
                BBStatCard(
                    title: "stat.total",
                    value: DurationText.minutes(Int(counts.totalToday) / 60),
                    icon: "clock.fill",
                    color: BBTheme.Colors.primary
                )
            }
        }
    }

    // MARK: - Weekly Chart
    private var weeklyChartSection: some View {
        let counts = counts
        return WeeklyChartSection(tracker: .sleep, valueFor: counts.hours(on:), onUnlock: { paywallSource = .weeklyChart }) {
            BBWeeklyBarChart(
                valueFor: counts.hours(on:),
                color: BBTheme.Colors.sleep,
                formatValue: { v in v == 0 ? "0" : v.appDecimal(1) },
                voiceOverValue: Self.chartVoiceOverValue(hours:)
            )
        }
    }

    /// A day's bar as VoiceOver reads it: the day's sleep in whole minutes,
    /// floored as the Total tile and the rows floor theirs, so today's bar and
    /// the tile say the same. The hours are rounded back to whole milliseconds
    /// first: 7380 s / 3600 × 60 lands a hair under 123 and floored lost a minute.
    static func chartVoiceOverValue(hours: Double) -> String {
        DurationText.minutes(Int((hours * 3_600_000).rounded()) / 60_000)
    }

    // MARK: - History
    private var historySection: some View {
        BBHistorySection(
            entries: entries,
            filter: $historyFilter,
            dateKeyPath: \.startTime,
            emptyIcon: "moon.fill",
            emptyColor: BBTheme.Colors.sleep,
            emptyTitle: "empty.no_records",
            emptySubtitle: DayPlanFlag.isOn ? "sleeplog.empty_body" : "empty.add_sleep",
            historyCutoff: store.historyCutoff,
            row: { entry in
                if DayPlanFlag.isOn {
                    historyRow(entry)
                        .sleepRecordRow(entry, deleter: deleter) { editedSleep = $0 }
                } else {
                    historyRow(entry)
                }
            },
            onDelete: { deleter.request($0, in: modelContext) },
            onDeleteAll: { deleteAll($0) },
            lockSurface: .sleep,
            onUnlock: { paywallSource = .historyLock },
            deleteMayKeepRow: DayPlanFlag.isOn,
            undo: deleter.undoSlot(in: modelContext)
        )
    }

    private func historyRow(_ entry: SleepEntry) -> some View {
        BBEventRow(
            icon: entry.type.icon,
            iconColor: BBTheme.Colors.sleep,
            title: entry.type.displayName.l,
            subtitle: entry.isActive ? "status.sleeping_now".l : entry.durationFormatted,
            time: entry.startTime.appTimeOfDay,
            trailing: entry.startTime.appDayMonth
        )
    }

    private func startSleep(type: SleepEntry.SleepType) {
        TimerActions.startSleep(type, in: modelContext)
    }

    private func stopSleep(_ entry: SleepEntry) {
        // A finished record, like a manual save; starting a sleep never asks.
        // Only a stop that actually happened asks (the Lock Screen may have won).
        if TimerActions.stop(entryID: entry.id, kind: .sleep, in: modelContext) {
            reviewPrompt.entrySaved(.sleep)
        }
    }

    private func deleteAll(_ items: [SleepEntry]) {
        deleter.dropLine()
        TimerActions.delete(sleeps: items, in: modelContext)
    }
}

// MARK: - Today tiles and weekly bars
/// What the Sleep tab counts. With the day plan on, a day is its sleep day,
/// read as Home's tile reads it: last night whole on this morning, tonight's
/// on tomorrow, so Home, the Total tile and today's bar say the same. Off,
/// every record started that day, as 1.4.0 counted. The History list below
/// stays records by start time either way, like the CSV.
struct SleepTabCounts {
    var entries: [SleepEntry]
    /// Nil with the day plan off or no baby: the 1.4.0 count.
    var rule: SleepJoinRule?
    var now: Date
    var calendar: Calendar = .current

    static func current(entries: [SleepEntry], baby: Baby?, now: Date = AppClock.now,
                        on: Bool = DayPlanFlag.isOn) -> SleepTabCounts {
        SleepTabCounts(entries: entries, rule: on ? baby?.sleepJoinRule : nil, now: now)
    }

    /// Records, not sleeps: a night with one waking is two.
    var episodesToday: Int {
        guard let reading = reading(for: now) else { return started(on: now).count }
        return reading.pieceCount(day: now, calendar: calendar)
    }

    var totalToday: TimeInterval {
        guard let reading = reading(for: now) else { return finishedTotal(on: now) }
        return reading.total(day: now, calendar: calendar)
    }

    /// A bar of the weekly chart; today's is the Total tile in hours.
    func hours(on date: Date) -> Double {
        guard let reading = reading(for: date) else { return finishedTotal(on: date) / 3600 }
        return reading.total(day: date, calendar: calendar) / 3600
    }

    /// Each day takes the pieces from `lookBack` before its midnight on, as
    /// Home's tile does, so a past week of the chart has its first night too.
    private func reading(for day: Date) -> SleepDayReading? {
        guard let rule else { return nil }
        let since = calendar.startOfDay(for: day).addingTimeInterval(-SleepDays.lookBack)
        let kept = entries.filter { $0.startTime >= since }
        return SleepDayReading(pieces: kept.map(SleepPiece.init), rule: rule, now: now)
    }

    private func started(on day: Date) -> [SleepEntry] {
        entries.filter { calendar.isDate($0.startTime, inSameDayAs: day) }
    }

    private func finishedTotal(on day: Date) -> TimeInterval {
        started(on: day).filter { !$0.isActive }.reduce(0) { $0 + $1.duration }
    }
}

// MARK: - Sleep Timer Card
struct SleepTimerCard: View {
    let entry: SleepEntry
    let onStop: () -> Void

    var body: some View {
        VStack(spacing: BBTheme.Spacing.md) {
            BBTimerCardHeader(label: "status.baby_sleeping".l,
                              title: entry.type.displayName.l,
                              startTime: entry.startTime,
                              showsHours: true)

            BBPrimaryButton("button.woke_up".l, icon: "sun.max.fill") {
                onStop()
            }
        }
        .padding(BBTheme.Spacing.lg)
        .background(BBTheme.Colors.sleep.opacity(0.08))
        .cornerRadius(BBTheme.Radius.lg)
        .overlay(
            RoundedRectangle(cornerRadius: BBTheme.Radius.lg)
                .stroke(BBTheme.Colors.sleep.opacity(0.3), lineWidth: 1.5)
        )
    }
}

// MARK: - Add Sleep Sheet
/// Adds a sleep or, with the day plan on, edits a finished one.
struct AddSleepSheet: View {
    @State private var sheetDetent: PresentationDetent = .large
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.reviewPrompt) private var reviewPrompt
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \Baby.createdAt) private var babies: [Baby]
    @Query(filter: #Predicate<SleepEntry> { $0.endTime == nil }) private var runningSleeps: [SleepEntry]
    @State private var selectedType: SleepEntry.SleepType
    @State private var selectedLocation: SleepEntry.SleepLocation?
    /// The form's times with the day plan off; on, they are `times`.
    @State private var startTime = AppClock.now
    @State private var endTime = AppClock.now
    @State private var times: SleepFormTimes
    @State private var stillAsleep = false
    @State private var problem: SleepRecordProblem?
    @State private var showsProblem = false
    /// A second tap on Save would find the sleep the first one has just saved.
    @State private var isSaved = false
    @AccessibilityFocusState private var focusedPicker: SleepTimeFocus?

    private let editedID: UUID?

    /// - Parameter type: the one chosen at first; `nil` is the record's own,
    ///   or a nap for a new sleep.
    init(editing record: SleepRecordEdit? = nil, type: SleepEntry.SleepType? = nil) {
        editedID = record?.id
        _selectedType = State(initialValue: type ?? record?.type ?? .nap)
        // An edited record without a place keeps none unless one is chosen.
        _selectedLocation = State(initialValue: record.map { $0.location } ?? .crib)
        let now = AppClock.now
        _times = State(initialValue: SleepFormTimes(start: record?.start ?? now, end: record?.end ?? now))
    }

    private var title: String { (editedID == nil ? "sheet.add_sleep" : "sleeprecord.edit_title").l }

    /// There is one sleep timer, so none is offered while a sleep runs. The
    /// one this form has just saved does not change it as it closes.
    private var offersStillAsleep: Bool {
        editedID == nil && (runningSleeps.isEmpty || (isSaved && stillAsleep))
    }
    private var savesOpen: Bool { offersStillAsleep && stillAsleep }

    /// End folds and unfolds with the switch.
    private var stillAsleepSwitch: Binding<Bool> {
        Binding(get: { stillAsleep }, set: { on in
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { stillAsleep = on }
        })
    }

    /// Two-word names («Sueño nocturno», «En brazos») can wrap at
    /// accessibility sizes and are centred there. Below them a centred line
    /// sits a fraction of a pixel off the leading one, so the default stays.
    private var wrapAlignment: TextAlignment {
        dynamicTypeSize.isAccessibilitySize ? .center : .leading
    }

    private var locationTiles: some View {
        ForEach(SleepEntry.SleepLocation.allCases, id: \.self) { loc in
            Button { selectedLocation = loc } label: {
                VStack(spacing: 4) {
                    Image(systemName: loc.icon).font(BBTheme.Typography.scaled(20, relativeTo: .body, weight: .regular, design: .default))
                        .foregroundStyle(BBTheme.Colors.primary)
                    Text(loc.displayName.l).font(BBTheme.Typography.scaled(11, relativeTo: .body, weight: .medium, design: .rounded))
                        .multilineTextAlignment(wrapAlignment)
                        .foregroundStyle(selectedLocation == loc ? BBTheme.Colors.primary : BBTheme.Colors.textPrimary)
                }
                .frame(maxWidth: .infinity).padding(.vertical, 12)
                .background(selectedLocation == loc ? BBTheme.Colors.primary.opacity(0.12) : Color.clear).background(BBTheme.Colors.surface)
                .cornerRadius(BBTheme.Radius.md)
                .bbShadow(BBTheme.Shadow.card)
                .bbSelectedBorder(selectedLocation == loc)
            }
            .buttonStyle(BBScaleButtonStyle())
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: BBTheme.Spacing.lg) {
                    BBSheetHeading(title: title)
                    // Type
                    VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
                        Text("form.sleep_type".l)
                            .font(BBTheme.Typography.scaled(16, relativeTo: .body, weight: .semibold, design: .rounded))
                        HStack(spacing: BBTheme.Spacing.md) {
                            ForEach(SleepEntry.SleepType.allCases, id: \.self) { type in
                                Button { selectedType = type } label: {
                                    VStack(spacing: 6) {
                                        Image(systemName: type.icon).font(BBTheme.Typography.scaled(24, relativeTo: .body, weight: .regular, design: .default))
                                            .foregroundStyle(selectedType == type ? BBTheme.Colors.primary : BBTheme.Colors.sleep)
                                        Text(type.displayName.l).font(BBTheme.Typography.scaled(13, relativeTo: .body, weight: .medium, design: .rounded))
                                            .multilineTextAlignment(wrapAlignment)
                                            .foregroundStyle(selectedType == type ? BBTheme.Colors.primary : BBTheme.Colors.textPrimary)
                                    }
                                    .frame(maxWidth: .infinity).padding(.vertical, BBTheme.Spacing.md)
                                    .background(selectedType == type ? BBTheme.Colors.primary.opacity(0.12) : Color.clear).background(BBTheme.Colors.surface)
                                    .cornerRadius(BBTheme.Radius.md)
                                    .bbShadow(BBTheme.Shadow.card)
                                    .bbSelectedBorder(selectedType == type)
                                }
                                .buttonStyle(BBScaleButtonStyle())
                                .accessibilityIdentifier("sleep.type.\(type.rawValue)")
                            }
                        }
                    }

                    // Location
                    VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
                        Text("form.location".l)
                            .font(BBTheme.Typography.scaled(16, relativeTo: .body, weight: .semibold, design: .rounded))
                        // Two columns at accessibility sizes: in a third of a
                        // 320-pt sheet es «Cochecito» breaks at AX2 (91.8 pt in
                        // 90.7). Below them the row stays an HStack: a grid
                        // sets it a third of a point lower.
                        let locationColumns = BBTileColumns(large: 3, xLarge: 3, xxLarge: 3, xxxLarge: 3, accessibility: 2)
                        let locationCount = locationColumns.count(at: dynamicTypeSize)
                        if locationCount == locationColumns.large {
                            HStack(spacing: BBTheme.Spacing.sm) {
                                locationTiles
                            }
                        } else {
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: BBTheme.Spacing.sm),
                                                     count: locationCount),
                                      spacing: BBTheme.Spacing.sm) {
                                locationTiles
                            }
                        }
                    }

                    // Times
                    if DayPlanFlag.isOn {
                        checkedTimes
                    } else {
                        uncheckedTimes
                    }
                }
                .padding(BBTheme.Spacing.md)
            }
            .background(BBTheme.Colors.background.ignoresSafeArea())
            .safeAreaInset(edge: .bottom) {
                BBSheetFooter {
                    BBPrimaryButton("button.save".l, icon: "checkmark") { save() }
                        .accessibilityIdentifier("sleep.save")
                }
            }
            .bbSheetTitle(title)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    BBBarButton(.cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    BBBarButton(.save) { save() }
                }
            }
        }
        .presentationDragIndicator(.visible)
        .presentationDetents([.medium, .large], selection: $sheetDetent)
        .sleepProblemAlert(problem, isPresented: $showsProblem,
                           onSave: { save(lengthConfirmed: true) },
                           onChangeTime: { returnFocus(to: $0) })
    }

    /// 1.4.0's times, with the day plan off.
    @ViewBuilder
    private var uncheckedTimes: some View {
        BBLabeledDateTimePicker("form.start_time".l) { label, components in
            DatePicker(label, selection: $startTime, displayedComponents: components)
                .datePickerStyle(.compact).tint(BBTheme.Colors.primary)
        }
        .sleepFieldBox()
        // `in: startTime...` below limits what the End picker
        // shows, never its binding: without this, End shows
        // Start while the earlier end waits to be saved.
        .onChange(of: startTime) { _, start in
            if endTime < start { endTime = start }
        }

        BBLabeledDateTimePicker("form.end_time".l) { label, components in
            DatePicker(label, selection: $endTime, in: startTime..., displayedComponents: components)
                .datePickerStyle(.compact).tint(BBTheme.Colors.primary)
        }
        .sleepFieldBox()
    }

    /// The times with the day plan on.
    @ViewBuilder
    private var checkedTimes: some View {
        SleepTimeField(field: .start, times: $times, focus: $focusedPicker)
            .onChange(of: times.start.shown) { times.keepEndAfterStart(now: AppClock.now) }

        // End folds away under the switch instead of leaving the tree: a
        // compact date picker made again after the switch is laid out short
        // of its full date, falls back to the numeric one («11/30/26») and
        // keeps it, drawn away from the label's edge.
        VStack(spacing: savesOpen ? 0 : BBTheme.Spacing.lg) {
            if offersStillAsleep {
                SleepStillAsleepField(isOn: stillAsleepSwitch)
                    .sleepFieldBox()
            }
            SleepTimeField(field: .end, times: $times, focus: $focusedPicker)
                // Unclipped, so the box keeps its shadow; folded, it is clear.
                .frame(height: savesOpen ? 0 : nil, alignment: .top)
                .opacity(savesOpen ? 0 : 1)
                // Disabled, not just untappable: a hardware keyboard's focus skips it too.
                .disabled(savesOpen)
                .accessibilityHidden(savesOpen)
        }
    }

    private func returnFocus(to field: SleepRecordField) {
        Task {
            // After the closing alert has given the focus back to Save.
            try? await Task.sleep(for: .seconds(SavedRowCueModel.focusDelay))
            focusedPicker = SleepTimeFocus(field: field, hasClock: true)
        }
    }

    private func save(lengthConfirmed: Bool = false) {
        guard DayPlanFlag.isOn else {
            saveUnchecked()
            return
        }
        guard !isSaved else { return }
        let isOpen = savesOpen
        let resolved = times.resolved(isOpen: isOpen, now: AppClock.now)
        let draft = SleepRecordDraft(id: editedID, start: resolved.start, end: resolved.end, type: selectedType)
        if let found = TimerActions.save(draft, location: selectedLocation,
                                         lengthConfirmed: lengthConfirmed, in: modelContext) {
            problem = found
            showsProblem = true
            return
        }
        isSaved = true
        // A finished new record alone: a started timer counts when it stops,
        // and an edit adds none.
        if editedID == nil && !isOpen { reviewPrompt.entrySaved(.sleep) }
        dismiss()
    }

    /// 1.4.0's save, with the day plan off.
    private func saveUnchecked() {
        let entry = SleepEntry.manual(start: startTime, end: endTime, type: selectedType, location: selectedLocation)
        entry.baby = babies.first
        modelContext.insert(entry)
        try? modelContext.save()
        WidgetRefresh.entriesChanged()
        NotificationManager.shared.onSleepEnded(
            ageMonths: babies.first?.ageInMonths ?? 0,
            // The wake window runs from the end that was stored.
            endedAt: entry.endTime ?? startTime
        )
        reviewPrompt.entrySaved(.sleep)
        dismiss()
    }
}
