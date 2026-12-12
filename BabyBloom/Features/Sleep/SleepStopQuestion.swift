import SwiftData
import SwiftUI

extension View {
    /// Asks about a sleep stopped from its Live Activity or the widget, then
    /// about one the widget started, over any tab, once the app is open and
    /// nothing else is up.
    func sleepStopQuestion() -> some View {
        modifier(SleepStopQuestion())
    }
}

private struct SleepStopQuestionUpKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// The tabs' own question about a sleep is up: it covers every tab.
    var isSleepStopQuestionUp: Bool {
        get { self[SleepStopQuestionUpKey.self] }
        set { self[SleepStopQuestionUpKey.self] = newValue }
    }
}

private struct SleepStopQuestion: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var session: SleepQuestionSession?

    /// Long enough for a launch to put up a sheet of its own.
    private static let firstLook = 0.5
    private static let nextLook = 1.0

    func body(content: Content) -> some View {
        content
            .environment(\.isSleepStopQuestionUp, session != nil)
            .entrySheet(item: $session) {
                BBSleepQuestionSheet(session: $0,
                                     opensLarge: BBSleepQuestionSheet.opensLarge(at: dynamicTypeSize, width: horizontalSizeClass))
            }
            .task(id: scenePhase) {
                guard scenePhase == .active else { return }
                await ask()
            }
    }

    /// Looks again only while a stop or a start waits for a sheet to close,
    /// the stop's own included: a stop and a later start can both wait.
    private func ask() async {
        var delay = Self.firstLook
        while Self.isWaiting {
            try? await Task.sleep(for: .seconds(delay))
            if Task.isCancelled { return }
            if session == nil, !ReviewPromptTrigger.isAnythingPresented {
                // A stale stop is dropped without a sheet; the start is then
                // looked at in the same pass.
                session = .afterLiveActivityStop(in: modelContext) ?? .afterWidgetStart(in: modelContext)
            }
            delay = Self.nextLook
        }
    }

    private static var isWaiting: Bool {
        let settings = SleepPlanDeviceSettings()
        return settings.stopToCheck != nil || settings.startToCheck != nil
    }
}
