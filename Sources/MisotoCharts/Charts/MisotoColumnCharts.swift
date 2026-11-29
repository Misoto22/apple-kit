import MisotoLayout
import MisotoMotion
import MisotoTheme
import SwiftUI

/// One bucket of a measured rate: its lowest, average and highest reading, or a gap where nothing was measured.
public struct ChartReading: Hashable, Sendable {
    /// The bucket's name on the axis and in the callout: "Sep 16".
    public var label: String
    public var low: Double
    public var average: Double
    public var high: Double
    /// False for a bucket nobody measured: a gap in the band, never a zero.
    public var isMeasured: Bool

    public init(_ label: String, low: Double, average: Double, high: Double) {
        self.label = label
        // A reading whose ends arrive swapped is still a range.
        self.low = min(low, high)
        self.average = average
        self.high = max(low, high)
        self.isMeasured = low.isFinite && high.isFinite && average.isFinite
    }

    /// A bucket with no reading.
    public init(gap label: String) {
        self.label = label
        self.low = 0
        self.average = 0
        self.high = 0
        self.isMeasured = false
    }
}

/// A measured rate over time as the band between each bucket's lowest and highest reading, with the average as a
/// line through it: a resting heart rate by day, a body mass by week. A rate is not a volume (it has no total
/// and does not start at zero), so its scale is fitted to its readings, the window's mean is a dashed rule, and
/// the highest and the lowest reading are named where they happened.
///
/// A bucket nobody measured is a gap in both the band and the line. The band draws on from the leading edge; a
/// tap or a scrub reads one bucket's three figures on the line above.
public struct MisotoRangeBand: View {
    private let readings: [ChartReading]
    private let showsMean: Bool
    private let showsExtremes: Bool
    private let bandName: String?
    private let averageName: String?
    private let valueAxis: ChartValueAxis
    private let axisCandidates: [Int]?
    private let color: Color?
    private let format: ChartValueFormat
    private let height: CGFloat
    private let title: String?

    @ChartSelectionState private var selected: Int?
    @Environment(\.misotoTheme) private var theme
    @Environment(\.chartPalette) private var palette
    @Environment(\.locale) private var locale
    @ReduceMotion private var reduceMotion
    @ScaledMetric(relativeTo: .caption) private var swatch: CGFloat = 8

    /// - Parameters:
    ///   - showsMean: Rules the mean of the buckets' averages across the plot and states it beneath.
    ///   - showsExtremes: Prints the highest and the lowest reading beside the points they were taken at.
    ///   - bandName: What the band is, in a key under the plot beside a sample of it ("Lowest to highest");
    ///     nil draws no key for it.
    ///   - averageName: What the line is, in the same key ("Daily average"); nil draws no key for it.
    ///   - valueAxis: Where the value ticks stand: `.leading` puts a rate's scale where its reader looks first.
    ///   - axisCandidates: The buckets allowed to carry a label under the plot (every seventh day); nil offers
    ///     every one.
    ///   - title: What VoiceOver calls the chart. It is spoken, not drawn.
    public init(
        _ readings: [ChartReading],
        showsMean: Bool = true,
        showsExtremes: Bool = true,
        bandName: String? = nil,
        averageName: String? = nil,
        valueAxis: ChartValueAxis = .trailing,
        axisCandidates: [Int]? = nil,
        color: Color? = nil,
        format: ChartValueFormat = .number,
        height: CGFloat = 140,
        title: String? = nil,
        selection: Binding<Int?>? = nil
    ) {
        self.readings = readings
        self.showsMean = showsMean
        self.showsExtremes = showsExtremes
        self.bandName = bandName
        self.averageName = averageName
        self.valueAxis = valueAxis
        self.axisCandidates = axisCandidates
        self.color = color
        self.format = format
        self.height = height
        self.title = title
        self._selected = ChartSelectionState(selection)
    }

    private var measured: [ChartReading] { readings.filter(\.isMeasured) }
    private var current: Int? { ChartSelectionRules.valid(selected, count: readings.count) }

