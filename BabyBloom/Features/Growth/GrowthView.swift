import SwiftUI
import SwiftData
import Charts

struct GrowthView: View {
    @Query(sort: \GrowthEntry.date, order: .reverse) private var entries: [GrowthEntry]
    @Query(sort: \Baby.createdAt) private var babies: [Baby]
    @Query(sort: \FeedingEntry.startTime, order: .reverse) private var feedings: [FeedingEntry]
    @Query(sort: \DiaperEntry.time, order: .reverse) private var diapers: [DiaperEntry]
    @Environment(\.modelContext) private var modelContext
    @Environment(SubscriptionManager.self) private var store
    @State private var showAddSheet = false
    @State private var showPaywall = false
    @AppStorage(AgeFormat.key) private var ageFormat = AgeFormat.automatic

    private var baby: Baby? { babies.first }
    private var latest: GrowthEntry? { entries.first }

    /// Entries are queried globally rather than through `baby.growthEntries`:
    /// nothing in the app sets `entry.baby`, so that relationship is always
    /// empty and reading from it would silently blank every card here.
    private var measurements: [WeightMeasurement] { entries.weightMeasurements }

    // GrowthView is only ever a push destination, and there are now two routes
    // into it: the More tab's Growth row and the Dashboard's
    // Growth section header. Both callers own the NavigationStack, so this view
    // must NOT wrap one of its own — that would nest a stack inside a stack
    // (double nav bar) on either route. Title/toolbar attach to whichever
    // enclosing stack pushed it. (DiaperView, a top-level tab, keeps its own
    // NavigationStack for the opposite reason.)
    var body: some View {
        ScrollView {
            VStack(spacing: BBTheme.Spacing.lg) {
                BBScreenHeading(title: "tab.growth".l, horizontalPadding: BBTheme.Spacing.md)

                // Latest measurements
                latestSection
                    .padding(.horizontal, BBTheme.Spacing.md)

                if let baby, let corrected = baby.correctedAgeDescription(ageFormat.inForce) {
                    CorrectedAgeChip(description: corrected)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, BBTheme.Spacing.md)
                }

                // First weeks — the only block that outranks the chart, and only
                // while it applies. Free for everyone, flags included.
                if let baby, let status = newbornStatus(baby) {
                    ExplainerCard(explainer: .newborn) {
                        NewbornProgressCard(status: status)
                    }
                    .padding(.horizontal, BBTheme.Spacing.md)
                }

                // Weight chart. Keyed to WEIGHINGS rather than entries, and to
                // one rather than two: with the WHO corridor under it a single
                // point is worth drawing — it shows where the baby sits — and
                // that single point is what every fresh install has. Two
                // height-only entries used to satisfy the old gate and render
                // an empty frame.
                if let baby, !measurements.isEmpty {
                    chartSection(baby)
                        .padding(.horizontal, BBTheme.Spacing.md)
                }

                // Percentile card. Keyed to the newest WEIGHING rather than the
                // newest entry: recording this morning's height used to make the
                // whole card vanish until the next time the baby was weighed.
                if let baby, let weighing = measurements.last {
                    percentileSection(baby: baby, weighing: weighing)
                        .padding(.horizontal, BBTheme.Spacing.md)
                }

                if let baby {
                    weightGainSection(baby)
                        .padding(.horizontal, BBTheme.Spacing.md)
                    trendSection(baby)
                        .padding(.horizontal, BBTheme.Spacing.md)
                    // Below gain and trend deliberately: NewbornProgressCard —
                    // the free red flags — must stay the first thing a worried
                    // parent sees.
                    nutritionSection(baby)
                        .padding(.horizontal, BBTheme.Spacing.md)
                }

                // History
                historySection
                    .padding(.horizontal, BBTheme.Spacing.md)

                WHOFootnote()
                    .padding(.horizontal, BBTheme.Spacing.md)
            }
            .padding(.bottom, BBTheme.Spacing.xl)
            .bbReadableColumn()
        }
        // Every "not enough data" card on this screen offers the one action that
        // resolves it, and they all open the sheet the "+" opens — one
        // presentation, injected once, rather than a sheet per card.
        .environment(\.addWeighingAction, { showAddSheet = true })
        .background(BBTheme.Colors.background.ignoresSafeArea())
        .bbScreenTitle("tab.growth".l)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    showAddSheet = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(BBTheme.Colors.primary)
                }
                // Icon only: unnamed, VoiceOver reads the symbol in the
                // device's language, not the app's.
                .accessibilityLabel(Text("sheet.new_measurement".l))
            }
        }
        .entrySheet(isPresented: $showAddSheet) {
            AddGrowthSheet()
        }
        .sheet(isPresented: $showPaywall) {
            PaywallView(source: .lockedCard)
        }
        // Every path here is cancel-before-add, so re-deriving on each visit
        // costs nothing and keeps signals honest if data changed elsewhere.
        .task { refreshGrowthNotifications() }
    }

    // MARK: - Latest
    private var latestSection: some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.md) {
            BBSectionHeader(title: "section.current_stats")

            BBStatGrid {
                // Weight comes from `measurements`, not from `latest`: that
                // accessor drops future-dated rows, and this card sits two
                // cards above the percentile — which already reads them — so a
                // raw newest entry printed 4.50 kg over a percentile scored on
                // 4.30. Height and head read the newest entry that HAS them:
                // most weighings carry no height now (the form's toggle is off
                // by default), so the newest entry would print «—».
                BBStatCard(
                    title: "stat.weight",
                    value: measurements.last.map { Units.kg($0.weightKg.appDecimal(2)) } ?? "—",
                    icon: "scalemass.fill",
                    color: BBTheme.Colors.growth,
                    action: { showAddSheet = true }
                )
                BBStatCard(
                    title: "stat.height",
                    value: entries.first(where: { $0.heightCm != nil })?.heightCm.map { Units.cm($0.appDecimal(1)) } ?? "—",
                    icon: "ruler.fill",
                    color: BBTheme.Colors.primary,
                    action: { showAddSheet = true }
                )
                BBStatCard(
                    title: "stat.head",
                    value: entries.first(where: { $0.headCircumferenceCm != nil })?.headCircumferenceCm
                        .map { Units.cm($0.appDecimal(1)) } ?? "—",
                    icon: "circle.dotted",
                    color: BBTheme.Colors.accent,
                    action: { showAddSheet = true }
                )
                BBStatCard(
                    title: "stat.measurements",
                    value: "\(entries.count)",
                    icon: "calendar",
                    color: BBTheme.Colors.diaper,
                    action: { showAddSheet = true }
                )
            }
        }
    }

    // MARK: - Chart
    private func chartSection(_ baby: Baby) -> some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.md) {
            BBSectionHeader(title: "section.weight_chart")
            WeightChartView(measurements: measurements,
                            correctedBirthDate: baby.correctedBirthDate,
                            birthDate: baby.birthDate,
                            isMale: baby.gender == .male)
        }
    }

    // MARK: - Percentile
    @ViewBuilder
    private func percentileSection(baby: Baby, weighing: WeightMeasurement) -> some View {
        // Corrected age, not chronological: a baby born preterm has to be
        // measured against the reference for the age it would be at term. And
        // the age ON THE WEIGHING DATE, not today's — see
        // `WHOGrowthStandard.percentile(of:correctedBirthDate:isMale:)`.
        if let reading = WHOGrowthStandard.percentileReading(
            of: weighing,
            correctedBirthDate: baby.correctedBirthDate,
            isMale: baby.gender == .male
        ) {
            percentileCard(percentile: reading.percentile,
                           badge: reading.badge,
                           correctedBirthDate: baby.correctedBirthDate,
                           weighedOn: weighing.date)
        } else if WHOGrowthStandard.correctedAgeDaysIfBorn(
                    on: weighing.date,
                    correctedBirthDate: baby.correctedBirthDate) == nil {
            // A preterm baby before its due date. `PercentileOutOfRangeCard`
            // would say the WHO tables stop at 24 months, which is true and has
            // nothing to do with this baby — the tables have not STARTED yet.
            ExplainerCard(explainer: .percentile) {
                PercentileBeforeDueDateCard()
            }
        } else {
            // Past 24 months the card holds a sentence instead of a figure, and
            // that sentence is exactly the one a parent wants explained.
            ExplainerCard(explainer: .percentile) {
                PercentileOutOfRangeCard()
            }
        }
    }

    // MARK: - Insight blocks

    private func newbornStatus(_ baby: Baby) -> NewbornWeightLoss.Status? {
        NewbornWeightLoss.analyse(
            birthWeightKg: baby.birthWeightKg,
            birthDate: baby.birthDate,
            measurements: measurements
        )
    }

    /// Why the gain verdict is being withheld, if it is. Read from the module
    /// that owns the rule, never re-derived from `newbornStatus` being non-nil
    /// — that would be a second definition one refactor away from drifting, and
    /// it would miss the stale-pair case entirely, which is precisely the case
    /// where `newbornStatus` IS nil.
    private func gainDeferral(_ baby: Baby) -> NewbornWeightLoss.GainDeferral? {
        NewbornWeightLoss.gainDeferral(birthWeightKg: baby.birthWeightKg,
                                       birthDate: baby.birthDate,
                                       measurements: measurements)
    }

    /// Premium. The number itself stays hidden for free users — the teaser says
    /// what it would tell them, which is honest without giving it away.
    @ViewBuilder
    private func weightGainSection(_ baby: Baby) -> some View {
        if store.isPremium {
            ExplainerCard(explainer: .gain) {
                WeightGainCard(
                    reading: WeightVelocity.latest(
                        measurements: measurements,
                        correctedBirthDate: baby.correctedBirthDate,
                        isMale: baby.gender == .male
                    ),
                    hasWeighing: !measurements.isEmpty,
                    deferral: gainDeferral(baby)
                )
            }
        } else {
            BBLockedCard(
                title: "section.weight_gain".l,
                explainer: .gain,
                teaser: "premium.teaser_gain".l
            ) { showPaywall = true }
        }
    }

    /// Premium, same reasoning as the gain card.
    @ViewBuilder
    private func trendSection(_ baby: Baby) -> some View {
        if store.isPremium {
            ExplainerCard(explainer: .trend) {
                CentileTrendCard(assessment: GrowthTrend.assess(
                    measurements: measurements,
                    birthDate: baby.birthDate,
                    correctedBirthDate: baby.correctedBirthDate,
                    isMale: baby.gender == .male,
                    birthPercentile: birthPercentile(baby)
                ))
            }
        } else {
            BBLockedCard(
                title: "section.trend".l,
                explainer: .trend,
                teaser: "premium.teaser_trend".l
            ) { showPaywall = true }
        }
    }

    /// Built from the same queries the rest of the screen uses, filtered in
    /// memory — the window is weeks, not years.
    private func adequacy(_ baby: Baby) -> FeedingAdequacy.Assessment? {
        FeedingAdequacy.assess(
            birthDate: baby.birthDate,
            birthWeightKg: baby.birthWeightKg,
            correctedBirthDate: baby.correctedBirthDate,
            isMale: baby.gender == .male,
            measurements: measurements,
            feeds: feedings.map { FeedingAdequacy.Feed(date: $0.startTime, type: $0.type) },
            wetNappies: diapers.filter { $0.type == .wet || $0.type == .both }.map(\.time)
        )
    }

    /// Free summary, then the Premium breakdown — and the breakdown appears
    /// only when gain itself came in below the reference. Feeding and nappy
    /// signals never open it on their own.
    @ViewBuilder
    private func nutritionSection(_ baby: Baby) -> some View {
        // Two different nils. Past six months the feature does not apply and
        // NOTHING shows. Inside the range with fewer than two weighings, the
        // section shows its "weigh again" prompt — passing nil through is what
        // makes that state reachable at all.
        if baby.correctedAgeDays <= FeedingAdequacy.maxAgeDays {
            let assessment = adequacy(baby)
            // One reading for both cards: the section's gain WORD and the
            // breakdown's figure have to describe the same pair of weighings.
            let reading = WeightVelocity.latest(
                measurements: measurements,
                correctedBirthDate: baby.correctedBirthDate,
                isMale: baby.gender == .male
            )
            // Free for everyone, so no sell tap to protect: the whole card
            // opens the explainer in both states, including the "weigh again"
            // one — a parent with no data yet is exactly who needs to read how
            // to get some.
            ExplainerCard(explainer: .nutrition) {
                NutritionSection(assessment: assessment, band: reading?.band,
                                 hasWeighing: !measurements.isEmpty)
            }
            // The breakdown below is a different card with a different title,
            // and its locked tap stays a pure sell — the section's explainer
            // already covers what the three signals mean.
            if let assessment, assessment.warrantsBreakdown {
                if store.isPremium {
                    FeedingBreakdownCard(assessment: assessment, reading: reading)
                } else {
                    BBLockedCard(
                        title: "breakdown.title".l,
                        teaser: "premium.teaser_nutrition".l
                    ) { showPaywall = true }
                }
            }
        }
    }

    /// Birth centile decides which NICE threshold applies. Left nil for a preterm
    /// baby: its birth weight cannot be read off a term chart, and `GrowthTrend`
    /// falls back to the middle rule for exactly this case.
    private func birthPercentile(_ baby: Baby) -> Double? {
        guard !baby.isPreterm, let birthWeight = baby.birthWeightKg else { return nil }
        return WHOGrowthStandard.percentile(
            weightKg: birthWeight,
            ageDays: 0,
            isMale: baby.gender == .male
        )
    }

    /// The whole card opens the explainer — the mechanics and the reasoning now
    /// live in `ExplainerCard`, which the gain, trend and nutrition cards share.
    ///
    /// The card itself is `PercentileCard`, shared with onboarding's showcase
    /// page so the two can never drift. The explainer wrapper stays HERE: it is
    /// what injects the "?" badge, and nothing in onboarding would open a sheet.
    /// The age in the caption is the CORRECTED age on the day of the weighing —
    /// the one the figure was actually scored at — as a phrase, not whole
    /// months: every weighing in the first month used to read "0 months". Age 0
    /// is "a newborn", which is true of a term birth and of a preterm baby on
    /// its due date alike; "0 days old" is what every fresh install saw.
    private func percentileCard(percentile: Double, badge: String,
                                correctedBirthDate: Date, weighedOn: Date) -> some View {
        let ageDays = Calendar.current.dateComponents([.day], from: correctedBirthDate, to: weighedOn).day ?? 0
        let ageLine = ageDays <= 0
            ? "percentile.by_who_newborn".l
            : String(format: "percentile.by_who_fmt".l, Baby.describeAge(from: correctedBirthDate, to: weighedOn, format: ageFormat.inForce))
        return ExplainerCard(explainer: .percentile) {
            // Both lines describe the WEIGHING. The age is the one the figure
            // was scored at, and the date says which weighing that was —
            // without it "1 month old" reads as a claim about today when the
            // last entry is three weeks back.
            PercentileCard(
                percentile: percentile,
                badge: badge,
                captionLines: [
                    ageLine,
                    String(format: "percentile.as_of_fmt".l, weighedOn.appDayMonth),
                ]
            )
        }
    }

    // MARK: - History
    private var historySection: some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.md) {
            BBSectionHeader(title: "section.measurement_history")

            if entries.isEmpty {
                // The subtitle already says "add your first measurement" and had
                // nothing to press — the same defect as the cards above, so it
                // gets the same button. `EmptyStateView` is shared by four
                // screens and stays untouched; the CTA is stacked under it here,
                // centred to match the card's own alignment.
                VStack(spacing: BBTheme.Spacing.md) {
                    EmptyStateView(
                        icon: "ruler.fill",
                        color: BBTheme.Colors.growth,
                        title: "empty.no_measurements",
                        subtitle: "empty.measurements_hint"
                    )
                    AddWeighingButton()
                }
            } else {
                VStack(spacing: BBTheme.Spacing.sm) {
                    ForEach(entries) { entry in
                        SwipeToDeleteRow(onDelete: { delete(entry) }) {
                            GrowthEntryRow(entry: entry)
                        }
                    }
                }
            }
        }
    }

    private func delete(_ entry: GrowthEntry) {
        modelContext.delete(entry)
        try? modelContext.save()
        refreshGrowthNotifications(excluding: entry)
    }

    /// Re-derives every growth notification from the surviving data. Deleting the
    /// weighing that raised a flag has to take the flag down with it — this app
    /// already had a bug class where a reminder outlived the entry behind it.
    private func refreshGrowthNotifications(excluding removed: GrowthEntry? = nil) {
        guard let baby else { return }
        let surviving = entries.filter { $0.id != removed?.id }
        NotificationManager.shared.onGrowthDataChanged(
            baby: baby,
            entries: surviving,
            isPremium: store.isPremium
        )
    }
}

