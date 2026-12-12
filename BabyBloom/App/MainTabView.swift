import SwiftUI
import SwiftData

struct MainTabView: View {
    @State private var selectedTab: Tab = .dashboard
    /// Set by the app root's `onOpenURL`; taken and cleared here.
    @Binding var pendingDestination: DeepLink.Destination?
    @Query private var babies: [Baby]

    /// In the bar's order; the probe below speaks them in place of the
    /// symbols' system descriptions.
    private static var tabTitles: [String] {
        ["tab.home", "tab.feeding", "tab.sleep", "tab.diapers", "tab.more"].map(\.l)
    }

    var body: some View {
        // The identifiers sit on each tab's CONTENT, not inside .tabItem —
        // SwiftUI drops an identifier set inside that closure. Only the
        // selected tab's content is in the accessibility tree, so e2e flows
        // use these to assert WHICH tab is open without depending on the
        // localized labels ("Feeding" also appears on the Dashboard).
        TabView(selection: $selectedTab) {
            DashboardView(selectedTab: $selectedTab)
                .tabItem {
                    Label("tab.home".l, systemImage: "house.fill")
                }
                .accessibilityIdentifier("tab_home")
                .tag(Tab.dashboard)

            FeedingView()
                .tabItem {
                    Label("tab.feeding".l, systemImage: "heart.fill")
                }
                .accessibilityIdentifier("tab_feeding")
                .tag(Tab.feeding)

            SleepView()
                .tabItem {
                    Label("tab.sleep".l, systemImage: "moon.fill")
                }
                .accessibilityIdentifier("tab_sleep")
                .tag(Tab.sleep)

            DiaperView()
                .tabItem {
                    Label("tab.diapers".l, systemImage: "drop.fill")
                }
                .accessibilityIdentifier("tab_diapers")
                .tag(Tab.diapers)

            MoreView()
                .tabItem {
                    Label("tab.more".l, systemImage: "ellipsis.circle.fill")
                }
                .accessibilityIdentifier("tab_more")
                .tag(Tab.more)
        }
        .tint(BBTheme.Colors.primary)
        .background(TabBarIdentifiers(selection: selectedTab, titles: Self.tabTitles).frame(width: 0, height: 0))
        // Inside the review prompt's host: its sheet is an entry sheet.
        .sleepStopQuestion()
        // Here and not at the app root: onboarding must never see a live
        // trigger, and everything that saves an entry lives under this view.
        .reviewPromptHost()
        // onAppear takes a link that came during the splash, onChange one
        // that comes while the tabs are already up.
        .onAppear(perform: openPendingDestination)
        .onChange(of: pendingDestination) { openPendingDestination() }
        // Tab bar appearance is left to the system: the default translucent
        // bar reads correctly in light/dark and is ready for Liquid Glass. No
        // UITabBarAppearance opaque override.
    }

    private func openPendingDestination() {
        guard let destination = pendingDestination else { return }
        selectedTab = Tab(destination)
        pendingDestination = nil
    }

    enum Tab: String, CaseIterable {
        case dashboard, feeding, sleep, diapers, more

        init(_ destination: DeepLink.Destination) {
            switch destination {
            case .home: self = .dashboard
            case .feeding: self = .feeding
            case .sleep: self = .sleep
            case .diapers: self = .diapers
            }
        }
    }
}

// MARK: - More Tab
struct MoreView: View {
    @Query(sort: \Baby.createdAt) private var babies: [Baby]

    private var baby: Baby? { babies.first }

