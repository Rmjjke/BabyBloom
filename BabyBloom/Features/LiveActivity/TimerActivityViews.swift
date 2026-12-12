import AppIntents
import SwiftUI
import WidgetKit

// The Live Activity's views, compiled into the app AND the widget extension:
// the extension renders them on the Lock Screen and in the Dynamic Island, and
// BabyBloomTests renders them for review (LiveActivityRenderDump).
//
// Only asset-catalog colours by name and system text styles here: DesignSystem
// (BBTheme) is not part of the widget target. Spec: teamdocs/design/
// m1-live-activity.md §§ 2–4. Calm rule: no colour or glyph changes with how
// long a timer has run.

extension TimerKind {
    var tint: Color { Color(self == .feeding ? "BBFeeding" : "BBSleep") }
}

extension TimerTitle {
    var glyph: String {
        switch self {
        case .nap:   return "sun.max.fill"
        case .night: return "moon.fill"
        // The app's formula glyph (`FeedingEntry.FeedingType.icon`).
        case .bottle: return "drop.fill"
        default:     return "heart.fill"
        }
    }
}

/// The ticking elapsed time. The system draws it, so it needs no updates; the
/// 24 h upper bound only keeps the range valid, the activity ends long before.
struct TimerElapsedText: View {
    let startTime: Date

    var body: some View {
        Text(timerInterval: startTime...startTime.addingTimeInterval(24 * 3600), countsDown: false)
            .monospacedDigit()
    }
}

/// One spec for both surfaces: capsule, BBPrimary fill, BBOnPrimary label,
/// the same glyph and word as the in-app stop for that timer.
struct TimerStopButton: View {
    let attributes: TimerActivityAttributes

    private var word: String { Self.word(kind: attributes.kind, girl: attributes.girl) }

    static func word(kind: TimerKind, girl: Bool?) -> String {
        kind == .feeding ? "button.finish".l : L.gendered("button.woke_up", girl: girl)
    }