// MARK: - Weight Chart

/// The baby's weighings on a TIME axis, over the WHO corridor, with a readout
/// that states one weighing in words.
///
/// **Points sit at their age, not at the index of the entry**, and that is
/// what makes the band mean anything: the corridor is a function of age, so
/// points spaced by the order they were recorded would sit over the wrong part
/// of it. The axis is LABELLED in calendar dates — date is corrected birth plus
/// age, so the spacing is identical — because a parent asking "when did the
/// weight jump" thinks in dates, and a preterm parent would otherwise have to
/// decode corrected age off the tick labels. The age goes into the readout.
///
/// **The readout above the plot, not a callout on it.** The latest weighing by
/// default, the nearest one to a tap otherwise. A callout clips at the card's
/// edge and a drag-scrub fights the screen's vertical scroll; a line of text
/// above the chart has neither problem and says something before anyone
/// discovers the tap (DECISIONS 2026-09-23).
///
/// The corridor itself comes from `WHOCorridor`, the same sampler onboarding's
/// showcase sketch draws, so the preview a parent is shown in their third
/// minute is a picture of this chart (DECISIONS 2026-09-21).
///
/// Free for everyone. The percentile card beside it is free, and the showcase
/// page shows this corridor to every parent before they have paid anything —
/// putting it behind the paywall afterwards would make that page a bait.
struct WeightChartView: View {
    /// Already through the engine's door (`[GrowthEntry].weightMeasurements`),
    /// oldest first: weight-bearing and not dated into the future, so the chart
    /// plots exactly what the cards below it score.
    let measurements: [WeightMeasurement]
    /// What the points and the corridor are placed by — corrected, so a
    /// preterm baby's points sit against the reference for the age it would be
    /// at term.
    let correctedBirthDate: Date
    /// The actual birth, which the readout's age is counted from: the same
    /// chronological age the rest of the app prints. Only the geometry is
    /// corrected.
    let birthDate: Date
    let isMale: Bool
    /// WEIGHT-for-age only. Nothing else on this screen is plotted today, but a
    /// caller that ever reuses this shell for height or head circumference must
    /// pass `false`: those are different tables, and drawing a weight corridor
    /// under a length is not an approximation, it is the wrong standard.
    var showsWHOCorridor: Bool = true
    @AppStorage(AgeFormat.key) private var ageFormat = AgeFormat.automatic