    var body: some View {
        NavigationStack {
            List {
                BBScreenListHeading(title: "tab.more".l)
                // A section of its own, so the heading stays out of the rows'
                // rounded group.
                Section {
                    // One destination for both the baby's details and the app
                    // settings. The subtitle spells out what moved in here so the
                    // settings do not become undiscoverable.
                    NavigationLink(destination: ProfileView()) {
                        MoreProfileRowLabel(baby: baby)
                            .padding(.vertical, 4)
                    }
                    .accessibilityIdentifier("more.profile")
                    NavigationLink(destination: GrowthView()) {
                        ListTitleRowLabel(title: "nav.growth".l,
                                          systemImage: "chart.line.uptrend.xyaxis",
                                          iconColor: BBTheme.Colors.growth)
                    }
                    .accessibilityIdentifier("more.growth")
                    // Right after Growth: the report reads growth first.
                    NavigationLink(destination: DoctorReportView()) {
                        ListTitleRowLabel(title: "report.title".l,
                                          systemImage: "stethoscope",
                                          iconColor: BBTheme.Colors.primary)
                    }
                    .accessibilityHint("report.a11y_hint".l)
                    .accessibilityIdentifier("more.doctor_report")
                    NavigationLink(destination: RecentActivityView()) {
                        ListTitleRowLabel(title: "nav.recent_activity".l,
                                          systemImage: "clock.arrow.circlepath",
                                          iconColor: BBTheme.Colors.primary)
                    }
                    .accessibilityIdentifier("more.recent_activity")
                    NavigationLink(destination: EventsView()) {
                        ListTitleRowLabel(title: "nav.events".l,
                                          systemImage: "star.fill",
                                          iconColor: BBTheme.Colors.events)
                    }
                    .accessibilityIdentifier("more.events")
                    NavigationLink(destination: MedicationsListView()) {
                        ListTitleRowLabel(title: "medication.title".l,
                                          systemImage: "pills.fill",
                                          iconColor: BBTheme.Colors.primary)
                    }
                    .accessibilityHint("medication.a11y_hint".l)
                    .accessibilityIdentifier("more.medications")
                }
            }
            .bbReadableList()
            .bbScreenTitle("tab.more".l)
        }
    }
}

/// More's first row: the baby's avatar beside the name and the settings
/// subtitle while their widest word fits the column the avatar leaves, else
/// the avatar on a line of its own above them, where the texts take the row's
/// whole width; the system chevron stays trailing either way. Beside the
/// 44-pt avatar on a 320-pt screen at AX2 the column split «Алекса|ндра», and
/// in Bold Text «уведомления,» and «notificaciones,» as well. The List draws a
/// NavigationLink's chevron out of the label's reach (Settings' baby row draws
/// its own and lifts it to the avatar's line); stacked, the texts still keep
/// about 220 pt beside it there, more than any of their words take.
private struct MoreProfileRowLabel: View {
    let baby: Baby?

    var body: some View {
        let name = baby?.name ?? "nav.profile".l
        let subtitle = "profile.settings_subtitle".l
        ViewThatFits(in: .horizontal) {
            HStack(spacing: BBTheme.Spacing.sm) {
                avatar
                WidestWordIdeal {
                    // The same texts one word a line: their ideal width is the
                    // narrowest the drawn texts keep every word whole at.
                    texts(name: name.oneWordALine, subtitle: subtitle.oneWordALine)
                        .hidden()
                        .accessibilityHidden(true)
                    texts(name: name, subtitle: subtitle)
                }
            }
            VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
                avatar
                texts(name: name, subtitle: subtitle)
            }
        }
    }

    private var avatar: some View {
        BabyAvatarView(photoData: baby?.photoData, gender: baby?.gender, size: 44)
    }

    private func texts(name: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name)
                .font(BBTheme.Typography.scaled(17, relativeTo: .body, weight: .semibold, design: .rounded))
                .foregroundStyle(BBTheme.Colors.textPrimary)
            Text(subtitle)
                .font(BBTheme.Typography.scaled(13, relativeTo: .caption1, weight: .regular, design: .rounded))
                .foregroundStyle(BBTheme.Colors.textSecondary)
        }
    }
}

