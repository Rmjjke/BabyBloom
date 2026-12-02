import SwiftUI

// MARK: - Notifications (page 8 of 9, 9 of 10 with the day plan)

/// The permission ask, placed inside onboarding rather than on its way out: the
/// pitch beside it is what motivates the answer, and the dialog never lands on
/// top of the Dashboard.
///
/// Both buttons advance. A parent who declines has still finished onboarding,
/// and the bullets are the only pitch they get — there is no second ask.
struct NotificationsPage: View {
    let babyName: String
    var dayPlanOn = DayPlanFlag.isOn
    let onContinue: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appear = false
    /// The dialog is modal but the button is not; a double tap would queue a
    /// second request whose callback advances the flow twice.
    @State private var asking = false

    /// Every line is a real rule from NOTIFICATIONS.md: the smart feeding
    /// interval (§3), the age-based wake window (§2.2), and cancel-before-post
    /// per ID plus time-sensitive only for the two long-session alerts (§1).
    private let bullets: [(icon: String, key: String)] = [
        ("waveform.path.ecg", "onboarding.notify.b1"),
        ("moon.zzz.fill", "onboarding.notify.b2"),
        ("bell.slash.fill", "onboarding.notify.b3"),
    ]

    /// With the day plan the points say what its reminders do. The feeding
    /// point takes the welcome page's heart: beside a text that no longer
    /// claims to learn a rhythm, a heart trace would read as a medical one.
    private let dayPlanBullets: [(icon: String, key: String)] = [
        ("heart.fill", "onboarding.plan.notify_b1"),
        ("moon.zzz.fill", "onboarding.plan.notify_b2"),
        ("bell.slash.fill", "onboarding.plan.notify_b3"),
    ]

    private var title: String {
        String(format: (dayPlanOn ? "onboarding.plan.notify_title_fmt" : "onboarding.notify.title").l, name)
    }

    private var name: String {
        let trimmed = babyName.trimmingCharacters(in: .whitespaces)
        return trimmed.isEmpty ? "baby.default_name".l : trimmed
    }

    var body: some View {
        VStack(spacing: 0) {
            // The pitch scrolls, the buttons do not. At the app's declared AX2
            // ceiling the bullets alone outgrow an SE-class screen, and an
            // overflowing VStack centres its children — which pushed BOTH
            // buttons off a page that has no back button, dead-ending
            // onboarding.
            ScrollView(showsIndicators: false) {
                VStack(spacing: BBTheme.Spacing.xl) {
                    onboardingHeroIcon("bell.badge.fill", color: BBTheme.Colors.primary)
                        .scaleEffect(appear ? 1 : 0.9)
                        .opacity(appear ? 1 : 0)

                    BBSteppedText(title)
                        .foregroundStyle(BBTheme.Colors.textPrimary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, BBTheme.Spacing.lg)
                        .opacity(appear ? 1 : 0)

                    OnboardingBulletList(bullets: (dayPlanOn ? dayPlanBullets : bullets).map { ($0.icon, $0.key.l) },
                                         tint: BBTheme.Colors.primary, badgeOpacity: 0.1)
                        .offset(y: appear ? 0 : 30)
                        .opacity(appear ? 1 : 0)
                }
                .padding(.horizontal, BBTheme.Spacing.lg)
                .padding(.vertical, BBTheme.Spacing.xl)
                .frame(maxWidth: .infinity)
            }

            VStack(spacing: BBTheme.Spacing.sm) {
                BBPrimaryButton("onboarding.notify.cta".l, icon: "bell.fill") { ask() }
                    .accessibilityIdentifier("onboarding.next")
                Button(action: skip) {
                    Text("onboarding.notify.later".l)
                        .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .medium, design: .rounded))
                        .foregroundStyle(BBTheme.Colors.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .accessibilityIdentifier("onboarding.skip")
            }
            .padding(.horizontal, BBTheme.Spacing.lg)
            .padding(.bottom, 36)
            .opacity(appear ? 1 : 0)
        }
        .onAppear {
            guard !reduceMotion else { appear = true; return }
            withAnimation(.spring(response: 0.6, dampingFraction: 0.8).delay(0.1)) { appear = true }
        }
    }

    private func ask() {
        guard !asking else { return }
        asking = true
        // A parent who already answered on a previous install gets no dialog at
        // all — the system resolves instantly and the callback still advances.
        NotificationManager.shared.requestPermission { granted in
            Analytics.shared.track(.notificationPermission(granted: granted))
            onContinue()
        }
    }

    /// Guarded like the CTA: SpringBoard takes ~20 ms to cover the app, and in
    /// that window a CTA-then-"Not now" pair would call `onContinue()` twice.
    /// `next()` is relative, so the second call would skip the widget page.
    private func skip() {
        guard !asking else { return }
        asking = true
        onContinue()
    }
}