    /// The weighing the readout describes; nil means the latest. An index, not
    /// a date: a birth-date correction re-dates every birth-day entry to the
    /// same instant, and a date key could then never reach the second one. The
    /// index does not stay on another weighing: any change to `measurements`
    /// resets it (after at most one frame, since `onChange` runs post-render).
    @State private var selectedIndex: Int?

    /// Chart geometry, computed once per body rather than per mark.
    private struct Frame {
        let xDomain: ClosedRange<Date>
        let spanDays: Int
        let weightRange: ClosedRange<Double>
        let band: [BandPoint]
    }

    private struct BandPoint {
        let date: Date
        let sample: WHOCorridor.Sample
    }

    private func layout() -> Frame? {
        // The x window is the report chart's too, so the two show one stretch.
        guard let window = WeightChartWindow(measurements: measurements, correctedBirthDate: correctedBirthDate),
              let first = measurements.first else { return nil }
        let samples = showsWHOCorridor
            ? WHOCorridor.samples(fromAgeDays: window.lowAgeDays, toAgeDays: window.highAgeDays, isMale: isMale)
            : []

        // The y window spans the baby AND the band, so the corridor is never
        // clipped and the baby's own line keeps its shape inside it.
        var minKg = measurements.map(\.weightKg).min() ?? first.weightKg
        var maxKg = measurements.map(\.weightKg).max() ?? first.weightKg
        for sample in samples {
            minKg = min(minKg, sample.low)
            maxKg = max(maxKg, sample.high)
        }
        // Half a kilo at least: with no band (past two years, or opted out) a
        // single weighing would span 0.1 kg and every tick would print alike.
        if maxKg - minKg < 0.5 {
            let middle = (maxKg + minKg) / 2
            minKg = middle - 0.25
            maxKg = middle + 0.25
        }
        let pad = max((maxKg - minKg) * 0.08, 0.05)
        return Frame(xDomain: window.domain,
                     spanDays: window.spanDays,
                     weightRange: (minKg - pad)...(maxKg + pad),
                     band: samples.map { BandPoint(date: window.date(atAgeDays: $0.ageDays), sample: $0) })
    }

