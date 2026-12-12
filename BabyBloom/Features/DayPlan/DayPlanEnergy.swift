import SwiftUI

/// "Baby's energy" as the day-plan screen shows it: the words and the bar's
/// minutes from `BabyEnergy`, so a test reads what the parent reads without
/// drawing the screen.
struct DayPlanEnergy: Equatable {
    struct Zones: Equatable {
        let zone: BabyEnergy.Zone
        let name: String
        /// The zone's planned end; in the last zone the next sleep's time.
        let until: SpokenText
        let line: String
        /// Each zone's minutes, in order, and those lived so far.
        let minutes: [Int]
        let lived: Int
        /// The bar's VoiceOver value: every zone with its end, then now's zone.
        let barValue: String
    }

    enum Body: Equatable {
        case zones(Zones)
        case sleeping
        case past
    }

    let body: Body

    /// What the screen moves when it changes: the section's form, not its minutes.
    enum Kind: Equatable { case zones, sleeping, past }

    var kind: Kind {
        switch body {
        case .zones: return .zones
        case .sleeping: return .sleeping
        case .past: return .past
        }
    }

    /// nil where the screen shows no energy section.
    init?(_ now: SleepNow) {
        guard let reading = BabyEnergy.read(now) else { return nil }
        self.init(reading)
    }

    init(_ reading: BabyEnergy.Reading) {
        switch reading {
        case .sleeping: body = .sleeping
        case .past: body = .past
        case .zones(let energy):
            let current = energy.current
            let planned = SleepPlanText.plannedTime(current.end)
            let parts = energy.segments.map { segment in
                String(format: "energy.a11y.zone_fmt".l, Self.name(segment.zone),
                       SleepPlanText.plannedTime(segment.end).spoken)
            }
            let now = String(format: "energy.a11y.now_fmt".l, Self.name(current.zone))
            body = .zones(Zones(zone: current.zone, name: Self.name(current.zone),
                                until: SpokenText(String(format: "energy.until_fmt".l, planned.shown),
                                                  spoken: String(format: "energy.until_fmt".l, planned.spoken)),
                                line: "energy.zone.\(current.zone.rawValue)_line".l,
                                minutes: energy.segments.map(\.minutes),
                                lived: energy.nowMinutes - energy.window.start,
                                barValue: (parts + [now]).joined(separator: ", ")))
        }
    }

    static func name(_ zone: BabyEnergy.Zone) -> String { "energy.zone.\(zone.rawValue)".l }
}

/// The section's card: the zone, until when and its line over the bar; in a
/// sleep and past the window, one line. Not a button, and the bar takes no
/// gesture.
struct DayPlanEnergyCard: View {
    let energy: DayPlanEnergy
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        switch energy.body {
        case .zones(let zones):
            VStack(alignment: .leading, spacing: 0) { self.zones(zones) }
        case .sleeping:
            line("energy.sleeping_line".l, id: "dayplan.energy.sleeping")
        case .past:
            line("energy.past_line".l, id: "dayplan.energy.past")
        }
    }

    @ViewBuilder
    private func zones(_ zones: DayPlanEnergy.Zones) -> some View {
        // The ZStack lays the outgoing and incoming words over each other
        // while they crossfade; in the VStack they would stack and push the bar.
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
                VStack(alignment: .leading, spacing: BBTheme.Spacing.xs) {
                    BBSteppedText(zones.name)
                        .foregroundStyle(BBTheme.Colors.textPrimary)
                    secondary(zones.until.shown)
                }
                secondary(zones.line)
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            // A new zone crossfades its words; the minutes between do not move them.
            .id(zones.zone)
            .transition(.opacity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(zones.name), \(zones.until.spoken), \(zones.line)")
        .accessibilityIdentifier("dayplan.energy.zone")
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: zones.zone)
        BBEnergyBar(zones: zones.minutes, lived: zones.lived)
            .padding(.top, BBTheme.Spacing.sm)
            .transaction { $0.animation = nil }
            .accessibilityElement()
            .accessibilityLabel("energy.a11y.bar".l)
            .accessibilityValue(zones.barValue)
            .accessibilityIdentifier("dayplan.energy.bar")
    }

    private func secondary(_ text: String) -> some View {
        Text(text)
            .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .regular, design: .rounded))
            .foregroundStyle(BBTheme.Colors.textSecondary)
            .wordFitTypesetting()
            .fixedSize(horizontal: false, vertical: true)
    }

    private func line(_ text: String, id: String) -> some View {
        secondary(text)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier(id)
    }
}