    private var scale: ChartScale {
        .nice(measured.flatMap { [$0.low, $0.high, $0.average] }, target: 3, includesZero: false)
    }

    /// The mean of the buckets' averages: the rule through the band.
    private var mean: Double? {
        let averages = measured.map(\.average)
        guard showsMean, averages.count > 1 else { return nil }
        return averages.reduce(0, +) / Double(averages.count)
    }

    private func reading(_ index: Int) -> String {
        let reading = readings[index]
        guard reading.isMeasured else { return ChartCallout.line(reading.label, MisotoChartStrings.noReading(locale)) }
        return ChartCallout.line(
            reading.label,
            "\(format(reading.low)) – \(format(reading.high)) · \(MisotoChartStrings.average(locale)) \(format(reading.average))"
        )
    }

    public var body: some View {
        let ink = ChartInk(theme: theme, palette: palette)
        let tint = ink.series(0, explicit: color)
        let scale = scale
        let live = [readings.map(\.low), readings.map(\.average), readings.map(\.high)]
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            ChartEntrance { progress in
                CartesianFrame(
                    scale: scale,
                    tickFormat: format,
                    categories: measured.isEmpty ? [] : readings.map(\.label),
                    slots: .edges,
                    height: height,
                    reservesValueRow: showsExtremes,
                    axis: axisCandidates.map { CartesianAxis(labels: readings.map(\.label), slots: .edges, candidates: $0) },
                    valueAxis: valueAxis,
                    callout: current.map(reading),
                    selected: current,
                    select: { _selected.set($0, by: $1) }
                ) { rect in
                    AnimatedValues(live, scale: scale) { values in
                        Canvas { context, _ in
                            draw(context, in: rect, values: values, scale: scale, tint: tint, ink: ink, progress: progress)
                        }
                    }
                    .chartDataAnimation(live, reduceMotion: reduceMotion)
                }
            }
            if bandName != nil || averageName != nil {
                // The band, the line and the dashed rule, each beside a sample of itself.
                FlowLayout(spacing: theme.spacing.md, lineSpacing: theme.spacing.xs) {
                    if let bandName {
                        key(bandName) {
                            RoundedRectangle(cornerRadius: theme.radii.small / 4, style: .continuous)
                                .fill(tint.opacity(ChartMetrics.areaOpacity))
                                .frame(width: swatch * 2, height: swatch)
                        }
                    }
                    if let averageName {
                        key(averageName) {
                            Capsule().fill(tint).frame(width: swatch * 2, height: ChartMetrics.lineWidth)
                        }
                    }
                    if let mean {
                        ChartRuleKey(name: MisotoChartStrings.average(locale), value: format(mean), fills: false)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            } else if let mean {
                ChartRuleKey(name: MisotoChartStrings.average(locale), value: format(mean))
            }
        }
        .chartSelectionHaptic(_selected.taps)
        .chartAccessibility(
            ChartDescription(
                title: title,
                categories: readings.map(\.label),
                series: [
                    .init(name: averageName ?? MisotoChartStrings.average(locale), values: readings.map { $0.isMeasured ? $0.average : nil }, isContinuous: true),
                    .init(name: "", values: readings.map { $0.isMeasured ? $0.high : nil }, isContinuous: true),
                    .init(name: "", values: readings.map { $0.isMeasured ? $0.low : nil }, isContinuous: true),
                ],
                format: format
            ),
            reading: current.map(reading),
            count: readings.count,
            selection: { current },
            select: { selected = $0 }
        )
    }

    private func key(_ name: String, @ViewBuilder swatch: () -> some View) -> some View {
        HStack(spacing: theme.spacing.xs) {
            swatch()
            Text(verbatim: name)
                .font(theme.typography.caption.font)
                .foregroundStyle(theme.colors.secondaryInk)
                .lineLimit(1)
        }
    }

    private func draw(
        _ context: GraphicsContext,
        in rect: CGRect,
        values: [[Double]],
        scale: ChartScale,
        tint: Color,
        ink: ChartInk,
        progress: CGFloat
    ) {
        guard progress > 0, values.count == 3 else { return }
        let lows = ChartPath.points(values[0], scale: scale, slots: .edges, in: rect)
        let averages = ChartPath.points(values[1], scale: scale, slots: .edges, in: rect)
        let highs = ChartPath.points(values[2], scale: scale, slots: .edges, in: rect)
        if let mean {
            let y = scale.y(mean, in: rect)
            var rule = Path()
            rule.move(to: CGPoint(x: rect.minX, y: y))
            rule.addLine(to: CGPoint(x: rect.maxX, y: y))
            context.stroke(rule, with: .color(ink.baseline), style: StrokeStyle(lineWidth: ink.hairline * 2, dash: ChartMetrics.dash))
        }
        if let current, averages.indices.contains(current) {
            var rule = Path()
            rule.move(to: CGPoint(x: averages[current].x, y: rect.minY))
            rule.addLine(to: CGPoint(x: averages[current].x, y: rect.maxY))
            context.stroke(rule, with: .color(ink.baseline), lineWidth: ink.hairline)
        }
        let bleed = ChartMetrics.glowRadius * 2
        var revealed = context
        revealed.clip(to: Path(CGRect(
            x: rect.minX - bleed,
            y: rect.minY - bleed * 2,
            width: (rect.width + 2 * bleed) * progress,
            height: rect.height + 4 * bleed
        )))
        for run in RangeBandLayout.runs(readings.map(\.isMeasured)) where run.upperBound <= averages.count {
            if run.count > 1 {
                revealed.fill(
                    ChartPath.band(top: Array(highs[run]), bottom: Array(lows[run]), interpolation: .smooth),
                    with: .color(tint.opacity(ChartMetrics.areaOpacity))
                )
                revealed.stroke(ChartPath.line(Array(averages[run]), interpolation: .smooth), color: tint, style: .solid)
            } else {
                // One reading between two gaps: its range as a bar, its average as a point.
                var bar = Path()
                bar.move(to: lows[run.lowerBound])
                bar.addLine(to: highs[run.lowerBound])
                revealed.stroke(
                    bar,
                    with: .color(tint.opacity(ChartMetrics.areaOpacity)),
                    style: StrokeStyle(lineWidth: ChartMetrics.trackHeight, lineCap: .round)
                )
                revealed.fill(CartesianMarks.dot(averages[run.lowerBound], radius: ChartMetrics.dotRadius), with: .color(tint))
            }
        }
        let measuredLows = readings.map { $0.isMeasured ? $0.low : nil }
        let measuredHighs = readings.map { $0.isMeasured ? $0.high : nil }
        if showsExtremes, current == nil, let extremes = RangeBandLayout.extremes(lows: measuredLows, highs: measuredHighs) {
            let labels = CartesianMarks.ValueLabels(format: format, font: ink.valueFont, color: ink.value)
            CartesianMarks.figure(revealed, format(readings[extremes.high].high), at: highs[extremes.high], above: true, in: rect, labels: labels)
            CartesianMarks.figure(revealed, format(readings[extremes.low].low), at: lows[extremes.low], above: false, in: rect, labels: labels)
        }
        if let current, readings[current].isMeasured {
            for point in [lows[current], highs[current]] {
                revealed.ring(at: point, radius: ChartMetrics.dotRadius, color: tint, lineWidth: ChartMetrics.lineWidth * 0.75)
            }
            revealed.ring(at: averages[current], radius: ChartMetrics.selectedDotRadius, color: tint)
        }
    }
}

/// What a dashed rule across a plot stands for, with its value: "Average 58 bpm".
struct ChartRuleKey: View {
    let name: String
    let value: String
    /// Whether the key takes the whole row; off when it shares one with another key.
    var fills = true