    private var shownIndex: Int? {
        if let selectedIndex, measurements.indices.contains(selectedIndex) { return selectedIndex }
        return measurements.indices.last
    }

    var body: some View {
        VStack(alignment: .leading, spacing: BBTheme.Spacing.sm) {
            if let frame = layout(), let shown = shownIndex {
                readout(measurements[shown])
                chart(frame, shown: shown)
                if !frame.band.isEmpty {
                    WHOCorridorLegend()
                }
            }
        }
        .padding(BBTheme.Spacing.md)
        .background(BBTheme.Colors.surface)
        .cornerRadius(BBTheme.Radius.lg)
        .bbShadow(BBTheme.Shadow.card)
        // A new or deleted weighing returns the readout to the latest one — the
        // weighing the parent just entered is the one they want to see.
        .onChange(of: measurements) { selectedIndex = nil }
    }

    /// "12 сент. · 2 месяца" — the readout's second line, and what VoiceOver
    /// reads for each point.
    private func caption(_ weighing: WeightMeasurement) -> String {
        let ageDays = Calendar.current.dateComponents([.day], from: birthDate, to: weighing.date).day ?? 0
        let age = ageDays <= 0 ? "chart.at_birth".l : Baby.describeAge(from: birthDate, to: weighing.date, format: ageFormat.inForce)
        return weighing.date.appDayMonth + ReportFormat.listSeparator + age
    }

