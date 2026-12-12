import Charts
import SwiftUI

/// One metric of the sleep trends: its name, the period's average over its
/// full days, the baby's line over the usual range for the age, and the
/// band's key. A point that does not show is a gap: the line stops before it
/// and starts again after it, and nothing marks it.
struct BBTrendChart: View {
    let card: SleepTrends.Card
    let period: SleepTrends.Period

    @State private var width: CGFloat = 0

    /// The chart is taller in a column this wide or wider (the card's
    /// content is the column less its two paddings).
    private static let tallColumn: CGFloat = 400
    private var chartHeight: CGFloat {
        width + 2 * BBTheme.Spacing.md >= Self.tallColumn ? 200 : 160
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(TrendText.name(card.metric))
                .font(BBTheme.Typography.scaled(15, relativeTo: .body, weight: .semibold))
                .foregroundStyle(BBTheme.Colors.textPrimary)
                .wordFitTypesetting()
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            figureLine
                .padding(.top, BBTheme.Spacing.xs)
            chart
                .frame(height: chartHeight)
                .padding(.top, BBTheme.Spacing.sm)
            key
                .padding(.top, BBTheme.Spacing.sm)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .bbCard()
    }

    /// The average, then on the same baseline how many full days it holds;
    /// one text, so it wraps between the two and within the count.
    private var figureLine: some View {
        (Text(TrendText.average(card))
            .font(BBTheme.Typography.scaled(17, relativeTo: .body, weight: .semibold).monospacedDigit())
            .foregroundColor(BBTheme.Colors.textPrimary)
         + Text("\u{00A0}")
         + Text(PluralFamily.rhythmTrendsAverageOf.text(card.fullDays))
            .font(BBTheme.Typography.scaled(13, relativeTo: .footnote, weight: .regular))
            .foregroundColor(BBTheme.Colors.textSecondary))
            .wordFitTypesetting()
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: - The chart

    private var chart: some View {
        let scale = TrendScale(card: card)
        let runs = TrendRuns.runs(card.points)
        let band = TrendRuns.band(card.points)
        return Chart {
            ForEach(band, id: \.x) { step in
                AreaMark(x: .value("x", step.x), yStart: .value("low", scale.y(step.low)),
                         yEnd: .value("high", scale.y(step.high)))
                    .interpolationMethod(.stepCenter)
                    .foregroundStyle(BBTheme.Colors.primary.opacity(0.08))
            }
            .accessibilityHidden(true)
            ForEach(["low", "high"], id: \.self) { edge in
                ForEach(band, id: \.x) { step in
                    LineMark(x: .value("x", step.x), y: .value("y", scale.y(edge == "low" ? step.low : step.high)),
                             series: .value("series", edge))
                        .interpolationMethod(.stepCenter)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 3]))
                        .foregroundStyle(BBTheme.Colors.textSecondary)
                }
            }
            .accessibilityHidden(true)
            ForEach(runs, id: \.index) { run in
                ForEach(run.points, id: \.x) { point in
                    LineMark(x: .value("x", point.x), y: .value("y", scale.y(point.value)),
                             series: .value("series", "run\(run.index)"))
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                        .foregroundStyle(BBTheme.Colors.primary)
                    PointMark(x: .value("x", point.x), y: .value("y", scale.y(point.value)))
                        .symbol(.circle)
                        .symbolSize(28)
                        .foregroundStyle(BBTheme.Colors.primary)
                }
            }
            .accessibilityHidden(true)
            // One element a point, the gaps included, in the order on screen.
            ForEach(Array(card.points.enumerated()), id: \.offset) { index, point in
                RuleMark(x: .value("x", index))
                    .foregroundStyle(.clear)
                    .accessibilityLabel(TrendText.pointDate(point))
                    .accessibilityValue(TrendText.pointValue(point, metric: card.metric))
            }
        }
        .chartXScale(domain: -0.5...(Double(card.points.count) - 0.5))
        .chartYScale(domain: scale.domain)
        .chartXAxis {
            AxisMarks(values: TrendText.labelIndices(card.points, period: period)) { value in
                // Centred under its point and never truncated: a label near the
                // trailing edge may run into the y-axis gutter, which is empty
                // at the bottom.
                AxisValueLabel(anchor: .top, collisionResolution: .disabled) {
                    if let index = value.as(Int.self), card.points.indices.contains(index) {
                        Text(TrendText.axisLabel(card.points, at: index, period: period))
                            .font(.system(size: 11, weight: .regular, design: .rounded))
                            .fixedSize()
                            .foregroundStyle(BBTheme.Colors.textSecondary)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: scale.ticks) { value in
                AxisGridLine().foregroundStyle(BBTheme.Colors.textSecondary.opacity(0.06))
                AxisValueLabel {
                    if let tick = value.as(Double.self) {
                        Text(scale.label(tick))
                            .font(.system(size: 11, weight: .regular, design: .rounded))
                            .foregroundStyle(BBTheme.Colors.textSecondary)
                    }
                }
            }
        }
        .accessibilityChartDescriptor(TrendChartDescriptor(card: card, period: period))
    }

    // MARK: - The key

    private var key: some View {
        HStack(alignment: .firstTextBaseline, spacing: BBTheme.Spacing.sm) {
            Canvas { context, size in
                let rect = CGRect(origin: .zero, size: size)
                context.fill(Path(rect), with: .color(BBTheme.Colors.primary.opacity(0.08)))
                var edges = Path()
                edges.move(to: CGPoint(x: 0, y: 0.5))
                edges.addLine(to: CGPoint(x: size.width, y: 0.5))
                edges.move(to: CGPoint(x: 0, y: size.height - 0.5))
                edges.addLine(to: CGPoint(x: size.width, y: size.height - 0.5))
                context.stroke(edges, with: .color(BBTheme.Colors.textSecondary),
                               style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
            .frame(width: 16, height: 10)
            .alignmentGuide(.firstTextBaseline) { $0[.bottom] }
            Text("rhythm.trends.usual_key".l)
                .font(BBTheme.Typography.scaled(13, relativeTo: .footnote, weight: .regular))
                .foregroundStyle(BBTheme.Colors.textSecondary)
                .wordFitTypesetting()
                .fixedSize(horizontal: false, vertical: true)
        }
        // The chart's descriptor names the band.
        .accessibilityHidden(true)
    }
}

// MARK: - The scale

/// The y scale: hours for the durations, a count for naps. It holds the
/// band and every point with room above and below, and reaches 0 only when
/// the data do.
struct TrendScale {
    let metric: SleepTrends.Metric
    let domain: ClosedRange<Double>
    let ticks: [Double]

    init(card: SleepTrends.Card) {
        metric = card.metric
        let unit = card.metric == .naps ? 1.0 : 60.0
        var values = card.points.flatMap { [$0.usual.lowerBound, $0.usual.upperBound] }
        values += card.points.compactMap(\.value)
        let low = (values.min() ?? 0) / unit, high = (values.max() ?? 1) / unit
        let room = max((high - low) * 0.12, 0.25)
        let domain = max(0, low - room)...(high + room)
        self.domain = domain
        // The smallest whole step that keeps three values or fewer.
        let steps: [Double] = card.metric == .naps ? [1, 2, 3, 5] : [1, 2, 3, 4, 6, 12]
        var ticks: [Double] = []
        for step in steps {
            let first = (domain.lowerBound / step).rounded(.up) * step
            ticks = stride(from: first, through: domain.upperBound, by: step).map { $0 }
            if ticks.count <= 3 { break }
        }
        self.ticks = ticks
    }

    /// A value of the metric on this scale.
    func y(_ value: Double) -> Double { metric == .naps ? value : value / 60 }

    func label(_ tick: Double) -> String {
        metric == .naps ? "\(Int(tick))" : String(format: "duration.h_only".l, Int(tick)).gluingNumbersToUnits
    }
}

// MARK: - Runs and the band

enum TrendRuns {
    struct Run {
        var index: Int
        var points: [(x: Int, value: Double)]
    }

    struct Step {
        var x: Double
        var low: Double
        var high: Double
    }

    /// The points that show, split at every gap, so the line never crosses one.
    static func runs(_ points: [SleepTrends.Point]) -> [Run] {
        var runs: [Run] = []
        var current: [(x: Int, value: Double)] = []
        for (x, point) in points.enumerated() {
            if let value = point.value {
                current.append((x, value))
            } else if !current.isEmpty {
                runs.append(Run(index: runs.count, points: current))
                current = []
            }
        }
        if !current.isEmpty { runs.append(Run(index: runs.count, points: current)) }
        return runs
    }

    /// The band at every point, held half a step past both ends so the first
    /// and the last point stand inside it.
    static func band(_ points: [SleepTrends.Point]) -> [Step] {
        guard let first = points.first, let last = points.last else { return [] }
        let steps = points.enumerated().map { Step(x: Double($0), low: $1.usual.lowerBound, high: $1.usual.upperBound) }
        return [Step(x: -0.5, low: first.usual.lowerBound, high: first.usual.upperBound)] + steps
            + [Step(x: Double(points.count) - 0.5, low: last.usual.lowerBound, high: last.usual.upperBound)]
    }
}

// MARK: - The words

/// The words of a trend card, apart from the view so each can be tested.
enum TrendText {
    static func name(_ metric: SleepTrends.Metric) -> String { "rhythm.metric.\(metric.rawValue)".l }

    static func value(_ value: Double, metric: SleepTrends.Metric) -> String {
        metric == .naps ? value.appDecimal(1) : DurationText.minutes(Int(value.rounded()))
    }

    /// The period's average; naps as "Per day: 2.4", label then value.
    static func average(_ card: SleepTrends.Card) -> String {
        card.metric == .naps
            ? String(format: "rhythm.trends.naps_value_fmt".l, card.average.appDecimal(1))
            : DurationText.minutes(Int(card.average.rounded()))
    }

    /// A date in full, a week as its first and last date, a month with its year.
    static func pointDate(_ point: SleepTrends.Point,
                          language: SupportedLanguage = LocalizationManager.shared.language) -> String {
        switch point.span {
        case .day:
            return RhythmDayText.fullDate(point.start, language: language)
        case .week:
            let style = language.dateFormat.day().month(.abbreviated)
            return "\(point.start.formatted(style)) – \(point.last.formatted(style))"
        case .month:
            var style = language.dateFormat.month(.wide).year()
            style.capitalizationContext = .standalone
            return point.start.formatted(style)
        }
    }

    /// The figure, or why the point has none: a day not logged in full, or a
    /// week or month with too few full days.
    static func pointValue(_ point: SleepTrends.Point, metric: SleepTrends.Metric) -> String {
        if let value = point.value { return Self.value(value, metric: metric) }
        return point.span == .day ? "rhythm.trends.point_not_full_a11y".l : "rhythm.trends.point_too_few_a11y".l
    }

    /// The points that carry an x label: every one in a week and a year, every
    /// 7th in a month, and in six months the first week of each month.
    static func labelIndices(_ points: [SleepTrends.Point], period: SleepTrends.Period,
                             calendar: Calendar = .current) -> [Int] {
        switch period {
        case .week, .year:
            return Array(points.indices)
        case .month:
            return points.indices.filter { $0 % 7 == 0 }
        case .sixMonths:
            return points.indices.filter { index in
                index > 0 && calendar.component(.month, from: points[index].start)
                    != calendar.component(.month, from: points[index - 1].start)
            }
        }
    }

    static func axisLabel(_ points: [SleepTrends.Point], at index: Int, period: SleepTrends.Period,
                          language: SupportedLanguage = LocalizationManager.shared.language) -> String {
        let date = points[index].start
        switch period {
        case .week: return date.formatted(language.dateFormat.weekday(.narrow))
        case .month: return date.formatted(language.dateFormat.day())
        case .sixMonths:
            var style = language.dateFormat.month(.abbreviated)
            style.capitalizationContext = .standalone
            return date.formatted(style)
        case .year:
            var style = language.dateFormat.month(.narrow)
            style.capitalizationContext = .standalone
            return date.formatted(style)
        }
    }
}

// MARK: - Audio Graph

/// Two series for VoiceOver's Audio Graph: the baby's metric, and the usual
/// range for the age by its middle.
struct TrendChartDescriptor: AXChartDescriptorRepresentable {
    let card: SleepTrends.Card
    let period: SleepTrends.Period

    func makeChartDescriptor() -> AXChartDescriptor {
        let labels = card.points.map { TrendText.pointDate($0) }
        let scale = TrendScale(card: card)
        let metric = card.metric
        let xAxis = AXCategoricalDataAxisDescriptor(title: "rhythm.trends.name".l, categoryOrder: labels)
        let yAxis = AXNumericDataAxisDescriptor(title: TrendText.name(metric), range: scale.domain,
                                                gridlinePositions: scale.ticks) { value in
            TrendText.value(metric == .naps ? value : value * 60, metric: metric)
        }
        let baby = AXDataSeriesDescriptor(
            name: TrendText.name(metric), isContinuous: true,
            dataPoints: zip(labels, card.points).map { label, point in
                AXDataPoint(x: label, y: point.value.map(scale.y),
                            label: TrendText.pointValue(point, metric: metric))
            })
        let usual = AXDataSeriesDescriptor(
            name: "rhythm.trends.usual_key".l, isContinuous: true,
            dataPoints: zip(labels, card.points).map { label, point in
                AXDataPoint(x: label, y: scale.y((point.usual.lowerBound + point.usual.upperBound) / 2),
                            label: "\(TrendText.value(point.usual.lowerBound, metric: metric)) – "
                                + TrendText.value(point.usual.upperBound, metric: metric))
            })
        return AXChartDescriptor(title: TrendText.name(metric), summary: TrendText.average(card),
                                 xAxis: xAxis, yAxis: yAxis, additionalAxes: [], series: [baby, usual])
    }

    func updateChartDescriptor(_ descriptor: AXChartDescriptor) {}
}