    @Environment(\.misotoTheme) private var theme
    @ScaledMetric(relativeTo: .caption) private var swatch: CGFloat = 16

    var body: some View {
        HStack(spacing: theme.spacing.xs) {
            Canvas { context, size in
                var rule = Path()
                rule.move(to: CGPoint(x: 0, y: size.height / 2))
                rule.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                context.stroke(rule, with: .color(theme.colors.tertiaryInk), style: StrokeStyle(lineWidth: theme.elevation.strokeWidth * 2, dash: ChartMetrics.dash))
            }
            .frame(width: swatch, height: swatch / 2)
            Text(verbatim: name)
                .font(theme.typography.caption.font)
                .foregroundStyle(theme.colors.secondaryInk)
            Text(verbatim: value)
                .font(theme.typography.caption.font.monospacedDigit().weight(.medium))
                .foregroundStyle(theme.colors.ink)
        }
        .frame(maxWidth: fills ? .infinity : nil, alignment: .leading)
        .accessibilityHidden(true)
    }
}

/// One bucket of ``MisotoShareChart``: the subject's count in it, and everything's.
public struct ChartShare: Hashable, Sendable {
    /// The bucket's name on the axis and in the callout: "Mar".
    public var label: String
    /// The subject's count.
    public var count: Double
    /// The whole the count is a share of.
    public var whole: Double

