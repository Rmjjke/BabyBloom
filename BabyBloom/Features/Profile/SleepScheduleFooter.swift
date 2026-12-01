import SwiftUI

/// The text under a section of the schedule screen and its lists.
struct SleepScheduleFooter: View {
    let text: SpokenText

    init(_ text: SpokenText) {
        self.text = text
    }

    init(_ text: String) {
        self.init(SpokenText(text))
    }

    var body: some View {
        Text(text.shown)
            .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded))
            .foregroundStyle(BBTheme.Colors.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel(text.spoken)
    }
}
