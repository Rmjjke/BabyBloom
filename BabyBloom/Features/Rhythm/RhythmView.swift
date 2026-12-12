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
        static let built: [Part] = [.days]

        var word: String { identifier.l }
        var identifier: String { "rhythm.part.\(rawValue)" }
    }

    @Environment(\.modelContext) private var context
    @Environment(SubscriptionManager.self) private var store
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Baby.createdAt) private var babies: [Baby]
    /// It opens on Days every time: the part chosen is not stored.
    @State private var part: Part = .days
    /// nil until the first read, so the empty card never flashes.
    @State private var reading: SleepDayFeed.Reading?
    @State private var showsPaywall = false

    /// A save from the widget or a Live Activity. The store can send several
    /// for one, and on any queue.
    private static let remoteSaves = NotificationCenter.default
        .publisher(for: .NSPersistentStoreRemoteChange)
        .map { _ in }
        .debounce(for: .milliseconds(500), scheduler: DispatchQueue.main)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: BBTheme.Spacing.lg) {
                BBScreenHeading(title: "rhythm.title".l, topPadding: 0)
                if Part.built.count > 1 {
                    BBPartPicker(parts: Part.built, selected: $part)
                }
                if let reading {
                    switch part {
                    case .days: RhythmDaysView(reading: reading) { showsPaywall = true }
                    case .trends, .dayRhythm: EmptyView()
                    }
                }
            }
            .padding(.horizontal, BBTheme.Spacing.md)
            .padding(.top, BBTheme.Spacing.md)
            .padding(.bottom, BBTheme.Spacing.xl)
            .bbReadableColumn()
        }
        .background(BBTheme.Colors.background.ignoresSafeArea())
        .accessibilityIdentifier("rhythm.screen")
        .bbScreenTitle("rhythm.title".l)
        .onAppear(perform: refresh)
        .onReceive(ModelSaves.publisher) { refresh() }
        .onReceive(Self.remoteSaves) { refresh() }
        // Midnight, a time-zone change: a new today, the window one date on.
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            refresh()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { refresh() }
        }
        // The 15 dates of an unknown entitlement widen, or lock, once the store answers.
        .onChange(of: store.rhythmPremium) { refresh() }
        .sheet(isPresented: $showsPaywall) { PaywallView(source: .historyLock) }
    }

    private func refresh() {
        guard let baby = babies.first else {
            reading = SleepDayFeed.Reading(rows: [], footer: nil)
            return
        }
        reading = SleepDayFeed.read(in: context, baby: baby, access: .init(rhythmPremium: store.rhythmPremium),
                                    now: AppClock.now, calendar: .current)
    }
}