    public init(_ label: String, count: Double, of whole: Double) {
        self.label = label
        self.count = count
        self.whole = whole
    }

    /// The count as a share of the whole, 0 to 1; nil where the whole is nothing.
    public var share: Double? { ShareScale.share(count: count, whole: whole) }
}

/// What the columns of ``MisotoShareChart`` are drawn in.
public enum ChartShareColumns: Sendable, Hashable {
    /// The palette's second colour: the default.
    case series
    /// The theme's ink a long step back, whatever the palette: the columns stand behind the line, which then
    /// reads over them without a palette made for this one chart.
    case quiet
    /// The caller's own colour.
    case color(Color)
}

/// A subject's count in each bucket as columns, and its share of the whole as a line over them: an artist's plays
/// by month, and what part of all the month's listening they were. The two answer different questions, and a
/// month of heavy listening to everything makes the first rise while the second falls.
///
/// Two scales, and both are printed: counts down the leading edge, the share as a percentage down the trailing
/// one, ruled at the same three heights. The key under the plot names each mark on the side its scale is
/// printed. The bucket where the share peaked carries its figure. A bucket whose whole is nothing has a column
/// of nothing and a gap in the line.
public struct MisotoShareChart: View {
    private let buckets: [ChartShare]
    private let countTitle: String
    private let shareTitle: String
    private let columns: ChartShareColumns
    private let format: ChartValueFormat
    private let height: CGFloat
    private let title: String?

    @ChartSelectionState private var selected: Int?
    @Environment(\.misotoTheme) private var theme
    @Environment(\.chartPalette) private var palette
    @ReduceMotion private var reduceMotion
    @ScaledMetric(relativeTo: .caption) private var swatch: CGFloat = 8

    private static let percent = ChartValueFormat { $0.formatted(.percent.precision(.fractionLength(0...1))) }

    /// - Parameters:
    ///   - countTitle: What the columns are, in the key: "Plays".
    ///   - shareTitle: What the line is, in the key: "Share of all listening".
    ///   - columns: What the columns are drawn in. `.quiet` sets them back in a pale ink of their own, so the
    ///     line reads over them under any palette.
    ///   - format: How a count reads, with its unit.
    ///   - title: What VoiceOver calls the chart. It is spoken, not drawn.
    public init(
        _ buckets: [ChartShare],
        countTitle: String,
        shareTitle: String,
        columns: ChartShareColumns = .series,
        format: ChartValueFormat = .number,
        height: CGFloat = 140,
        title: String? = nil,
        selection: Binding<Int?>? = nil
    ) {
        self.buckets = buckets
        self.countTitle = countTitle
        self.shareTitle = shareTitle
        self.columns = columns
        self.format = format
        self.height = height
        self.title = title
        self._selected = ChartSelectionState(selection)
    }

    private var current: Int? { ChartSelectionRules.valid(selected, count: buckets.count) }
    private var scales: ShareScale { ShareScale(counts: buckets.map(\.count), shares: buckets.map(\.share)) }

