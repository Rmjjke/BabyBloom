import SwiftUI

/// The plan for a schedule before any sleep is logged, from the wake time to
/// the night. A plan with no naps has the wake time and the night only.
struct SleepPlanPreview: View {
    let plan: SleepBasePlan

    var body: some View {
        VStack(spacing: 0) {
            BBPlanAwakeRow(label: "schedule.wake".l, value: SpokenText(SleepPlanText.clock(plan.wakeMinutes)))
            ForEach(Array(plan.windows.enumerated()), id: \.offset) { index, window in
                Divider()
                BBPlanAwakeRow(label: "dayplan.time_awake".l, value: SleepPlanText.plannedLength(window.minutes))
                if plan.naps.indices.contains(index) {
                    let nap = plan.naps[index]
                    Divider()
                    BBPlanRow(type: "sleep.type.nap".l,
                              time: SleepPlanText.plannedRange(nap),
                              duration: SleepPlanText.plannedLength(nap.minutes))
                }
            }
            Divider()
            BBPlanRow(type: "sleep.type.night".l, time: SleepPlanText.plannedTime(plan.bedtimeMinutes))
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("schedule.preview")
    }
}