    private func readout(_ weighing: WeightMeasurement) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(Units.kg(weighing.weightKg.appDecimal(2)))
                .font(BBTheme.Typography.scaled(20, relativeTo: .title3, weight: .bold))
                .foregroundStyle(BBTheme.Colors.textPrimary)
            Text(caption(weighing))
                .font(BBTheme.Typography.scaled(13, relativeTo: .footnote, weight: .medium))
                .foregroundStyle(BBTheme.Colors.textSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("growth.weight_chart.readout")
    }

    private func chart(_ frame: Frame, shown: Int) -> some View {
        Chart {
            ForEach(frame.band, id: \.sample.ageDays) { point in
                AreaMark(x: .value("chart.axis.date".l, point.date),
                         yStart: .value("chart.axis.weight".l, point.sample.low),
                         yEnd: .value("chart.axis.weight".l, point.sample.high))
                    .foregroundStyle(BBTheme.Colors.growth.opacity(0.16))
                    .accessibilityHidden(true)
                LineMark(x: .value("chart.axis.date".l, point.date),
                         y: .value("chart.axis.weight".l, point.sample.mid),
                         series: .value("series", "median"))
                    .foregroundStyle(BBTheme.Colors.growth.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    .accessibilityHidden(true)
            }

            RuleMark(x: .value("chart.axis.date".l, measurements[shown].date))
                .foregroundStyle(BBTheme.Colors.textSecondary.opacity(0.35))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                .accessibilityHidden(true)

            ForEach(measurements.indices, id: \.self) { index in
                let weighing = measurements[index]
                LineMark(x: .value("chart.axis.date".l, weighing.date),
                         y: .value("chart.axis.weight".l, weighing.weightKg),
                         series: .value("series", "baby"))
                    .foregroundStyle(BBTheme.Colors.growth)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .accessibilityHidden(true)
            }

            // Points after the line, so no stretch of line is drawn over a dot.
            ForEach(measurements.indices, id: \.self) { index in
                let weighing = measurements[index]
                let isSelected = index == shown
                PointMark(x: .value("chart.axis.date".l, weighing.date),
                          y: .value("chart.axis.weight".l, weighing.weightKg))
                    .symbol {
                        Circle()
                            .fill(BBTheme.Colors.growth)
                            .overlay(Circle().stroke(BBTheme.Colors.surface, lineWidth: 2))
                            .frame(width: isSelected ? 14 : 9, height: isSelected ? 14 : 9)
                    }
                    // Swift Charts merges marks that stand closer than its
                    // element width into one element it words itself («13 Nov
                    // 2023 at 00 to 20 Nov 2023 at 00, 2 values»), and no API
                    // turns that off: the weighings speak from the overlay.
                    .accessibilityHidden(true)
            }
        }
        .chartLegend(.hidden)
        // Padding so a point on either edge is not cut in half by the plot.
        .chartXScale(domain: frame.xDomain, range: .plotDimension(padding: 8))
        .chartYScale(domain: frame.weightRange)
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { value in
                AxisGridLine()
                    .foregroundStyle(BBTheme.Colors.textSecondary.opacity(0.12))
                AxisValueLabel {
                    if let kg = value.as(Double.self) {
                        Text(Units.kg(Self.axisWeight(kg)))
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(BBTheme.Colors.textSecondary)
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { value in
                AxisGridLine()
                    .foregroundStyle(BBTheme.Colors.textSecondary.opacity(0.08))
                // A label starts at its tick, and one too close to the right
                // edge is truncated to "25 д…" rather than moved — so it is
                // left out. The readout already states the latest date.
                if let date = value.as(Date.self), date <= Self.lastLabelledTick(in: frame.xDomain) {
                    AxisValueLabel {
                        Text(Self.tickLabel(date, spanDays: frame.spanDays))
                            .font(.system(size: 11, weight: .medium, design: .rounded))
                            .foregroundStyle(BBTheme.Colors.textSecondary)
                    }
                }
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                ZStack(alignment: .topLeading) {
                    spokenWeighings(proxy: proxy, geometry: geometry)
                    Rectangle()
                        .fill(.clear)
                        .contentShape(Rectangle())
                        .onTapGesture { location in
                            select(nearest: location, shown: shown, proxy: proxy, geometry: geometry)
                        }
                        .accessibilityHidden(true)
                }
            }
        }
        // Only a tap that moves the readout ticks — not the reset after a save.
        .sensoryFeedback(.selection, trigger: selectedIndex) { _, new in new != nil }
        .frame(height: 190)
        .accessibilityIdentifier("growth.weight_chart")
    }

    /// One VoiceOver element per weighing, on its dot, oldest first: every
    /// weighing reads its own date and weight, however close the dots stand.
    /// Below the tap layer, so a tap still reaches the readout's selection.
    @ViewBuilder
    private func spokenWeighings(proxy: ChartProxy, geometry: GeometryProxy) -> some View {
        if let plotFrame = proxy.plotFrame {
            let origin = geometry[plotFrame].origin
            ZStack(alignment: .topLeading) {
                ForEach(measurements.indices, id: \.self) { index in
                    let weighing = measurements[index]
                    if let x = proxy.position(forX: weighing.date),
                       let y = proxy.position(forY: weighing.weightKg) {
                        Color.clear
                            .frame(width: 24, height: 24)
                            .position(x: origin.x + x, y: origin.y + y)
                            .accessibilityElement()
                            .accessibilityLabel(caption(weighing))
                            .accessibilityValue(Units.kg(weighing.weightKg.appDecimal(2)))
                            // Screen order would put a later weighing first
                            // where two share a day; the list's order holds.
                            .accessibilitySortPriority(Double(measurements.count - index))
                    }
                }
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .topLeading)
            .accessibilityElement(children: .contain)
        }
    }

    /// Nearest in SCREEN space, not by date alone: two weighings on one day
    /// stand on one vertical, and only the tap's height can tell them apart.
    private func select(nearest location: CGPoint, shown: Int, proxy: ChartProxy, geometry: GeometryProxy) {
        guard let plotFrame = proxy.plotFrame else { return }
        let origin = geometry[plotFrame].origin
        let tap = CGPoint(x: location.x - origin.x, y: location.y - origin.y)
        func distance(_ weighing: WeightMeasurement) -> CGFloat {
            guard let x = proxy.position(forX: weighing.date),
                  let y = proxy.position(forY: weighing.weightKg) else { return .infinity }
            return hypot(x - tap.x, y - tap.y)
        }
        if let nearest = measurements.indices.min(by: { distance(measurements[$0]) < distance(measurements[$1]) }),
           nearest != shown {
            selectedIndex = nearest
        }
    }

    private static func lastLabelledTick(in domain: ClosedRange<Date>) -> Date {
        let span = domain.upperBound.timeIntervalSince(domain.lowerBound)
        return domain.upperBound.addingTimeInterval(-span * 0.18)
    }

    private static func axisWeight(_ kg: Double) -> String {
        kg.rounded() == kg ? String(Int(kg)) : kg.appDecimal(1)
    }

    /// Day and month while the window is a few months wide; month alone past
    /// that, where four day-precise labels would not fit; month and a
    /// four-digit year for windows near a year and longer, in the language's
    /// order («2026年10月»). Not a two-digit year — "Sep 25" reads as a day.
    private static func tickLabel(_ date: Date, spanDays: Int) -> String {
        let language = LocalizationManager.shared.language
        switch spanDays {
        case ..<120: return date.formatted(language.dateFormat.day().month())
        case ..<330: return date.formatted(language.dateFormat.month())
        default: return LocaleDates.axisMonthYear(date, locale: language.locale)
        }
    }
}

/// One wording for the band, wherever it is drawn. The showcase page carries
/// the identical line, so the parent meets the same sentence twice.
struct WHOCorridorLegend: View {
    var body: some View {
        HStack(spacing: BBTheme.Spacing.xs) {
            RoundedRectangle(cornerRadius: 2)
                .fill(BBTheme.Colors.growth.opacity(0.28))
                .frame(width: 16, height: 8)
            Text("chart.who_corridor".l)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(BBTheme.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Growth Entry Row
/// A weighing in the history, laid out as `BBEventRow`: the date beside the
/// texts while every value and word keeps whole there, else on a line of its
/// own under them, and under at every accessibility size. A fixed date once
/// took the values' room first and cut «4,29 кг» to «4…» on a 320-pt screen.
struct GrowthEntryRow: View {
    let entry: GrowthEntry
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                under
            } else {
                ViewThatFits(in: .horizontal) {
                    beside
                    under
                }
            }
        }
        .padding(BBTheme.Spacing.md)
        .background(BBTheme.Colors.surface)
        .cornerRadius(BBTheme.Radius.md)
        .bbShadow(BBTheme.Shadow.card)
    }

    /// The date on the right. The texts' ideal width is their widest value or
    /// word, so `ViewThatFits` keeps the date here only while none breaks.
    private var beside: some View {
        HStack(spacing: BBTheme.Spacing.md) {
            tile
            WidestWordIdeal {
                VStack(alignment: .leading, spacing: 4) {
                    weightLabel
                    lengthLabel
                    if let head = headText { headLabel(head.oneWordALine) }
                }
                .hidden()
                .accessibilityHidden(true)
                texts
            }
            Spacer()
            dateText.fixedSize()
        }
    }

    /// The date on a line of its own under the texts, which take the row's
    /// whole width.
    private var under: some View {
        HStack(spacing: BBTheme.Spacing.md) {
            tile
            VStack(alignment: .leading, spacing: 4) {
                texts
                dateText
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var tile: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10)
                .fill(BBTheme.Colors.growth.opacity(0.22))
                .frame(width: 44, height: 44)
            Image(systemName: "scalemass.fill")
                .font(.system(size: 18))
                .foregroundStyle(BBTheme.Colors.growth)
                .accessibilityHidden(true)
        }
    }

    /// The values side by side while both fit whole, else one under the other.
    private var texts: some View {
        VStack(alignment: .leading, spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: BBTheme.Spacing.md) {
                    weightLabel
                    lengthLabel
                }
                VStack(alignment: .leading, spacing: 4) {
                    weightLabel
                    lengthLabel
                }
            }
            .foregroundStyle(BBTheme.Colors.textPrimary)
            if let head = headText { headLabel(head) }
        }
    }

    @ViewBuilder private var weightLabel: some View {
        if let w = entry.weightKg {
            valueLabel(Units.kg(w.appDecimal(2)), icon: "scalemass")
        }
    }

    @ViewBuilder private var lengthLabel: some View {
        if let text = Self.lengthText(entry) {
            valueLabel(text, icon: "ruler")
        }
    }

    /// One line at full size: a value is the fact the row is for, so it is
    /// never shrunk or cut, and a number never parts from its unit (ru AX2
    /// once broke «4,0 / 0 кг»). The row's shape makes the room for it.
    private func valueLabel(_ text: String, icon: String) -> some View {
        Label(text, systemImage: icon)
            .font(BBTheme.Typography.scaled(14, relativeTo: .body, weight: .semibold, design: .rounded))
            .fixedSize()
    }

    /// One decimal, as the cards above and the report write it: whole
    /// centimetres read a saved 50.5 as «50 cm» under the card's «50.5 cm».
    static func lengthText(_ entry: GrowthEntry) -> String? {
        entry.heightCm == nil ? nil : entry.heightFormatted
    }

    private var headText: String? {
        entry.headCircumferenceCm.map { String(format: "growth.head_fmt".l, $0.appDecimal(1)) }
    }

    private func headLabel(_ text: String) -> some View {
        Label(text, systemImage: "circle.dotted")
            .font(BBTheme.Typography.scaled(12, relativeTo: .caption1, weight: .regular, design: .rounded))
            .foregroundStyle(BBTheme.Colors.textSecondary)
    }

    private var dateText: some View {
        Text(entry.date.appDayMonth)
            .font(BBTheme.Typography.scaled(13, relativeTo: .footnote, weight: .medium, design: .rounded))
            .foregroundStyle(BBTheme.Colors.textSecondary)
    }
}

// MARK: - Add Growth Sheet
struct AddGrowthSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.reviewPrompt) private var reviewPrompt
    @Query(sort: \GrowthEntry.date, order: .reverse) private var growthEntries: [GrowthEntry]
    @Query(sort: \Baby.createdAt) private var babies: [Baby]
    @Environment(SubscriptionManager.self) private var store
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var weightKg: Double = 3.5
    @State private var heightCm: Double = 50.0
    @State private var headCm: Double = 34.0
    @State private var includeHead: Bool = false
    /// Off by default: most weighings at home have no length, and a required
    /// slider saved last time's height again as a new measurement.
    @State private var includeHeight: Bool = false
    @State private var date = AppClock.now