    /// The bucket where the share was highest, when two buckets differ.
    private var peak: Int? {
        let shares = buckets.indices.compactMap { index in buckets[index].share.map { (index, $0) } }
        guard let high = shares.max(by: { $0.1 < $1.1 }), let low = shares.min(by: { $0.1 < $1.1 }), high.1 > low.1 else { return nil }
        return high.0
    }

    private func reading(_ index: Int) -> String {
        let bucket = buckets[index]
        let parts = [format(bucket.count)] + (bucket.share.map { [Self.percent($0)] } ?? [])
        return ChartCallout.line(bucket.label, parts.joined(separator: " · "))
    }

    public var body: some View {
        let ink = ChartInk(theme: theme, palette: palette)
        // The line is the point of the chart and takes the first colour; the columns stand behind it.
        let lineColor = ink.series(0)
        let columnColor: Color = switch columns {
        case .series: ink.series(1)
        case .quiet: theme.colors.ink.opacity(ChartMetrics.thirdTone)
        case .color(let color): color
        }
        let scales = scales
        let live = [buckets.map(\.count), buckets.map { $0.share ?? 0 }]
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            ChartEntrance { progress in
                CartesianFrame(
                    scale: scales.shares,
                    tickFormat: Self.percent,
                    categories: buckets.map(\.label),
                    slots: .bands,
                    height: height,
                    reservesValueRow: true,
                    leadingScale: (scales.counts, format),
                    callout: current.map(reading),
                    selected: current,
                    select: { _selected.set($0, by: $1) }
                ) { rect in
                    AnimatedValues(live, scales: [scales.counts, scales.shares]) { values in
                        Canvas { context, _ in
                            CartesianMarks.bars(
                                context,
                                in: rect,
                                values: [values.first ?? []],
                                colors: [columnColor],
                                arrangement: .grouped,
                                scale: scales.counts,
                                fill: .solid,
                                radius: theme.radii.small / 2,
                                progress: progress,
                                selected: current,
                                labels: nil
                            )
                            line(context, in: rect, shares: values.last ?? [], scale: scales.shares, color: lineColor, ink: ink, progress: progress)
                        }
                    }
                    .chartDataAnimation(live, reduceMotion: reduceMotion)
                }
            }
            // Each mark is named on the side its scale is printed; when the two names cannot share a line, one
            // under the other in the same order.
            let countKey = key(countTitle) {
                RoundedRectangle(cornerRadius: theme.radii.small / 4, style: .continuous).fill(columnColor).frame(width: swatch, height: swatch)
            }
            let shareKey = key(shareTitle) {
                Capsule().fill(lineColor).frame(width: swatch * 2, height: ChartMetrics.lineWidth)
            }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: theme.spacing.md) {
                    countKey.fixedSize()
                    Spacer(minLength: 0)
                    shareKey.fixedSize()
                }
                VStack(alignment: .leading, spacing: theme.spacing.xs) {
                    countKey
                    shareKey
                }
            }
            .accessibilityHidden(true)
        }
        .chartSelectionHaptic(_selected.taps)
        .chartAccessibility(
            ChartDescription(
                title: title,
                categories: buckets.map(\.label),
                series: [.init(name: countTitle, values: buckets.map(\.count))],
                format: format
            ),
            reading: current.map(reading),
            count: buckets.count,
            selection: { current },
            select: { selected = $0 }
        )
    }

    private func key(_ name: String, @ViewBuilder swatch: () -> some View) -> some View {
        HStack(spacing: theme.spacing.xs) {
            swatch()
            Text(verbatim: name)
                .font(theme.typography.caption.font)
                .foregroundStyle(theme.colors.secondaryInk)
                .lineLimit(2)
        }
    }

    private func line(
        _ context: GraphicsContext,
        in rect: CGRect,
        shares: [Double],
        scale: ChartScale,
        color: Color,
        ink: ChartInk,
        progress: CGFloat
    ) {
        guard progress > 0 else { return }
        let points = ChartPath.points(shares, scale: scale, slots: .bands, in: rect)
        let bleed = ChartMetrics.glowRadius * 2
        var revealed = context
        revealed.clip(to: Path(CGRect(
            x: rect.minX - bleed,
            y: rect.minY - bleed * 2,
            width: (rect.width + 2 * bleed) * progress,
            height: rect.height + 4 * bleed
        )))
        for run in RangeBandLayout.runs(buckets.map { $0.share != nil }) where run.upperBound <= points.count {
            if run.count > 1 {
                revealed.stroke(ChartPath.line(Array(points[run]), interpolation: .linear), color: color, style: .solid)
            }
            for index in run {
                revealed.fill(CartesianMarks.dot(points[index], radius: ChartMetrics.dotRadius), with: .color(color))
            }
        }
        if let peak, current == nil, points.indices.contains(peak), let share = buckets[peak].share {
            // Where the share peaked is the chart's one emphasised mark: its dot and its figure take the accent.
            if let accent = palette?.accent {
                revealed.fill(CartesianMarks.dot(points[peak], radius: ChartMetrics.dotRadius), with: .color(accent))
            }
            let text = Self.percent(share)
            let width = revealed.measure(text, font: ink.valueFont).width
            let x = min(max(points[peak].x, rect.minX + width / 2), rect.maxX - width / 2)
            revealed.label(text, at: CGPoint(x: x, y: points[peak].y - ChartMetrics.dotRadius - 3), anchor: .bottom, font: ink.valueFont, color: ink.accentText(ink.value))
        }
        if let current, points.indices.contains(current), buckets[current].share != nil {
            revealed.ring(at: points[current], radius: ChartMetrics.selectedDotRadius, color: color)
        }
    }
}