// MARK: - Profile View
// The baby's details and the app settings on one screen (they used to be two
// separate entries in the More tab).
struct ProfileView: View {
    @AppStorage("appLanguage") private var appLanguage = LocalizationManager.deviceDefault
    @AppStorage("appAppearance") private var appAppearance = AppAppearance.system.rawValue
    @AppStorage(AgeFormat.key) private var ageFormat = AgeFormat.automatic
    @AppStorage(TimeEntry.key) private var timeEntry = TimeEntry.wheels
    /// Read-only here: the toggle writes through `Analytics.setEnabled`, which
    /// also tells the SDK. Same key, same default ON.
    @AppStorage(Analytics.enabledKey) private var analyticsEnabled = true
    /// The user's choice only. iOS can veto it (`systemEnabled`), and that veto
    /// is shown, never written into this key.
    @AppStorage(LiveActivitySettings.enabledKey) private var liveActivityEnabled = true
    /// Mutes the Monday notification only; the Dashboard card stays.
    @AppStorage(WeeklyNotificationPlan.enabledKey) private var weeklyNotificationEnabled = true
    @State private var liveActivity = LiveActivitySync.shared
    @Environment(SubscriptionManager.self) private var store
    @Query(sort: \Baby.createdAt) private var babies: [Baby]
    @State private var showPaywall = false
    @State private var showProfileEdit = false

    private var baby: Baby? { babies.first }

