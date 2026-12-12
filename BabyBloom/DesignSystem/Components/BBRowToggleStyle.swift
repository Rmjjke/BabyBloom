import SwiftUI

/// A switch whose whole row flips it. A system Toggle's label takes no tap
/// on iOS, so a tap on its words did nothing, and the Save after it stored a
/// record the parent meant to time. VoiceOver still meets one switch.
struct BBRowToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: BBTheme.Spacing.md) {
                configuration.label
                Spacer(minLength: 0)
                // Drawn only: the row's tap flips it once.
                Toggle("", isOn: configuration.$isOn)
                    .labelsHidden()
                    .allowsHitTesting(false)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
        }
    }
}

extension ToggleStyle where Self == BBRowToggleStyle {
    static var bbRow: BBRowToggleStyle { BBRowToggleStyle() }
}
