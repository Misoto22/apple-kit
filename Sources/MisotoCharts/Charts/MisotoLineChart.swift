import MisotoMotion
import MisotoTheme
import SwiftUI

/// One or more lines over categories, each optionally standing on a filled area: a trend, a comparison of
/// trends, or (stacked) the parts of a changing whole.
///
/// The lines draw on from the leading edge when the chart arrives and retract when it collapses; a tap or a scrub
/// puts a rule on one category and reads every series there on the line above the plot.
public struct MisotoLineChart: View {
    private let categories: [String]
    private let series: [ChartSeries]
    private let interpolation: ChartInterpolation
    private let stroke: ChartStroke
    private let area: ChartFill?
    private let stacked: Bool
    private let showsPoints: Bool
    private let includesZero: Bool
    private let showsExtremes: Bool
    private let reference: ChartReference?
    private let lastIsProvisional: Bool
    private let format: ChartValueFormat
    private let height: CGFloat
    private let title: String?

    @ChartSelectionState private var selected: Int?
    @Environment(\.misotoTheme) private var theme
    @Environment(\.chartPalette) private var palette
    @ReduceMotion private var reduceMotion

    /// - Parameters:
    ///   - area: The fill under each line; nil draws lines alone.
    ///   - stacked: Each series stands on the ones before it, so the top line is the total.
    ///   - includesZero: Whether the value axis starts at zero. Turn it off for a quantity whose zero means
    ///     nothing (a heart rate, a temperature); an area always includes it, since its height is the value.
    ///   - showsExtremes: Prints the first series' highest and lowest value beside their points.
    ///   - reference: A level ruled across the plot and named beneath it: the window's mean, a goal.
    ///   - lastIsProvisional: The last point is a period still running. It is drawn hollow at the end of a
    ///     dashed segment and kept out of the extremes, so a part of a month is not read as a month.
    ///   - title: What VoiceOver calls the chart. It is spoken, not drawn.
    public init(
        categories: [String],
        series: [ChartSeries],
        interpolation: ChartInterpolation = .smooth,
        stroke: ChartStroke = .solid,
        area: ChartFill? = nil,
        stacked: Bool = false,
        showsPoints: Bool = false,
        includesZero: Bool = true,
        showsExtremes: Bool = false,
        reference: ChartReference? = nil,
        lastIsProvisional: Bool = false,
        format: ChartValueFormat = .number,
        height: CGFloat = 180,
        title: String? = nil,
        selection: Binding<Int?>? = nil
    ) {
        self.categories = categories
        self.series = series
        self.interpolation = interpolation
        self.stroke = stroke
        self.area = area
        self.stacked = stacked
        self.showsPoints = showsPoints
        self.includesZero = includesZero || area != nil
        self.showsExtremes = showsExtremes
        self.reference = reference
        self.lastIsProvisional = lastIsProvisional
        self.format = format
        self.height = height
        self.title = title
        self._selected = ChartSelectionState(selection)
    }

    /// One line from labelled values.
    public init(
        _ data: [ChartDatum],
        interpolation: ChartInterpolation = .smooth,
        stroke: ChartStroke = .solid,
        area: ChartFill? = nil,
        showsPoints: Bool = false,
        includesZero: Bool = true,
        showsExtremes: Bool = false,
        reference: ChartReference? = nil,
        lastIsProvisional: Bool = false,
        format: ChartValueFormat = .number,
        height: CGFloat = 180,
        title: String? = nil,
        selection: Binding<Int?>? = nil
    ) {
        self.init(
            categories: data.map(\.label),
            series: [ChartSeries(title ?? "", values: data.map(\.value), color: data.first?.color)],
            interpolation: interpolation,
            stroke: stroke,
            area: area,
            showsPoints: showsPoints,
            includesZero: includesZero,
            showsExtremes: showsExtremes,
            reference: reference,
            lastIsProvisional: lastIsProvisional,
            format: format,
            height: height,
            title: title,
            selection: selection
        )
    }

    private var values: [[Double]] { series.map(\.values) }
    private var current: Int? { ChartSelectionRules.valid(selected, count: categories.count) }

    private var scale: ChartScale {
        stacked
            ? .nice(BarLayout.stackTotals(values))
            : .nice(values.flatMap { $0 } + (reference.map { [$0.value] } ?? []), includesZero: includesZero)
    }

