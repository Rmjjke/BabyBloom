import SwiftData
import SwiftUI

extension View {
    /// Asks about a sleep stopped from its Live Activity, over any tab, once
    /// the app is open and nothing else is up. Nothing with the day plan off:
    /// no stop is kept then.
    @ViewBuilder
    func sleepStopQuestion() -> some View {
        if DayPlanFlag.isOn {
            modifier(SleepStopQuestion())
        } else {
            self
        }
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

    /// Looks again only while a stop waits for a sheet to close.
    private func ask() async {
        var delay = Self.firstLook
        while SleepPlanDeviceSettings().stopToCheck != nil {
            try? await Task.sleep(for: .seconds(delay))
            if Task.isCancelled { return }
            if !ReviewPromptTrigger.isAnythingPresented {
                session = .afterLiveActivityStop(in: modelContext)
                return
            }
            delay = Self.nextLook
        }
    }
}
