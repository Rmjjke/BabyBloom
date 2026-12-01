import SwiftUI

/// "Fell Asleep" or "Woke Up" in one tap, "Earlier…" for a past time, and a
/// running sleep's other actions in "More".
struct BBSleepLogBlock: View {
    let isAsleep: Bool
    let onLog: () -> Void
    let onEarlier: () -> Void
    let onChangeStart: () -> Void
    let onCancelSleep: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
            // No icon: the label gets the whole width.
            BBPrimaryButton((isAsleep ? "button.woke_up" : "sleeplog.fell_asleep").l, action: onLog)
                .accessibilityIdentifier("sleep.log.primary")
            HStack(spacing: BBTheme.Spacing.sm) {
                Button(action: onEarlier) {
                    Text("sleeplog.earlier".l)
                        .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .semibold, design: .rounded))
                        .foregroundStyle(BBTheme.Colors.primary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minWidth: 44, minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("sleep.log.earlier")
                Spacer(minLength: BBTheme.Spacing.sm)
                if isAsleep { more }
            }
        }
    }

    private var more: some View {
        Menu {
            Button("sleeplog.change_start".l, action: onChangeStart)
            // No destructive role: the red is the alert's, which asks first.
            Button("sleeplog.cancel".l, action: onCancelSleep)
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.system(size: 22))
                .foregroundStyle(BBTheme.Colors.primary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("sleeplog.a11y_more".l)
        .accessibilityIdentifier("sleep.log.more")
    }
}