    private func reading(_ index: Int) -> String {
        calloutLine(category: categories[index], series: series, index: index, format: format)
    }

    public var body: some View {
        let ink = ChartInk(theme: theme, palette: palette)
        let colors = ink.colors(series)
        let scale = scale
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            ChartEntrance { progress in
                CartesianFrame(
                    scale: scale,
                    tickFormat: format,
                    categories: categories,
                    slots: .edges,
                    height: height,
                    reservesValueRow: showsExtremes,
                    callout: current.map(reading),
                    selected: current,
                    select: { _selected.set($0, by: $1) }
                ) { rect in
                    AnimatedValues(values, scale: scale) { live in
                        Canvas { context, _ in
                            CartesianMarks.lines(
                                context,
                                in: rect,
                                values: live,
                                colors: colors,
                                scale: scale,
                                slots: .edges,
                                interpolation: interpolation,
                                stroke: stroke,
                                area: area,
                                stacked: stacked,
                                showsPoints: showsPoints,
                                progress: progress,
                                selected: current,
                                ink: ink,
                                reference: reference?.value,
                                extremes: showsExtremes && !stacked ? .init(format: format, font: ink.valueFont, color: ink.value) : nil,
                                provisionalLast: lastIsProvisional
                            )
                        }
                    }
                    .chartDataAnimation(values, reduceMotion: reduceMotion)
                }
            }
            if series.count > 1 {
                ChartLegend(items: series.indices.map { .init(id: $0, name: series[$0].name, color: colors[$0]) })
            }
            if let reference {
                ChartRuleKey(name: reference.label, value: format(reference.value))
            }
        }
        .sensoryFeedback(.selection, trigger: _selected.taps)
        .chartAccessibility(
            ChartDescription(
                title: title,
                categories: categories,
                series: series.map {
                    .init(name: $0.name.isEmpty ? MisotoChartStrings.value : $0.name, values: $0.values, isContinuous: true)
                },
                format: format
            ),
            reading: current.map(reading),
            count: categories.count,
            selection: { current },
            select: { selected = $0 }
        )
    }
}

/// Bars and lines over one set of categories and one value axis: a quantity and the rate, target or average it
/// is read against.
///
/// The bars grow and the lines draw on together. Both share the scale, so a line's height means what a bar's
/// does; a second quantity in another unit belongs on its own chart.
public struct MisotoComboChart: View {
    private let categories: [String]
    private let bars: [ChartSeries]
    private let lines: [ChartSeries]
    private let arrangement: ChartBarArrangement
    private let fill: ChartFill
    private let interpolation: ChartInterpolation
    private let stroke: ChartStroke
    private let format: ChartValueFormat
    private let height: CGFloat
    private let title: String?

    @ChartSelectionState private var selected: Int?
    @Environment(\.misotoTheme) private var theme
    @Environment(\.chartPalette) private var palette
    @ReduceMotion private var reduceMotion

    /// - Parameters:
    ///   - arrangement: How several bar series share a category: grouped or stacked. Percent has no shared scale
    ///     with a line and is drawn stacked.
    public init(
        categories: [String],
        bars: [ChartSeries],
        lines: [ChartSeries],
        arrangement: ChartBarArrangement = .grouped,
        fill: ChartFill = .solid,
        interpolation: ChartInterpolation = .smooth,
        stroke: ChartStroke = .solid,
        format: ChartValueFormat = .number,
        height: CGFloat = 180,
        title: String? = nil,
        selection: Binding<Int?>? = nil
    ) {
        self.categories = categories
        self.bars = bars
        self.lines = lines
        self.arrangement = arrangement == .percent ? .stacked : arrangement
        self.fill = fill
        self.interpolation = interpolation
        self.stroke = stroke
        self.format = format
        self.height = height
        self.title = title
        self._selected = ChartSelectionState(selection)
    }

    private var current: Int? { ChartSelectionRules.valid(selected, count: categories.count) }
    private var all: [ChartSeries] { bars + lines }

    private var scale: ChartScale {
        let barValues = bars.map(\.values)
        let reach = arrangement == .stacked ? BarLayout.stackTotals(barValues) : barValues.flatMap { $0 }
        return .nice(reach + lines.flatMap(\.values))
    }

