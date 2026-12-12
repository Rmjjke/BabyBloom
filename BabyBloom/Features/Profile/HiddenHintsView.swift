import SwiftUI

/// The kinds of hint the parent turned off, each with a way back. One put
/// away for the day only is not here: it comes back by itself.
struct HiddenHintsView: View {
    /// The stored names, which can include a kind this version does not know.
    @Binding var hidden: Set<String>
    let hintsOn: Bool
    /// The week's four kinds are Premium's, with the fitted plan.
    let premium: Bool

    private enum Target: Hashable {
        case hint(SleepHint.Kind), empty
    }

    @AccessibilityFocusState private var focus: Target?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The kinds the list can show: the eight of the day, then the week's
    /// four for Premium. Without it a hidden week kind stays stored, unlisted.
    static func listed(premium: Bool) -> [SleepHint.Kind] {
        SleepHint.Kind.allCases.filter { premium || !$0.isOfTheWeek }
    }

    static func kinds(_ hidden: Set<String>, premium: Bool) -> [SleepHint.Kind] {
        listed(premium: premium).filter { hidden.contains($0.rawValue) }
    }

    var body: some View {
        let kinds = Self.kinds(hidden, premium: premium)
        List {
            BBScreenListHeading(title: "planhint.hidden_title".l)
            Section {
                if kinds.isEmpty {
                    Text("planhint.hidden_empty".l)
                        .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded))
                        .foregroundStyle(BBTheme.Colors.textSecondary)
                        .frame(minHeight: 44)
                        .accessibilityFocused($focus, equals: .empty)
                }
                ForEach(kinds, id: \.self, content: row)
            } footer: {
                if !hintsOn {
                    SleepScheduleFooter("planhint.hidden_footer_off".l)
                }
            }
        }
        .bbReadableList()
        .bbScreenTitle("planhint.hidden_title".l)
    }

    private func row(_ kind: SleepHint.Kind) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(kind.nameKey.l)
                .font(BBTheme.Typography.scaled(17, relativeTo: .body, weight: .regular, design: .rounded))
                .foregroundStyle(BBTheme.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityFocused($focus, equals: .hint(kind))
            Button { turnOn(kind) } label: {
                BBActionLabel("planhint.turn_on_kind".l)
            }
            // Without it, a tap anywhere on the row would turn the hint on.
            .buttonStyle(.borderless)
            .accessibilityLabel(String(format: "planhint.a11y_turn_on_fmt".l, kind.nameKey.l))
            .accessibilityIdentifier("schedule.hidden.\(kind.rawValue)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func turnOn(_ kind: SleepHint.Kind) {
        let before = Self.kinds(hidden, premium: premium)
        let settings = SleepPlanDeviceSettings()
        settings.unhide(kind.rawValue)
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
            hidden = settings.hiddenHints
        }
        let after = Self.kinds(hidden, premium: premium)
        let next = before.firstIndex(of: kind).flatMap { index in
            after.isEmpty ? nil : after[min(index, after.count - 1)]
        }
        // After VoiceOver's own move off the removed row.
        Task {
            try? await Task.sleep(for: .seconds(SavedRowCueModel.focusDelay))
            focus = next.map(Target.hint) ?? .empty
        }
    }
}

extension SleepHint.Kind {
    /// The kind's name in the list of hidden hints.
    var nameKey: String {
        switch self {
        case .earlyBedtime: return "planhint.name_early_bedtime"
        case .awakeLong: return "planhint.name_long_awake"
        case .napCountMisfit: return "planhint.name_nap_count"
        case .shortNight: return "planhint.name_short_night"
        case .shortNap: return "planhint.name_short_nap"
        case .napCountChanged: return "planhint.name_naps_changed"
        case .sleepingLonger: return "planhint.name_long_sleep"
        case .bedtimeMoved: return "planhint.name_bedtime_moved"
        case .fewerNaps: return "planhint.name_fewer_naps"
        case .weekBedtime: return "planhint.name_week_bedtime"
        case .weekWake: return "planhint.name_week_wake"
        case .bedtimeAdvice: return "planhint.name_bedtime_advice"
        }
    }
}
