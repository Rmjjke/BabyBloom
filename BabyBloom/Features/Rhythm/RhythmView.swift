import Combine
import SwiftData
import SwiftUI

/// The Rhythm screen, pushed from the Sleep tab: the sleep history in its
/// parts. The picker draws once two parts are built; until then the screen
/// is Days alone, never an empty part.
struct RhythmView: View {
    enum Part: String, BBPickerPart, CaseIterable {
        case days
        case trends
        case dayRhythm = "day_rhythm"

        /// The parts built, in the picker's order.
        static let built: [Part] = [.days, .trends, .dayRhythm]

        var word: String { identifier.l }
        var identifier: String { "rhythm.part.\(rawValue)" }
    }

    @Environment(\.modelContext) private var context
    @Environment(SubscriptionManager.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \Baby.createdAt) private var babies: [Baby]
    /// It opens on Days every time: the part chosen is not stored.
    @State private var part: Part = .days
    /// nil until the first read, so the empty card never flashes.
    @State private var reading: SleepDayFeed.Reading?
    /// The dates the trends read, for a Premium parent only; nil until read.
    @State private var trendsHistory: [DayRhythm.Day]?
    /// Day Rhythm's reading, for a Premium parent only; nil until read.
    @State private var dayRhythm: DayRhythmContent.Snapshot?
    @State private var paywall: AnalyticsEvent.PaywallSource?

    /// A save from the widget or a Live Activity. The store can send several
    /// for one, and on any queue.
    private static let remoteSaves = NotificationCenter.default
        .publisher(for: .NSPersistentStoreRemoteChange)
        .map { _ in }
        .debounce(for: .milliseconds(500), scheduler: DispatchQueue.main)

    private static let top = "rhythm.top"

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                VStack(alignment: .leading, spacing: BBTheme.Spacing.lg) {
                    BBScreenHeading(title: "rhythm.title".l, topPadding: 0)
                        .id(Self.top)
                    if Part.built.count > 1 {
                        BBPartPicker(parts: Part.built, selected: $part)
                    }
                    content
                        .id(part)
                        .transition(.opacity)
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: part)
                .padding(.horizontal, BBTheme.Spacing.md)
                .padding(.top, BBTheme.Spacing.md)
                .padding(.bottom, BBTheme.Spacing.xl)
                .bbReadableColumn()
            }
            .onChange(of: part) { _, part in
                scroll.scrollTo(Self.top, anchor: .top)
                if part == .trends { refreshTrends() }
                if part == .dayRhythm { refreshDayRhythm() }
            }
        }
        .background(BBTheme.Colors.background.ignoresSafeArea())
        .accessibilityIdentifier("rhythm.screen")
        .bbScreenTitle("rhythm.title".l)
        .onAppear(perform: refresh)
        .onChange(of: part, initial: true) { _, part in DayPlanUsage.record(.rhythmPartOpened(.init(part))) }
        .onReceive(ModelSaves.publisher) { refresh() }
        .onReceive(Self.remoteSaves) { refresh() }
        // Midnight, a time-zone change: a new today, the window one date on.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            refresh()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refresh() }
        }
        // The 15 dates of an unknown entitlement widen, or lock, once the store
        // answers; a purchase brings the trends in.
        .onChange(of: store.rhythmPremium) { refresh() }
        .sheet(item: $paywall) { PaywallView(source: $0) }
    }

    @ViewBuilder
    private var content: some View {
        if let reading {
            switch part {
            case .days:
                RhythmDaysView(reading: reading) { paywall = .historyLock }
            case .trends:
                let baby = babies.first?.sleepTerms
                RhythmTrendsView(premium: store.rhythmPremium, history: trendsHistory,
                                 month: { baby?.month(on: $0) ?? 0 }) { unlock(.trends) }
            case .dayRhythm:
                RhythmDayRhythmView(premium: store.rhythmPremium, snapshot: dayRhythm) { unlock(.dayRhythm) }
            }
        }
    }

    private func unlock(_ entry: AnalyticsEvent.LockedEntry) {
        Analytics.shared.track(.lockedCardTapped(entry))
        paywall = .lockedCard
    }

    private func refresh() {
        guard let baby = babies.first else {
            reading = SleepDayFeed.Reading(rows: [], footer: nil)
            trendsHistory = []
            dayRhythm = DayRhythmContent.empty(now: AppClock.now, calendar: .current)
            return
        }
        reading = SleepDayFeed.read(in: context, baby: baby, access: .init(rhythmPremium: store.rhythmPremium),
                                    now: AppClock.now, calendar: .current)
        if part == .trends { refreshTrends() }
        if part == .dayRhythm { refreshDayRhythm() }
    }

    /// The trends read a year of history: only when they show, and never for
    /// a parent who would see the locked card.
    private func refreshTrends() {
        guard store.rhythmPremium == true else {
            trendsHistory = nil
            return
        }
        guard let baby = babies.first else {
            trendsHistory = []
            return
        }
        trendsHistory = SleepTrends.history(in: context, baby: baby, now: AppClock.now, calendar: .current)
    }

    /// Day Rhythm reads its whole reach once: only when it shows, and never
    /// for a parent who would see the locked card.
    private func refreshDayRhythm() {
        guard store.rhythmPremium == true else {
            dayRhythm = nil
            return
        }
        guard let baby = babies.first else {
            dayRhythm = DayRhythmContent.empty(now: AppClock.now, calendar: .current)
            return
        }
        dayRhythm = DayRhythmContent.read(in: context, baby: baby, now: AppClock.now, calendar: .current)
    }
}
