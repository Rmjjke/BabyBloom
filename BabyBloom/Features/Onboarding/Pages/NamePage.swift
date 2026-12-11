import SwiftUI

// MARK: - Name (page 2 of 10)

struct NamePage: View {
    @Binding var name: String
    let onBack: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            backButton(action: onBack)

            onboardingCenteredScroll(keepsFieldInView: true) {
            VStack(spacing: BBTheme.Spacing.xl) {
                onboardingHeroIcon("person.text.rectangle", color: BBTheme.Colors.primary)

                VStack(spacing: BBTheme.Spacing.sm) {
                    BBSteppedTitle("onboarding.name_title".l)
                        .foregroundStyle(BBTheme.Colors.textPrimary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("onboarding.name_hint".l)
                        .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded))
                        .foregroundStyle(BBTheme.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }

                TextField("onboarding.name_placeholder".l, text: $name)
                    .font(BBTheme.Typography.scaled(24, relativeTo: .title2, weight: .semibold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .padding(BBTheme.Spacing.md)
                    .background(BBTheme.Colors.surface)
                    .cornerRadius(BBTheme.Radius.md)
                    .onboardingKeptInView()
                    .bbShadow(BBTheme.Shadow.card)
                    .focused($focused)
                    .submitLabel(.done)
                    .onAppear { focused = true }
            }
            .padding(.horizontal, BBTheme.Spacing.lg)
            .padding(.vertical, BBTheme.Spacing.md)
            }
        }
    }
}
