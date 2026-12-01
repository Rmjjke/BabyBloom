import Combine
import CoreData
import SwiftData
import SwiftUI

/// What the sleep card and its notice have opened on this Home, and where
/// VoiceOver goes next. Per screen: the reading itself is shared.
@MainActor
@Observable
final class HomeSleepScreen {
    enum Sheet: Identifiable, Equatable {
        case add(SleepEntry.SleepType)
        /// The record a change to night sleep was refused for, with night
        /// already chosen: that is what the parent asked for.
        case makeNight(SleepRecordEdit)

        var id: String {
            switch self {
            case .add(let type): "add-\(type.rawValue)"
            case .makeNight(let record): "night-\(record.id)"
            }
        }
    }

    enum Focus { case title, notice }

    var sheet: Sheet?
    var showsSchedule = false
    /// Nothing is pushed over Home.
    var isShown = false
    /// Where VoiceOver goes after a tap whose button has gone.
    var focus: Focus?
    /// The notice that has come into view. Its id, not a flag: the next one
    /// in its place has not been seen yet.
    private(set) var seenNotice: String?

    /// Kept after the alert has gone, so its title does not blank during the
    /// dismiss animation. `showsProblem` alone says whether it is up.
    private(set) var problem: SleepRecordProblem?
    var showsProblem = false
    private var refused: UUID?

    /// A sheet or an alert is up. The push is not one: it hides Home.
    var isPresenting: Bool { sheet != nil || showsProblem }

    func notice(_ id: String, isInView: Bool) {
        if isInView {
            seenNotice = id
        } else if seenNotice == id {
            seenNotice = nil
        }
    }

    func changeToNight(_ id: UUID, lengthConfirmed: Bool = false, now: Date = AppClock.now,
                       in home: HomeSleepModel) {
        if let found = home.changeToNight(id, lengthConfirmed: lengthConfirmed, now: now) {
            (problem, refused) = (found, id)
            showsProblem = true
        } else {
            focus = .title
        }
    }

    /// "Save" on the length alert.
    func confirmLength(now: Date = AppClock.now, in home: HomeSleepModel) {
        guard let refused else { return }
        changeToNight(refused, lengthConfirmed: true, now: now, in: home)
    }

    /// "Change the Time". A sleep deleted or started again meanwhile has no
    /// times to change.
    func changeTimes(in context: ModelContext) {
        sheet = refused.flatMap { TimerActions.sleep(id: $0, in: context) }
            .flatMap { SleepRecordEdit($0) }
            .map(Sheet.makeNight)
    }
}

/// When a card counts as seen.
enum SeenOnScreen {
    /// All of it, or as much as fills half of the screen: a card taller than
    /// that may never be in view whole.
    static func isSeen(height: CGFloat, visible: CGFloat, viewport: CGFloat) -> Bool {
        guard height > 0, viewport > 0 else { return false }
        // Half a point for rounding.
        return visible + 0.5 >= min(height, viewport / 2)
    }
}

extension View {
    /// The card's and the notice's sheets and alert, for the screen's root.
    func homeSleepPresentations(_ screen: HomeSleepScreen) -> some View {
        modifier(HomeSleepPresentations(screen: screen))
    }

    /// Reads the card again when something may have changed, and pushes the
    /// schedule. Nothing with the day plan off: a reading writes to this
    /// phone's settings.
    @ViewBuilder
    func homeSleepUpdates(_ screen: HomeSleepScreen, isInFront: Bool) -> some View {
        if DayPlanFlag.isOn {
            modifier(HomeSleepUpdates(screen: screen, isInFront: isInFront))
        } else {
            self
        }
    }

    /// Moves the rest of Home with the card and the notice.
    func homeSleepMotion() -> some View {
        modifier(HomeSleepMotion())
    }
}

private struct HomeSleepPresentations: ViewModifier {
    @Bindable var screen: HomeSleepScreen
    @Environment(\.modelContext) private var modelContext

    func body(content: Content) -> some View {
        content
            .entrySheet(item: $screen.sheet) { sheet in
                switch sheet {
                case .add(let type): AddSleepSheet(type: type)
                case .makeNight(let record): AddSleepSheet(editing: record, type: .night)
                }
            }
            .sleepProblemAlert(screen.problem, isPresented: $screen.showsProblem) {
                screen.confirmLength(in: .shared)
            } onChangeTime: { _ in
                screen.changeTimes(in: modelContext)
            }
    }
}

private struct HomeSleepUpdates: ViewModifier {
    @Bindable var screen: HomeSleepScreen
    let isInFront: Bool
    @Environment(\.scenePhase) private var scenePhase

    private var home: HomeSleepModel { .shared }

    // Each on the main queue: a save can be made on another one.
    private static let saves = NotificationCenter.default
        .publisher(for: ModelContext.didSave)
        .map { _ in }
        .receive(on: DispatchQueue.main)
    /// A widget's or a Live Activity's save. The store sends several for one.
    private static let remoteSaves = NotificationCenter.default
        .publisher(for: .NSPersistentStoreRemoteChange)
        .map { _ in }
        .debounce(for: .milliseconds(500), scheduler: DispatchQueue.main)
    /// Midnight, a clock set by hand, a new time zone.
    private static let clockChanges = NotificationCenter.default
        .publisher(for: UIApplication.significantTimeChangeNotification)
        .map { _ in }
        .receive(on: DispatchQueue.main)

    func body(content: Content) -> some View {
        content
            .background {
                TimelineView(.everyMinute) { tick in
                    Color.clear.onChange(of: tick.date) { refreshByItself() }
                }
                .accessibilityHidden(true)
            }
            .onReceive(Self.saves) { home.refresh() }
            .onReceive(Self.remoteSaves) { refreshByItself() }
            .onReceive(Self.clockChanges) { refreshByItself() }
            // Not announced: VoiceOver reads the screen it comes back to.
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { home.refresh() }
            }
            // Also back from a screen whose settings the plan reads.
            .onAppear {
                screen.isShown = true
                home.refresh()
            }
            .onDisappear { screen.isShown = false }
            .navigationDestination(isPresented: $screen.showsSchedule) { SleepScheduleView() }
    }

    private func refreshByItself() {
        guard let title = home.refreshByItself(), isInFront else { return }
        AccessibilityNotification.Announcement(title).post()
    }
}

/// Reads the model itself, so Home's body does not.
private struct HomeSleepMotion: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Shown: Equatable {
        let state: SleepCard.State?
        let notice: String?
    }

    func body(content: Content) -> some View {
        // nil for good with the day plan off.
        let reading = HomeSleepModel.shared.reading
        content.animation(reduceMotion ? nil : .easeInOut(duration: 0.25),
                          value: Shown(state: reading?.now.card.state, notice: reading?.notice?.id))
    }
}