/// A quantity through the day as one column per hour over the day's own axis: when the owner comes to a place,
/// when the commits land. The busiest hour is drawn in full ink with its value printed on it and the rest stand
/// a step back, so the shape of the day and its peak are read before any row names them;
/// `00 · 06 · 12 · 18 · 24` runs underneath on the hours' boundaries.
///
/// Columns rather than a line: an hour's value covers that hour and nothing between two hours, and a line through
/// mostly-empty hours draws slopes the data does not have. The columns grow from the floor; a tap or a scrub
/// names one hour.
public struct MisotoHourColumns: View {
    private let values: [Double]
    private let color: Color?
    private let format: ChartValueFormat
    private let height: CGFloat
    private let title: String?

    @ChartSelectionState private var selected: Int?
    @Environment(\.misotoTheme) private var theme
    @Environment(\.chartPalette) private var palette
    @ReduceMotion private var reduceMotion

    /// - Parameters:
    ///   - values: One value per hour, midnight first. Twenty-four make a day; a shorter run is a day so far.
    ///   - title: What VoiceOver calls the chart. It is spoken, not drawn.
    public init(
        _ values: [Double],
        color: Color? = nil,
        format: ChartValueFormat = .number,
        height: CGFloat = 96,
        title: String? = nil,
        selection: Binding<Int?>? = nil
    ) {
        // The plot is a whole day wide even when the day is not over yet.
        let day = Array(values.prefix(HourAxis.hours))
        self.values = day + Array(repeating: 0, count: HourAxis.hours - day.count)
        self.color = color
        self.format = format
        self.height = height
        self.title = title
        self._selected = ChartSelectionState(selection)
    }

    private var current: Int? { ChartSelectionRules.valid(selected, count: values.count) }

    /// The busiest hour, when any hour has something in it.
    private var peak: Int? {
        guard let top = values.filter(\.isFinite).max(), top > 0 else { return nil }
        return values.firstIndex(of: top)
    }

    private func reading(_ index: Int) -> String {
        ChartCallout.line(HourAxis.window(index), format(values[index]))
    }