    private func reading(_ index: Int) -> String {
        calloutLine(category: categories[index], series: all, index: index, format: format)
    }

    public var body: some View {
        let ink = ChartInk(theme: theme, palette: palette)
        let barColors = ink.colors(bars)
        let lineColors = ink.colors(lines, offset: bars.count)
        let scale = scale
        let values = all.map(\.values)
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            ChartEntrance { progress in
                CartesianFrame(
                    scale: scale,
                    tickFormat: format,
                    categories: categories,
                    slots: .bands,
                    height: height,
                    callout: current.map(reading),
                    selected: current,
                    select: { _selected.set($0, by: $1) }
                ) { rect in
                    AnimatedValues(values, scale: scale) { live in
                        Canvas { context, _ in
                            CartesianMarks.bars(
                                context,
                                in: rect,
                                values: Array(live.prefix(bars.count)),
                                colors: barColors,
                                arrangement: arrangement,
                                scale: scale,
                                fill: fill,
                                radius: theme.radii.small / 2,
                                progress: progress,
                                selected: current,
                                labels: nil
                            )
                            CartesianMarks.lines(
                                context,
                                in: rect,
                                values: Array(live.dropFirst(bars.count)),
                                colors: lineColors,
                                scale: scale,
                                slots: .bands,
                                interpolation: interpolation,
                                stroke: stroke,
                                area: nil,
                                stacked: false,
                                showsPoints: true,
                                progress: progress,
                                selected: current,
                                ink: ink
                            )
                        }
                    }
                    .chartDataAnimation(values, reduceMotion: reduceMotion)
                }
            }
            ChartLegend(items: all.indices.map {
                .init(id: $0, name: all[$0].name, color: $0 < bars.count ? barColors[$0] : lineColors[$0 - bars.count])
            })
        }
        .sensoryFeedback(.selection, trigger: _selected.taps)
        .chartAccessibility(
            ChartDescription(
                title: title,
                categories: categories,
                series: bars.map { .init(name: $0.name, values: $0.values) }
                    + lines.map { .init(name: $0.name, values: $0.values, isContinuous: true) },
                format: format
            ),
            reading: current.map(reading),
            count: categories.count,
            selection: { current },
            select: { selected = $0 }
        )
    }
}

/// A trend in one line of text's height: the shape of a series beside its latest value, with its highest and
/// lowest points marked. It has no axis, so what it prints is its scale; VoiceOver reads the extremes.
///
/// A tap or a scrub along the line reads any one point in place of the latest value.
public struct MisotoSparkline: View {
    private let values: [Double]
    private let labels: [String]?
    private let interpolation: ChartInterpolation
    private let area: ChartFill?
    private let color: Color?
    private let showsValue: Bool
    private let format: ChartValueFormat
    private let title: String?

    @ChartSelectionState private var selected: Int?
    @Environment(\.misotoTheme) private var theme
    @Environment(\.chartPalette) private var palette
    @ReduceMotion private var reduceMotion
    @ScaledMetric(relativeTo: .caption) private var height: CGFloat = 28

    /// The line keeps a dot's radius clear of every edge, so its marked points are whole.
    private static let inset = ChartMetrics.selectedDotRadius + 1

    /// - Parameters:
    ///   - labels: What each value is called, for VoiceOver; nil numbers them.
    ///   - showsValue: Prints the latest value after the line.
    public init(
        _ values: [Double],
        labels: [String]? = nil,
        interpolation: ChartInterpolation = .smooth,
        area: ChartFill? = .gradient,
        color: Color? = nil,
        showsValue: Bool = true,
        format: ChartValueFormat = .number,
        title: String? = nil
    ) {
        self.values = values
        self.labels = labels
        self.interpolation = interpolation
        self.area = area
        self.color = color
        self.showsValue = showsValue
        self.format = format
        self.title = title
        self._selected = ChartSelectionState(nil)
    }

    private var current: Int? { ChartSelectionRules.valid(selected, count: values.count) }