    private var measurementDatePicker: some View {
        BBLabeledPicker("form.measurement_date".l) { label in
            DatePicker(label, selection: $date, in: dateRange, displayedComponents: .date)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: BBTheme.Spacing.lg) {
                    BBSheetHeading(title: "sheet.new_measurement".l)
                    // Decoration, under the heading from xLarge. At
                    // accessibility sizes it is left out: the figure would
                    // cost about 70 pt of a sheet that already scrolls.
                    if !dynamicTypeSize.isAccessibilitySize {
                        Image(systemName: "ruler.fill")
                            .font(.system(size: 48))
                            .foregroundStyle(BBTheme.Colors.growth)
                            .accessibilityHidden(true)
                    }

                    BBMeasureSlider(
                        title: "form.weight_kg".l,
                        value: $weightKg,
                        range: 1.0...20.0, step: 0.1,
                        display: Units.kg(weightKg.appDecimal(1)),
                        color: BBTheme.Colors.growth,
                        minLabel: Units.kg("1"),
                        maxLabel: Units.kg("20")
                    )

                    BBOptionalMeasureToggle(
                        title: "form.height_cm".l,
                        // The hint key reads «(optional)» in every language.
                        hint: "form.head_optional_hint".l,
                        isOn: $includeHeight,
                        value: $heightCm,
                        range: 30.0...130.0, step: 0.5,
                        // One decimal: the step is 0.5, and «50 cm» hid a saved 50.5.
                        display: Units.cm(heightCm.appDecimal(1)),
                        minLabel: Units.cm("30"),
                        maxLabel: Units.cm("130"),
                        color: BBTheme.Colors.primary
                    )

                    BBOptionalMeasureToggle(
                        title: "form.head_cm".l,
                        hint: "form.head_optional_hint".l,
                        isOn: $includeHead,
                        value: $headCm,
                        range: 25.0...55.0, step: 0.5,
                        display: Units.cm(headCm.appDecimal(1)),
                        minLabel: Units.cm("25"),
                        maxLabel: Units.cm("55"),
                        color: BBTheme.Colors.accent
                    )

                    measurementDatePicker
                        .datePickerStyle(.compact)
                        .tint(BBTheme.Colors.primary)
                        .padding(BBTheme.Spacing.md)
                        .background(BBTheme.Colors.surface)
                        .cornerRadius(BBTheme.Radius.md)
                        .bbShadow(BBTheme.Shadow.card)

                    BBPrimaryButton("button.save".l, icon: "checkmark") { save() }
                }
                .padding(BBTheme.Spacing.md)
            }
            .background(BBTheme.Colors.background.ignoresSafeArea())
            .bbSheetTitle("sheet.new_measurement".l)
            // A selection outside the picker's range renders as an empty field
            // and cannot be corrected by tapping it, so the seed is clamped
            // before it is ever shown rather than trusted to be in range.
            .onAppear {
                let range = dateRange
                date = min(max(date, range.lowerBound), range.upperBound)
                // The sheet opens on the baby's current numbers, not a newborn's:
                // a 6 kg baby offered the 3.5 kg default starts every weighing
                // with a long drag across the slider. Each field seeds from the
                // newest entry that actually has it — a height-only measurement
                // must not reset the weight back to factory. Clamped for the
                // same reason as the date above: a value outside the slider's
                // range must never be the value the slider shows.
                // With no weighing yet, the first one starts from the birth weight.
                if let w = growthEntries.first(where: { $0.weightKg != nil })?.weightKg
                    ?? babies.first?.birthWeightKg {
                    // Snapped to the slider's 0.1 step: «5,3» shown must be 5.3 saved.
                    weightKg = min(max((w * 10).rounded() / 10, 1.0), 20.0)
                }
                if let h = growthEntries.first(where: { $0.heightCm != nil })?.heightCm {
                    heightCm = min(max((h * 2).rounded() / 2, 30.0), 130.0)
                }
                if let hc = growthEntries.first(where: { $0.headCircumferenceCm != nil })?.headCircumferenceCm {
                    headCm = min(max((hc * 2).rounded() / 2, 25.0), 55.0)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    BBBarButton(.cancel) { dismiss() }
                }
            }
        }
    }

    /// Birth to today. A weighing dated into the future is not a typo the app
    /// can absorb: it lands at the end of the history and becomes the newest
    /// half of every pair, so the gain, the nutrition window and the trend all
    /// describe an interval that has not happened yet — the build-13 report was
    /// a September-17 weighing entered in September, which took the gain card
    /// down to its "two measurements needed" hint.
    ///
    /// `min` against today keeps a birth date that has somehow drifted past it —
    /// clock skew, a synced row from a device set wrong — from forming an
    /// inverted range, which traps at runtime rather than misbehaving.
    private var dateRange: ClosedRange<Date> {
        let now = AppClock.now
        let lower = babies.first.map { min($0.birthDate, now) } ?? .distantPast
        return lower...now
    }

    private func save() {
        let isFirst = growthEntries.isEmpty
        let entry = GrowthEntry(
            date: date,
            weightKg: weightKg,
            heightCm: includeHeight ? heightCm : nil,
            headCircumferenceCm: includeHead ? headCm : nil
        )
        entry.baby = babies.first
        modelContext.insert(entry)
        try? modelContext.save()
        if isFirst {
            NotificationManager.shared.onFirstGrowthEntrySaved()
        }
        if let baby = babies.first {
            // The @Query has not necessarily seen the insert yet, so the new
            // entry is passed in explicitly rather than waited for.
            NotificationManager.shared.onGrowthDataChanged(
                baby: baby,
                entries: growthEntries + [entry],
                isPremium: store.isPremium
            )
        }
        reviewPrompt.entrySaved(.growth)
        dismiss()
    }
}