    var body: some View {
        List {
            BBScreenListHeading(title: "nav.profile".l)

            // ── Baby ──────────────────────────────────────────────────
            if let baby {
                Section {
                    Button {
                        showProfileEdit = true
                    } label: {
                        SettingsBabyRowLabel(baby: baby)
                            .padding(.vertical, 6)
                    }
                    NavigationLink(destination: SleepScheduleView()) {
                        Label("schedule.title".l, systemImage: "bed.double.fill")
                            .foregroundStyle(BBTheme.Colors.textPrimary)
                    }
                    .accessibilityIdentifier("settings.sleep_schedule")
                }
            }
            // ── Language ──────────────────────────────────────────────
            // A pushed list rather than a segmented control: the segments only
            // fit two languages, and the shipped set grows. The row reads
            // "Language  ›  Español" like the system Settings app; every option
            // is written in its own language (SupportedLanguage.endonym), the
            // current one on top. Only languages whose file ships are listed.
            Section {
                // Update the localization dictionary BEFORE @AppStorage
                // triggers the view-tree rebuild — otherwise views rebuilt
                // by .id(appLanguage) (incl. UIKit-cached tab bar items)
                // read `.l` from the previous language's dictionary.
                Picker(selection: Binding(
                    get: { LocalizationManager.effective(appLanguage).rawValue },
                    set: { newValue in
                        LocalizationManager.shared.setLanguage(newValue)
                        appLanguage = newValue
                    }
                )) {
                    ForEach(SupportedLanguage.pickerOrder(current: LocalizationManager.effective(appLanguage),
                                                          available: SupportedLanguage.available)) { language in
                        Text(language.endonym).tag(language.rawValue)
                            .accessibilityIdentifier("settings.language.\(language.rawValue)")
                    }
                } label: {
                    Label("settings.language".l, systemImage: "globe")
                }
                .pickerStyle(.navigationLink)
                .accessibilityIdentifier("settings.language")
            }

            // ── Appearance ────────────────────────────────────────────
            // Full-width segmented control: three localized labels do not fit
            // next to an inline row label.
            Section("settings.appearance".l) {
                Picker("settings.appearance".l, selection: $appAppearance) {
                    ForEach(AppAppearance.allCases) { option in
                        Label(option.labelKey.l, systemImage: option.symbolName)
                            .tag(option.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("settings.appearance")
                // 1.6's settings: with its flag off the section is 1.5.0's.
                if TimeEntry.isOffered {
                    // Shaped as the Age row below, each choice with the line
                    // that says what it does.
                    NavigationLink {
                        SettingsChoiceList(title: "settings.time_entry".l, choices: TimeEntry.allCases,
                                           selection: $timeEntry, identifier: "settings.time_entry") { entry in
                            SettingsChoiceLabel(title: entry.titleKey.l, line: entry.lineKey.l)
                        }
                    } label: {
                        SettingsChoiceRowLabel(title: "settings.time_entry".l, systemImage: "clock",
                                               value: timeEntry.titleKey.l)
                    }
                    .accessibilityIdentifier("settings.time_entry")
                }
                if AgeFormat.isOffered {
                    // Shaped as the Language row. Not a Picker: its row repeats
                    // the whole choice, and each choice has a second line, the
                    // baby's own age in it (a sample before a baby exists).
                    NavigationLink {
                        SettingsChoiceList(title: "settings.age_format".l, choices: AgeFormat.allCases,
                                           selection: $ageFormat, identifier: "settings.age_format") { format in
                            SettingsChoiceLabel(title: format.titleKey.l,
                                                line: baby?.ageDescription(format) ?? format.sample)
                        }
                    } label: {
                        SettingsChoiceRowLabel(title: "settings.age_format".l, systemImage: "calendar",
                                               value: ageFormat.titleKey.l)
                    }
                    .accessibilityIdentifier("settings.age_format")
                }
            }

            Section("settings.notifications".l) {
                if baby != nil {
                    NavigationLink(destination: SleepRemindersView()) {
                        Label("sleepreminders.title".l, systemImage: "moon.zzz.fill")
                            .foregroundStyle(BBTheme.Colors.textPrimary)
                    }
                    .accessibilityIdentifier("settings.sleep_reminders")
                }
                // Beside the app's own reminders its name says where it leads.
                Button {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Label("settings.notifications_ios".l, systemImage: "bell.fill")
                        .foregroundStyle(BBTheme.Colors.textPrimary)
                }
                .accessibilityIdentifier("settings.reminders")
                SettingsSwitchRow(title: "settings.notify_weekly".l,
                                  hint: "settings.notify_weekly_hint".l,
                                  systemImage: "calendar",
                                  isOn: Binding(
                                      get: { weeklyNotificationEnabled },
                                      set: { isOn in
                                          weeklyNotificationEnabled = isOn
                                          NotificationManager.shared.rescheduleWeeklySummary()
                                      }))
                .tint(BBTheme.Colors.primary)
                .accessibilityIdentifier("settings.notify_weekly")
                // No Live Activities on iPad: no switch rather than a dead one.
                if UIDevice.current.userInterfaceIdiom != .pad {
                    SettingsSwitchRow(title: "settings.live_activity".l,
                                      hint: liveActivity.systemEnabled
                                          ? "settings.live_activity_hint".l
                                          : "settings.live_activity_off_in_ios".l,
                                      systemImage: "lock.rectangle.stack.fill",
                                      isOn: Binding(
                                          get: { liveActivityEnabled && liveActivity.systemEnabled },
                                          set: { isOn in
                                              liveActivityEnabled = isOn
                                              liveActivity.switchChanged()
                                          }))
                    .disabled(!liveActivity.systemEnabled)
                    .accessibilityIdentifier("settings.live_activity")
                }
            }

            Section("settings.data".l) {
                SettingsExportRow(isPremium: store.isPremium) { showPaywall = true }
                SettingsSwitchRow(title: "settings.analytics".l,
                                  hint: "settings.analytics_hint".l,
                                  systemImage: "chart.bar.xaxis",
                                  isOn: Binding(get: { analyticsEnabled },
                                                set: { Analytics.shared.setEnabled($0) }))
                .tint(BBTheme.Colors.primary)
            }

            Section("settings.app_section".l) {
                NavigationLink(destination: AboutView()) {
                    Label("settings.about".l, systemImage: "info.circle.fill")
                        .foregroundStyle(BBTheme.Colors.textPrimary)
                }
                .accessibilityIdentifier("settings.about")

                Button {
                    showPaywall = true
                } label: {
                    HStack {
                        // A Label needs an SF Symbol, so BrandMark cannot serve
                        // here; crown carries the premium reading the retired
                        // wreath glyph used to. At the accessibility sizes the
                        // badge goes under the title; the chevron stays trailing.
                        Label {
                            BBValueRow(underSpacing: 2) {
                                Text("settings.premium".l)
                            } value: {
                                if store.isPremium {
                                    Text("premium.active_badge".l)
                                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                                        .foregroundStyle(BBTheme.Colors.onPrimary)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 3)
                                        .background(BBTheme.Colors.primary)
                                        .cornerRadius(BBTheme.Radius.pill)
                                }
                            }
                        } icon: {
                            Image(systemName: "crown.fill")
                        }
                        .foregroundStyle(BBTheme.Colors.primary)
                        Image(systemName: "chevron.forward")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(BBTheme.Colors.textSecondary.opacity(0.4))
                            .accessibilityHidden(true)
                    }
                }
                .accessibilityIdentifier("settings.premium")
            }
        }
        .bbReadableList()
        .bbScreenTitle("nav.profile".l)
        .task { await store.refreshEntitlements() }
        .onChange(of: timeEntry) { _, entry in DayPlanUsage.record(.timeEntryChosen(.init(entry))) }
        .onChange(of: ageFormat) { _, format in DayPlanUsage.record(.ageFormatChosen(.init(format))) }
        .sheet(isPresented: $showPaywall) {
            PaywallView(source: .settings)
        }
        .sheet(isPresented: $showProfileEdit) {
            if let baby {
                BabyProfileEditSheet(baby: baby)
            }
        }
    }
}


/// Settings' Export row: the screen for Premium, the paywall for free, under
/// one identifier in both states so a flow finds it either way.
struct SettingsExportRow: View {
    let isPremium: Bool
    let showPaywall: () -> Void

    var body: some View {
        if isPremium {
            NavigationLink(destination: ExportView()) {
                Label("settings.export".l, systemImage: "arrow.up.doc.fill")
                    .foregroundStyle(BBTheme.Colors.textPrimary)
            }
            .accessibilityIdentifier("settings.export")
        } else {
            // The gate visible before the tap: a free tap lands on the paywall.
            Button(action: showPaywall) {
                HStack {
                    Label("settings.export".l, systemImage: "arrow.up.doc.fill")
                        .foregroundStyle(BBTheme.Colors.textPrimary)
                    Spacer()
                    LockBadge()
                }
            }
            .bbLockedAccessibility(true)
            .accessibilityIdentifier("settings.export")
        }
    }
}

// SwiftUI drops an identifier set inside .tabItem, so a UIKit probe sets it.
// The iOS 17/18 bar copies the bar item's identifier to its button. The iOS 26
// bar builds its buttons before any probe runs and never reads the item again,
// so the probe also sets it on the button views (both layers, the plain one and
// the selected one). Order matches the TabView above. Every pass is idempotent.
private struct TabBarIdentifiers: UIViewControllerRepresentable {
    private static let ids = ["tabbar.home", "tabbar.feeding", "tabbar.sleep", "tabbar.diapers", "tabbar.more"]
    /// Unused in the probe itself: an input that changes on every tab switch is
    /// what makes SwiftUI call `updateUIViewController`. A probe with no input
    /// compares equal to itself and is skipped on a tab switch.
    let selection: MainTabView.Tab
    /// The app's own words for the tabs: a bar button left to itself reads its
    /// symbol's description in the device's language («love» for a heart).
    let titles: [String]

    final class Probe: UIViewController {
        var titles: [String] = []

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            applyWhenTheBarIsUp(attempts: 20)
        }
        override func viewDidLayoutSubviews() {
            super.viewDidLayoutSubviews()
            apply()
        }

        // Inserted by the splash's or onboarding's animated swap, the probe can
        // appear before the tab bar controller joins the window, and a zero-size
        // view gets no later layout pass: look again for up to two seconds.
        func applyWhenTheBarIsUp(attempts: Int) {
            guard !apply(), attempts > 0 else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
                self?.applyWhenTheBarIsUp(attempts: attempts - 1)
            }
        }

        private static func tabBarController(in controller: UIViewController) -> UITabBarController? {
            if let tab = controller as? UITabBarController { return tab }
            for child in controller.children {
                if let found = tabBarController(in: child) { return found }
            }
            return controller.presentedViewController.flatMap { tabBarController(in: $0) }
        }

        @discardableResult
        private func apply() -> Bool {
            guard let root = view.window?.rootViewController,
                  let controller = Self.tabBarController(in: root) else { return false }
            // The tab's own screen is skipped: the bar is never inside it.
            let floating = labelFloatingItems(in: controller.view, skipping: controller.selectedViewController?.view)
            let bar = controller.tabBar
            guard let items = bar.items, !items.isEmpty else { return floating }
            for (index, (item, id)) in zip(items, TabBarIdentifiers.ids).enumerated() {
                if item.accessibilityIdentifier != id { item.accessibilityIdentifier = id }
                if let title = titles[safe: index], item.accessibilityLabel != title {
                    item.accessibilityLabel = title
                }
            }
            // The button class is private: matched by name, so a renamed class
            // costs the ids, never a crash. Each layer is one row, in item order
            // read in the bar's layout direction.
            let rightToLeft = bar.effectiveUserInterfaceLayoutDirection == .rightToLeft
            for row in Self.buttonRows(in: bar).values {
                let ordered = row.sorted { rightToLeft ? $0.frame.minX > $1.frame.minX : $0.frame.minX < $1.frame.minX }
                for (index, (button, id)) in zip(ordered, TabBarIdentifiers.ids).enumerated() {
                    if button.accessibilityIdentifier != id { button.accessibilityIdentifier = id }
                    if let title = titles[safe: index], button.accessibilityLabel != title {
                        button.accessibilityLabel = title
                    }
                }
            }
            return true
        }

        /// The iPad's floating bar (iOS 18 on) does not draw the `UITabBar`'s
        /// buttons: each tab is a cell of a collection view, which reads the
        /// tab's symbol name as its identifier. The cell's index is the tab's.
        private func labelFloatingItems(in view: UIView, skipping skipped: UIView?) -> Bool {
            guard view !== skipped else { return false }
            if let collection = view as? UICollectionView,
               String(describing: type(of: collection)).contains("FloatingTabBar") {
                // The tabs are the section with one item per tab (the sidebar
                // button, when shown, sits in a section of its own).
                let sections = 0..<collection.numberOfSections
                guard let tabs = sections.last(where: {
                    collection.numberOfItems(inSection: $0) == TabBarIdentifiers.ids.count
                }) else { return false }
                var labeled = false
                for cell in collection.visibleCells {
                    guard let path = collection.indexPath(for: cell), path.section == tabs else { continue }
                    Self.label(cell, TabBarIdentifiers.ids[path.item], title: titles[safe: path.item])
                    labeled = true
                }
                return labeled
            }
            return view.subviews.reduce(false) { labelFloatingItems(in: $1, skipping: skipped) || $0 }
        }

        /// The cell and the item view nested in it are elements of their own.
        private static func label(_ view: UIView, _ id: String, title: String?) {
            if view.isAccessibilityElement {
                if view.accessibilityIdentifier != id { view.accessibilityIdentifier = id }
                if let title, view.accessibilityLabel != title { view.accessibilityLabel = title }
            }
            view.subviews.forEach { label($0, id, title: title) }
        }

        private static func buttonRows(in bar: UITabBar) -> [ObjectIdentifier: [UIView]] {
            var rows: [ObjectIdentifier: [UIView]] = [:]
            func collect(_ view: UIView) {
                let name = String(describing: type(of: view))
                if name.hasSuffix("TabButton") || name.hasSuffix("TabBarButton"), let parent = view.superview {
                    rows[ObjectIdentifier(parent), default: []].append(view)
                }
                view.subviews.forEach(collect)
            }
            collect(bar)
            return rows
        }
    }

    func makeUIViewController(context: Context) -> Probe {
        let probe = Probe()
        probe.titles = titles
        return probe
    }
    // A tab switch rebuilds the selected layer's buttons while the selection
    // animates, so one pass right after the switch can label buttons that are
    // about to go: label again at points across the transition.
    func updateUIViewController(_ controller: Probe, context: Context) {
        controller.titles = titles
        for delay in [0.0, 0.15, 0.35, 0.7] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                controller.applyWhenTheBarIsUp(attempts: 5)
            }
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}