    public var body: some View {
        let ink = ChartInk(theme: theme, palette: palette)
        let tint = ink.series(0, explicit: color)
        let scale = ChartScale.nice(values, target: 2)
        let peak = peak
        ChartEntrance { progress in
            CartesianFrame(
                scale: scale,
                tickFormat: format,
                categories: values.indices.map(HourAxis.window),
                slots: .bands,
                height: height,
                reservesValueRow: true,
                // One label per hour boundary, so the tick at 24 lands on the day's closing edge.
                axis: CartesianAxis(
                    labels: (0...HourAxis.hours).map(HourAxis.label),
                    slots: .edges,
                    candidates: HourAxis.ticks
                ),
                callout: current.map(reading),
                selected: current,
                select: { _selected.set($0, by: $1) }
            ) { rect in
                AnimatedValues([values], scale: scale) { live in
                    Canvas { context, _ in
                        CartesianMarks.bars(
                            context,
                            in: rect,
                            values: live,
                            colors: [tint],
                            arrangement: .grouped,
                            scale: scale,
                            fill: .solid,
                            radius: theme.radii.small / 4,
                            progress: progress,
                            selected: current,
                            labels: .init(
                                format: format,
                                font: ink.valueFont,
                                color: ink.value,
                                only: Set([peak].compactMap { $0 }),
                                accent: ink.accentText(ink.value)
                            ),
                            emphasis: ChartEmphasis(highlighted: Set([peak].compactMap { $0 })),
                            accent: palette?.accent
                        )
                    }
                }
                .chartDataAnimation([values], reduceMotion: reduceMotion)
            }
        }
        .chartSelectionHaptic(_selected.taps)
        .chartAccessibility(
            ChartDescription(title: title, categories: values.indices.map(HourAxis.window), values: values, format: format),
            reading: current.map(reading),
            count: values.count,
            selection: { current },
            select: { selected = $0 }
        )
    }
}

/// How far each of a few like things stands from their own average, as columns rising above a mean line or
/// hanging below it: the months of a pooled year, the days of a week.
///
/// Twelve months of walking differ by a fifth; drawn from zero those are twelve bars of one height. Measured from
/// the mean, the same figures are a shape read at a glance: which stand above, which below, and by how much. The
/// highest column is drawn in full ink; the scale beside the plot and the figures on the columns are percentages
/// of the mean, which is stated beneath.
public struct MisotoDeviationChart: View {
    private let categories: [String]
    private let deviations: [Double]
    private let values: [Double]?
    private let mean: Double?
    private let calloutLabels: [String]?
    private let axisLabels: ChartAxisLabels
    private let color: Color?
    private let format: ChartValueFormat
    private let height: CGFloat
    private let title: String?

    @ChartSelectionState private var selected: Int?
    @Environment(\.misotoTheme) private var theme
    @Environment(\.chartPalette) private var palette
    @Environment(\.locale) private var locale
    @ReduceMotion private var reduceMotion

    /// Up to this many columns each carry their figure; more, and only the peak and the trough do.
    private static let labelledAll = 7

    static let signedPercent = ChartValueFormat {
        $0.formatted(.percent.precision(.fractionLength(0)).sign(strategy: .always(includingZero: false)))
    }

    /// Columns about the mean of `values`.
    ///
    /// - Parameters:
    ///   - calloutLabels: Each category's name in the callout and to VoiceOver, when the name under the column
    ///     is an abbreviation ("10" under the column, "October" above the plot); nil says `categories`.
    ///   - axisLabels: `.packed` prints every category label that physically fits, so twelve months each keep
    ///     theirs; the default thins them to an even stride.
    ///   - format: How a value and the mean read, with their unit.
    ///   - title: What VoiceOver calls the chart. It is spoken, not drawn.
    public init(
        categories: [String],
        values: [Double],
        calloutLabels: [String]? = nil,
        axisLabels: ChartAxisLabels = .spaced,
        color: Color? = nil,
        format: ChartValueFormat = .number,
        height: CGFloat = 140,
        title: String? = nil,
        selection: Binding<Int?>? = nil
    ) {
        let mean = Self.mean(values)
        self.categories = categories
        self.deviations = Self.deviations(values, mean: mean)
        self.values = values
        self.mean = mean
        self.calloutLabels = calloutLabels
        self.axisLabels = axisLabels
        self.color = color
        self.format = format
        self.height = height
        self.title = title
        self._selected = ChartSelectionState(selection)
    }

