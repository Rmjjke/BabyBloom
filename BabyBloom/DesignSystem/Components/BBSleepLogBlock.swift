import SwiftUI

/// "Fell Asleep" or "Woke Up" in one tap, "Earlier…" for a past time, and
/// the other actions in "More": a running sleep's, or "Continue Timer" for
/// one that has just ended.
struct BBSleepLogBlock: View {
    let isAsleep: Bool
    let onLog: () -> Void
    let onEarlier: () -> Void
    let onChangeStart: () -> Void
    let onCancelSleep: () -> Void
    /// nil: there is no sleep to continue.
    let onContinue: (() -> Void)?
    /// The baby's, for the verbs that agree with it; nil: no baby.
    var girl: Bool? = nil

    static func primaryWords(isAsleep: Bool, girl: Bool?) -> String {
        L.gendered(isAsleep ? "button.woke_up" : "sleeplog.fell_asleep", girl: girl)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
            // No icon: the label gets the whole width.
            BBPrimaryButton(Self.primaryWords(isAsleep: isAsleep, girl: girl), action: onLog)
                .accessibilityIdentifier("sleep.log.primary")
            HStack(spacing: BBTheme.Spacing.sm) {
                Button(action: onEarlier) { BBActionLabel("sleeplog.earlier".l) }
                .buttonStyle(.plain)
                .accessibilityIdentifier("sleep.log.earlier")
                Spacer(minLength: BBTheme.Spacing.sm)
                if isAsleep || onContinue != nil { more }
            }
        }
    }

    private var more: some View {
        Menu {
            if isAsleep {
                Button("sleeplog.change_start".l, action: onChangeStart)
                // No destructive role: the red is the alert's, which asks first.
                Button("sleeplog.cancel".l, action: onCancelSleep)
            } else if let onContinue {
                Button("sleeplog.continue_timer".l, action: onContinue)
            }
        } label: {
            BBMoreIcon()
        }
        .accessibilityLabel("sleeplog.a11y_more".l)
        .accessibilityIdentifier("sleep.log.more")
    }
}
