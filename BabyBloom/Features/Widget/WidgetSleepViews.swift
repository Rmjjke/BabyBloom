import WidgetKit
import SwiftUI

// MARK: - Sleep control

/// What the sleep capsule does. Both states are actions and are drawn alike;
/// the words carry the state. Before onboarding it looks awake but only
/// opens the app, as the feeding capsule does.
enum WidgetSleepState: Equatable {
    case fellAsleep
    case wokeUp(UUID)
    case openApp

    static func of(_ entry: BabyBloomEntry) -> WidgetSleepState {
        guard entry.hasBaby else { return .openApp }
        return entry.runningSleepID.map(WidgetSleepState.wokeUp) ?? .fellAsleep
    }

    var glyph: String {
        if case .wokeUp = self { return "sun.max.fill" }
        return "moon.fill"
    }

    /// The app's own words for the two moments.
    var wordsKey: String {
        if case .wokeUp = self { return "button.woke_up" }
        return "sleeplog.fell_asleep"
    }

    /// In the baby's form, as the app's button reads.
    func words(girl: Bool?) -> String { L.gendered(wordsKey, girl: girl) }
}

/// "Fell Asleep" / "Woke Up", in the feeding capsule's shape. The tap runs
/// in the app's process and never opens the app.
struct WidgetSleepControl: View {
    let entry: BabyBloomEntry
    /// False on the onboarding showcase: the same look, nothing to tap.
    var isInteractive = true
    /// False on the small family: WidgetKit ignores a `Link` there, and the
    /// widget's own `widgetURL` already opens Sleep.
    var linksToSleep = true

    var body: some View {
        let state = WidgetSleepState.of(entry)
        switch state {
        case .fellAsleep where isInteractive:
            Button(intent: StartSleepIntent()) { capsule(state) }
                .buttonStyle(.plain)
        case .wokeUp(let id) where isInteractive:
            Button(intent: StopSleepIntent(sleepID: id)) { capsule(state) }
                .buttonStyle(.plain)
        case .openApp where isInteractive && linksToSleep:
            Link(destination: DeepLink.url(.sleep)) { capsule(state) }
        default:
            capsule(state)
        }
    }

    /// ViewThatFits measures unscaled text, so the steps are explicit: the
    /// glyph and the words at 14, then at 12, then the words alone, which
    /// may scale down. Never a shorter word: the words are the state.
    private func capsule(_ state: WidgetSleepState) -> some View {
        let words = state.words(girl: entry.girl)
        return ViewThatFits(in: .horizontal) {
            WidgetCapsule(fontSize: 14) {
                Image(systemName: state.glyph)
                    .accessibilityHidden(true)
                Text(words)
            }
            WidgetCapsule(fontSize: 12) {
                Image(systemName: state.glyph)
                    .accessibilityHidden(true)
                Text(words)
            }
            WidgetCapsule(fontSize: 12) { Text(words) }
        }
        .foregroundStyle(Color("BBPrimary"))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(words)
        .accessibilityIdentifier("widget.sleep_control")
        // The system dims it while the tap runs, until the widget reloads.
        .invalidatableContent()
    }
}

/// Why the last sleep tap saved nothing, for about two minutes after it.
/// Two lines at most, never cut: a language whose line does not fit at 0.8
/// is a copy question, and the fit test says which.
struct WidgetRefusalLine: View {
    let reason: WidgetRefusal.Reason
    /// The fit test measures the line at its smallest scale with no limit.
    var fontSize: CGFloat = 12
    var lineLimit: Int? = 2

    static func key(_ reason: WidgetRefusal.Reason) -> String { "widget.refusal.\(reason.rawValue)" }

    var body: some View {
        Text(Self.key(reason).l)
            .font(.system(size: fontSize, weight: .semibold, design: .rounded))
            .foregroundStyle(.white)
            .lineLimit(lineLimit)
            // Both lines start at the column's edge; a link's label centres them.
            .multilineTextAlignment(.leading)
            .minimumScaleFactor(0.8)
            .accessibilityIdentifier("widget.refusal")
            // It explains the capsule's state, so it is read first.
            .accessibilitySortPriority(1)
    }
}

// MARK: - Small "Sleep" widget

struct BabyBloomSleepWidgetView: View {
    let entry: BabyBloomEntry

    /// The kind's gallery sizes: none while the release is off, so it cannot
    /// be placed. The value is fixed per build, so the gallery never changes
    /// under a placed widget.
    static var supportedFamilies: [WidgetFamily] {
        ReleaseFlag.rhythm.isOn ? [.systemSmall] : []
    }

    var body: some View {
        if entry.rhythmOn {
            sleepBody
        } else {
            // Only a flag flipped on a simulator can leave this kind placed
            // with the release off; it then never offers a sleep button.
            BabyBloomSmallWidgetView(entry: entry)
        }
    }

    private var sleepBody: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let refusal = entry.refusal {
                WidgetRefusalLine(reason: refusal)
            } else {
                headline
            }
            hero
            Spacer(minLength: 0)
            WidgetSleepControl(entry: entry, linksToSleep: false)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(DeepLink.url(.sleep))
        .appLanguageEnvironment(LocalizationManager.shared.language)
    }

    /// The running sleep's start, else the last end; nil before any sleep.
    private enum Moment {
        case asleep(since: Date)
        case awake(since: Date)
        case none
    }

    private var moment: Moment {
        if entry.runningSleepID != nil, let start = entry.runningSleepStart { return .asleep(since: start) }
        if let end = entry.lastSleepEnd { return .awake(since: end) }
        return .none
    }

    @ViewBuilder
    private var headline: some View {
        switch moment {
        case .asleep:
            label("widget.sleeping".l)
        case .awake:
            label("widget.awake_for".l)
        case .none:
            // The first day is not an error state: the name tells the parent
            // this widget is theirs and working.
            Text(entry.babyName)
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    /// A running sleep is a timer's length; an awake stretch is time since an
    /// event, which reads whole days from 48 hours as the feed's does.
    @ViewBuilder
    private var hero: some View {
        switch moment {
        case .asleep(let since):
            heroText(WidgetCopy.minutesText(entry.now.timeIntervalSince(since)))
        case .awake(let since):
            heroText(WidgetCopy.elapsedText(entry.now.timeIntervalSince(since)))
        case .none:
            Text("widget.log_first_sleep".l)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.white)
                .minimumScaleFactor(0.7)
        }
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 12, weight: .medium, design: .rounded))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
    }

    private func heroText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 30, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .invalidatableContent()
    }
}