    public var body: some View {
        let ink = ChartInk(theme: theme, palette: palette)
        let tint = ink.series(0, explicit: color)
        let names = labels ?? values.indices.map { "\($0 + 1)" }
        // The printed figure: the point under the finger, named when the caller named it, or the latest value.
        let shown = current ?? values.indices.last
        let figure = shown.map { index in
            current != nil && labels != nil ? ChartCallout.line(names[index], format(values[index])) : format(values[index])
        }
        HStack(alignment: .center, spacing: theme.spacing.sm) {
            ChartEntrance { progress in
                AnimatedValues([values]) { live in
                    Canvas { context, size in
                        Self.draw(
                            context,
                            size: size,
                            values: live.first ?? [],
                            tint: tint,
                            ink: ink,
                            interpolation: interpolation,
                            area: area,
                            progress: progress,
                            selected: current
                        )
                    }
                }
                .chartDataAnimation([values], reduceMotion: reduceMotion)
            }
            .frame(height: height)
            .overlay {
                GeometryReader { proxy in
                    Color.clear.chartPointer { point, pointer in
                        let hit = ChartSlots.edges.index(
                            at: point.x - Self.inset,
                            count: values.count,
                            width: proxy.size.width - Self.inset * 2,
                            clamped: true
                        )
                        _selected.set(ChartSelectionRules.after(pointer, hit: hit, current: current), by: pointer)
                    }
                }
            }
            if showsValue, let figure {
                Text(verbatim: figure)
                    .font(theme.typography.callout.font.monospacedDigit().weight(.medium))
                    .foregroundStyle(theme.colors.ink)
                    .lineLimit(1)
                    .transaction { $0.animation = nil }
            }
        }
        .sensoryFeedback(.selection, trigger: _selected.taps)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title ?? MisotoChartStrings.chart)
        .accessibilityValue(values.last.map { format($0) } ?? "")
        .accessibilityChartDescriptor(
            ChartDescription(title: title, categories: names, values: values, format: format, continuous: true)
        )
    }

    private static func draw(
        _ context: GraphicsContext,
        size: CGSize,
        values: [Double],
        tint: Color,
        ink: ChartInk,
        interpolation: ChartInterpolation,
        area: ChartFill?,
        progress: CGFloat,
        selected: Int?
    ) {
        guard progress > 0 else { return }
        if values.count == 1 {
            // One value has no shape; it is still a reading, so it is the dot the line would have ended on.
            context.fill(
                CartesianMarks.dot(CGPoint(x: size.width - inset, y: size.height / 2), radius: ChartMetrics.dotRadius),
                with: .color(tint.opacity(Double(progress)))
            )
        }
        guard values.count > 1 else { return }
        let rect = CGRect(origin: .zero, size: size).insetBy(dx: inset, dy: inset)
        let finite = values.filter(\.isFinite)
        let low = finite.min() ?? 0
        let high = finite.max() ?? 0
        let scale = ChartScale(lower: low, upper: high > low ? high : low + 1, ticks: [])
        let points = ChartPath.points(values, scale: scale, slots: .edges, in: rect)
        var revealed = context
        revealed.clip(to: Path(CGRect(x: 0, y: 0, width: size.width * progress, height: size.height)))
        if let area {
            revealed.fill(
                ChartPath.area(points, baseline: size.height, interpolation: interpolation),
                color: tint,
                style: area,
                from: CGPoint(x: rect.midX, y: rect.minY),
                to: CGPoint(x: rect.midX, y: size.height),
                opacity: ChartMetrics.areaOpacity
            )
        }
        revealed.stroke(ChartPath.line(points, interpolation: interpolation), color: tint, style: .solid)
        // The extremes are rings, the latest value a full dot: the three points the printed figure is read against.
        let highIndex = values.firstIndex(of: high)
        let lowIndex = values.firstIndex(of: low)
        for index in Set([highIndex, lowIndex].compactMap { $0 }) where index != values.count - 1 && high > low && index != selected {
            revealed.ring(at: points[index], radius: ChartMetrics.dotRadius, color: tint, lineWidth: ChartMetrics.lineWidth * 0.75)
        }
        if let last = points.last, selected != points.count - 1 {
            revealed.fill(CartesianMarks.dot(last, radius: ChartMetrics.dotRadius), with: .color(tint))
        }
        if let selected, points.indices.contains(selected) {
            revealed.ring(at: points[selected], radius: ChartMetrics.selectedDotRadius, color: tint)
        }
    }
}