    /// Columns from distances the caller has already measured, each a share of its own reference: 0.12 is 12%
    /// above. For a mean the chart cannot compute itself, such as one weighted by the days in each month.
    public init(
        categories: [String],
        deviations: [Double],
        calloutLabels: [String]? = nil,
        axisLabels: ChartAxisLabels = .spaced,
        color: Color? = nil,
        height: CGFloat = 140,
        title: String? = nil,
        selection: Binding<Int?>? = nil
    ) {
        self.categories = categories
        self.deviations = deviations.map { $0.isFinite ? $0 : 0 }
        self.values = nil
        self.mean = nil
        self.calloutLabels = calloutLabels
        self.axisLabels = axisLabels
        self.color = color
        self.format = Self.signedPercent
        self.height = height
        self.title = title
        self._selected = ChartSelectionState(selection)
    }

    nonisolated static func mean(_ values: [Double]) -> Double {
        let finite = values.filter(\.isFinite)
        return finite.isEmpty ? 0 : finite.reduce(0, +) / Double(finite.count)
    }

    /// Each value's distance from `mean` as a share of it; nothing when the mean is nothing.
    nonisolated static func deviations(_ values: [Double], mean: Double) -> [Double] {
        values.map { $0.isFinite && mean != 0 ? ($0 - mean) / abs(mean) : 0 }
    }

    private var current: Int? { ChartSelectionRules.valid(selected, count: categories.count) }

    /// The categories as the callout and VoiceOver name them.
    private var names: [String] {
        guard let calloutLabels else { return categories }
        return categories.indices.map { calloutLabels.indices.contains($0) ? calloutLabels[$0] : categories[$0] }
    }

    private func reading(_ index: Int) -> String {
        let deviation = Self.signedPercent(deviations.indices.contains(index) ? deviations[index] : 0)
        guard let values, values.indices.contains(index) else { return ChartCallout.line(names[index], deviation) }
        return ChartCallout.line(names[index], "\(format(values[index])) · \(deviation)")
    }

    public var body: some View {
        let ink = ChartInk(theme: theme, palette: palette)
        let tint = ink.series(0, explicit: color)
        let scale = ChartScale.nice(deviations, target: 2)
        let peak = deviations.indices.max { deviations[$0] < deviations[$1] }
        let trough = deviations.indices.min { deviations[$0] < deviations[$1] }
        let differs = (deviations.max() ?? 0) > (deviations.min() ?? 0)
        let labelled: Set<Int>? = deviations.count > Self.labelledAll ? Set([peak, trough].compactMap { $0 }) : nil
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            ChartEntrance { progress in
                CartesianFrame(
                    scale: scale,
                    tickFormat: Self.signedPercent,
                    categories: categories,
                    slots: .bands,
                    height: height,
                    reservesValueRow: true,
                    axisLabels: axisLabels,
                    callout: current.map(reading),
                    selected: current,
                    select: { _selected.set($0, by: $1) }
                ) { rect in
                    AnimatedValues([deviations], scale: scale) { live in
                        Canvas { context, _ in
                            CartesianMarks.bars(
                                context,
                                in: rect,
                                values: live,
                                colors: [tint],
                                arrangement: .grouped,
                                scale: scale,
                                fill: .solid,
                                radius: theme.radii.small / 2,
                                progress: progress,
                                selected: current,
                                labels: .init(
                                    format: Self.signedPercent,
                                    font: ink.valueFont,
                                    color: ink.value,
                                    only: labelled,
                                    accent: ink.accentText(ink.value)
                                ),
                                emphasis: ChartEmphasis(highlighted: differs ? Set([peak].compactMap { $0 }) : []),
                                accent: palette?.accent
                            )
                        }
                    }
                    .chartDataAnimation([deviations], reduceMotion: reduceMotion)
                }
            }
            if let mean, values != nil {
                ChartRuleKey(name: MisotoChartStrings.average(locale), value: format(mean))
            }
        }
        .chartSelectionHaptic(_selected.taps)
        .chartAccessibility(
            ChartDescription(title: title, categories: names, values: values ?? deviations, format: values == nil ? Self.signedPercent : format),
            reading: current.map(reading),
            count: categories.count,
            selection: { current },
            select: { selected = $0 }
        )
    }
}