    var body: some View {
        Button(intent: StopTimerIntent(entryID: attributes.entryID, kind: attributes.kind)) {
            Label(word, systemImage: attributes.kind == .feeding ? "stop.fill" : "sun.max.fill")
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .foregroundStyle(Color("BBOnPrimary"))
                .padding(.horizontal, 16)
                .frame(minWidth: 96, minHeight: 44)
                .background(Capsule().fill(Color("BBPrimary")))
                // Horizontal only: the label never truncates, but a vertical
                // fixedSize asks the Island's region for more height than it has.
                .fixedSize(horizontal: true, vertical: false)
                // The word only: the host listed the stop / sun icon as a child
                // too. Grouped on the label, so the Button keeps action and trait.
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(word)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Lock Screen

struct TimerLockScreenView: View {
    let attributes: TimerActivityAttributes
    let state: TimerActivityAttributes.ContentState
    /// Past `staleDate` (start + 8 h) or ended by the system: the digits would
    /// be wrong or frozen, so none are shown.
    let isStale: Bool

    private var startedLine: String {
        String(format: "live_activity.started_fmt".l, attributes.startTime.appTimeOfDay)
    }

    /// "Saved" must read as done at a glance: a neutral
    /// disc, grey text, no big number, no button — weight, not a detail.
    private var isSaved: Bool { state.endedAt != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(isSaved ? Color("BBTextSecondary").opacity(0.12)
                                          : attributes.kind.tint.opacity(0.22))
                    Image(systemName: isSaved ? "checkmark.circle.fill" : state.title.glyph)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Color("BBPrimary"))
                        .accessibilityHidden(true)
                }
                .frame(width: 32, height: 32)
                Text(state.title.key.l)
                    .font(.system(.headline, design: .rounded).weight(.semibold))
                    .foregroundStyle(Color(isSaved ? "BBTextSecondary" : "BBTextPrimary"))
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            // Glyph and title as ONE element read as the title. The Lock Screen
            // host ignores `.accessibilityHidden` on the glyph and read it by its
            // SF name ("Love", "Selected"); the Island's group + label holds.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(state.title.key.l)

            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    primaryLine
                    // A time is content: it scales rather than lose "p.m." (es at the cap).
                    Text(startedLine)
                        .font(.system(.footnote, design: .rounded))
                        .foregroundStyle(Color("BBTextSecondary"))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .layoutPriority(1)
                Spacer(minLength: 0)
                if state.endedAt == nil {
                    TimerStopButton(attributes: attributes)
                }
            }
        }
        .padding(16)
        // The system gives an activity about 160 pt of height; past xxxLarge the
        // Stop label and the timer no longer fit it (render dump, AX5).
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    @ViewBuilder private var primaryLine: some View {
        if let endedAt = state.endedAt {
            Text(String(format: "live_activity.saved_fmt".l,
                        WidgetCopy.minutesText(endedAt.timeIntervalSince(attributes.startTime))))
                .font(.system(.subheadline, design: .rounded).weight(.medium))
                .foregroundStyle(Color("BBTextSecondary"))
                .lineLimit(1)
        } else if isStale {
            Text("live_activity.continues_in_app".l)
                .font(.system(.body, design: .rounded).weight(.medium))
                .foregroundStyle(Color("BBTextSecondary"))
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        } else {
            // Never `.fixedSize()` here: a timer-interval text has no
            // finite ideal width, and the Lock Screen host then laid out
            // nothing in the row, Stop included. It takes the row's width
            // instead, as the Island's expanded trailing text does, and
            // scales rather than truncates.
            TimerElapsedText(startTime: attributes.startTime)
                .font(.system(.largeTitle, design: .rounded).weight(.semibold))
                .foregroundStyle(Color("BBTextPrimary"))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Dynamic Island (always on black: pinned to the dark scheme)
// Text size capped at xLarge: the Island's regions are fixed by the system and
// a larger glyph spills past them (render dump, AX5).

struct TimerIslandCompactLeading: View {
    let kind: TimerKind
    let title: TimerTitle

    var body: some View {
        Image(systemName: title.glyph)
            .font(.body)
            .foregroundStyle(kind.tint)
            // No text sits beside the glyph here, so it carries the kind's name.
            .accessibilityLabel(title.key.l)
            .environment(\.colorScheme, .dark).dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

struct TimerIslandCompactTrailing: View {
    let startTime: Date
    let isStale: Bool

    var body: some View {
        Group {
            if isStale {
                // VoiceOver would read the bare glyph as "More".
                Image(systemName: "ellipsis")
                    .accessibilityLabel("live_activity.continues_in_app".l)
            } else {
                // Fixed width holds "1:23:45": Text(timerInterval:) is greedy in
                // the Island and would otherwise push the camera gap.
                TimerElapsedText(startTime: startTime)
                    .multilineTextAlignment(.trailing)
                    .frame(width: 64, alignment: .trailing)
            }
        }
        .font(.system(.body, design: .rounded).weight(.semibold))
        .foregroundStyle(Color("BBTextPrimary"))
        .environment(\.colorScheme, .dark).dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

struct TimerIslandMinimal: View {
    let kind: TimerKind
    let title: TimerTitle

    var body: some View {
        TimerIslandCompactLeading(kind: kind, title: title)
    }
}

struct TimerIslandExpandedLeading: View {
    let kind: TimerKind
    let title: TimerTitle

    var body: some View {
        ZStack {
            Circle().fill(kind.tint.opacity(0.22))
            Image(systemName: title.glyph)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(kind.tint)
        }
        .frame(width: 36, height: 36)
        // Labelled even though the bottom region names the kind: it shows
        // "continues in the app" instead once the activity is stale.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title.key.l)
        .environment(\.colorScheme, .dark).dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

struct TimerIslandExpandedTrailing: View {
    let startTime: Date
    let isStale: Bool

    var body: some View {
        Group {
            if isStale {
                Text(String(format: "live_activity.started_fmt".l, startTime.appTimeOfDay))
                    .font(.system(.footnote, design: .rounded))
                    .foregroundStyle(Color("BBTextSecondary"))
            } else {
                TimerElapsedText(startTime: startTime)
                    .font(.system(.title2, design: .rounded).weight(.semibold))
                    .foregroundStyle(Color("BBTextPrimary"))
                    .multilineTextAlignment(.trailing)
                    .lineLimit(1)
            }
        }
        .environment(\.colorScheme, .dark).dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

struct TimerIslandExpandedBottom: View {
    let attributes: TimerActivityAttributes
    let state: TimerActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        HStack(spacing: 12) {
            Text(isStale ? "live_activity.continues_in_app".l : state.title.key.l)
                .font(.system(.subheadline, design: .rounded))
                .foregroundStyle(Color("BBTextSecondary"))
                // Two lines fit the 44 pt Stop row; one cut the ru side at the
                // default size («Кормление грудью · л…»).
                .lineLimit(2)
                .truncationMode(.tail)
            Spacer(minLength: 0)
            TimerStopButton(attributes: attributes)
        }
        .environment(\.colorScheme, .dark).dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}
