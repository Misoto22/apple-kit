import MisotoMotion
import MisotoTheme
import SwiftUI

/// Bars over categories: vertical columns on a value axis, or horizontal rows that print their own values.
/// Several series share a category side by side, stacked, or as shares of a whole.
///
/// The bars grow from the baseline when the chart arrives and sink back when it collapses; a tap or a scrub
/// names one category on the line above the plot.
public struct MisotoBarChart: View {
    public enum Orientation: Sendable, Hashable {
        /// Columns over a value axis with category labels beneath.
        case vertical
        /// One row per category, its name and value printed above its bar: for long names and ranked lists.
        case horizontal
    }

    private let categories: [String]
    private let series: [ChartSeries]
    private let orientation: Orientation
    private let arrangement: ChartBarArrangement
    private let fill: ChartFill
    private let showsValues: Bool
    private let emphasis: ChartEmphasis
    private let format: ChartValueFormat
    private let valueFormat: ChartValueFormat?
    private let calloutLabels: [String]?
    private let axisLabels: ChartAxisLabels
    private let maximumBarWidth: CGFloat?
    private let height: CGFloat
    private let title: String?

    @ChartSelectionState private var selected: Int?
    @Environment(\.misotoTheme) private var theme
    @Environment(\.chartPalette) private var palette
    @Environment(\.locale) private var locale
    @ReduceMotion private var reduceMotion

    /// - Parameters:
    ///   - categories: The names along the axis, in order.
    ///   - series: One or more runs of values, each one value per category.
    ///   - showsValues: Prints each bar's value on its end (vertical); horizontal rows always print theirs.
    ///   - highlighted: One category drawn in full ink while the rest stand a step back: the latest period, the
    ///     busiest day. With one series it takes the palette's accent, when the palette has one.
    ///   - emphasis: Several categories set apart, and others set a further step back; it is joined with
    ///     `highlighted`. Horizontal rows take it too.
    ///   - format: How a value reads on the axis, in the callout and to VoiceOver, with its unit.
    ///   - valueFormat: How a value reads on its bar, where a unit repeated on every column is noise ("12", not
    ///     "12 flights"); nil prints `format`.
    ///   - calloutLabels: Each category's name in the callout and to VoiceOver, when the name under the column is
    ///     an abbreviation ("Aug" under the column, "August" above the plot); nil says `categories`.
    ///   - axisLabels: `.packed` prints every category label that physically fits.
    ///   - maximumBarWidth: The widest one column is drawn; nil keeps the kit's 32 pt.
    ///   - height: The plot's height for vertical bars; horizontal rows take the height their rows need.
    ///   - title: What VoiceOver calls the chart. It is spoken, not drawn.
    ///   - selection: The selected category, when the caller wants to read or drive it.
    public init(
        categories: [String],
        series: [ChartSeries],
        orientation: Orientation = .vertical,
        arrangement: ChartBarArrangement = .grouped,
        fill: ChartFill = .solid,
        showsValues: Bool = false,
        highlighted: Int? = nil,
        emphasis: ChartEmphasis? = nil,
        format: ChartValueFormat = .number,
        valueFormat: ChartValueFormat? = nil,
        calloutLabels: [String]? = nil,
        axisLabels: ChartAxisLabels = .spaced,
        maximumBarWidth: CGFloat? = nil,
        height: CGFloat = 180,
        title: String? = nil,
        selection: Binding<Int?>? = nil
    ) {
        self.categories = categories
        self.series = series
        self.orientation = orientation
        self.arrangement = arrangement
        self.fill = fill
        self.showsValues = showsValues
        self.emphasis = ChartEmphasis(
            highlighted: (emphasis?.highlighted ?? []).union(highlighted.map { [$0] } ?? []),
            receded: emphasis?.receded ?? []
        )
        self.format = format
        self.valueFormat = valueFormat
        self.calloutLabels = calloutLabels
        self.axisLabels = axisLabels
        self.maximumBarWidth = maximumBarWidth
        self.height = height
        self.title = title
        self._selected = ChartSelectionState(selection)
    }

    /// One series from labelled values.
    public init(
        _ data: [ChartDatum],
        orientation: Orientation = .vertical,
        fill: ChartFill = .solid,
        showsValues: Bool = false,
        highlighted: Int? = nil,
        emphasis: ChartEmphasis? = nil,
        format: ChartValueFormat = .number,
        valueFormat: ChartValueFormat? = nil,
        calloutLabels: [String]? = nil,
        axisLabels: ChartAxisLabels = .spaced,
        maximumBarWidth: CGFloat? = nil,
        height: CGFloat = 180,
        title: String? = nil,
        selection: Binding<Int?>? = nil
    ) {
        self.init(
            categories: data.map(\.label),
            series: [ChartSeries(title ?? "", values: data.map(\.value), color: data.first?.color)],
            orientation: orientation,
            fill: fill,
            showsValues: showsValues,
            highlighted: highlighted,
            emphasis: emphasis,
            format: format,
            valueFormat: valueFormat,
            calloutLabels: calloutLabels,
            axisLabels: axisLabels,
            maximumBarWidth: maximumBarWidth,
            height: height,
            title: title,
            selection: selection
        )
    }

    private var values: [[Double]] { series.map(\.values) }

    private var scale: ChartScale {
        switch arrangement {
        case .grouped: .nice(values.flatMap { $0 })
        case .stacked: .nice(BarLayout.stackTotals(values))
        case .percent: .unit
        }
    }

    private var current: Int? { ChartSelectionRules.valid(selected, count: categories.count) }

    /// The categories as the callout and VoiceOver name them.
    private var names: [String] {
        guard let calloutLabels else { return categories }
        return categories.indices.map { calloutLabels.indices.contains($0) ? calloutLabels[$0] : categories[$0] }
    }

    private func reading(_ index: Int) -> String {
        let shown = arrangement == .percent
            ? zip(series, BarLayout.shares(values)).map { ChartSeries($0.name, values: $1) }
            : series
        return calloutLine(
            category: names[index],
            series: shown,
            index: index,
            format: arrangement == .percent ? .percent : format,
            locale: locale
        )
    }

    public var body: some View {
        let ink = ChartInk(theme: theme, palette: palette)
        let colors = ink.colors(series)
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            ChartEntrance { progress in
                switch orientation {
                case .vertical:
                    vertical(ink: ink, colors: colors, progress: progress)
                case .horizontal:
                    VStack(alignment: .leading, spacing: theme.spacing.xs) {
                        if categories.isEmpty {
                            ChartEmptyLabel().frame(height: ChartMetrics.trackHeight * 6)
                        }
                        // A row prints one figure; with several series the parts are read here, on the selected row.
                        if series.count > 1 {
                            ChartCallout(text: current.map(reading), anchor: 0)
                        }
                        AnimatedValues(values, scale: scale) { live in
                            HorizontalBars(
                                categories: categories,
                                series: series,
                                live: live,
                                colors: colors,
                                arrangement: arrangement,
                                fill: fill,
                                format: valueFormat ?? format,
                                emphasis: emphasis,
                                progress: progress,
                                selected: current,
                                select: { _selected.set(ChartSelectionRules.afterTap($0, current: current), by: .tap) }
                            )
                        }
                        .chartDataAnimation(values, reduceMotion: reduceMotion)
                    }
                }
            }
            if series.count > 1 {
                ChartLegend(items: series.indices.map { .init(id: $0, name: series[$0].name, color: colors[$0]) })
            }
        }
        .chartSelectionHaptic(_selected.taps)
        .chartAccessibility(
            ChartDescription(
                title: title,
                categories: names,
                series: series.map { .init(name: $0.name, values: $0.values) },
                format: format
            ),
            reading: current.map(reading),
            count: categories.count,
            selection: { current },
            select: { selected = $0 }
        )
    }

    private func vertical(ink: ChartInk, colors: [Color], progress: CGFloat) -> some View {
        let scale = scale
        return CartesianFrame(
            scale: scale,
            tickFormat: arrangement == .percent ? .percent : format,
            categories: categories,
            slots: .bands,
            height: height,
            reservesValueRow: showsValues && arrangement != .percent,
            axisLabels: axisLabels,
            callout: current.map(reading),
            selected: current,
            select: { _selected.set($0, by: $1) }
        ) { rect in
            AnimatedValues(values, scale: scale) { live in
                Canvas { context, _ in
                    CartesianMarks.bars(
                        context,
                        in: rect,
                        values: live,
                        colors: colors,
                        arrangement: arrangement,
                        scale: scale,
                        fill: fill,
                        radius: theme.radii.small / 2,
                        progress: progress,
                        selected: current,
                        labels: showsValues
                            ? .init(format: valueFormat ?? format, font: ink.valueFont, color: ink.value, accent: ink.accentText(ink.value))
                            : nil,
                        emphasis: emphasis,
                        // One series' highlighted column is the chart's one emphasised mark; with several, each
                        // colour already means its series.
                        accent: series.count == 1 ? palette?.accent : nil,
                        maximumBarWidth: maximumBarWidth
                    )
                }
            }
            .chartDataAnimation(values, reduceMotion: reduceMotion)
        }
    }
}

/// One row per category: its name and its value printed above a bar that grows from the leading edge.
private struct HorizontalBars: View {
    let categories: [String]
    let series: [ChartSeries]
    let live: [[Double]]
    let colors: [Color]
    let arrangement: ChartBarArrangement
    let fill: ChartFill
    let format: ChartValueFormat
    let emphasis: ChartEmphasis
    let progress: CGFloat
    let selected: Int?
    let select: (Int) -> Void

    @Environment(\.misotoTheme) private var theme
    @Environment(\.chartPalette) private var palette

    private func value(_ series: [Double], _ index: Int) -> Double {
        series.indices.contains(index) && series[index].isFinite ? series[index] : 0
    }

    /// The printed figure of a row: its value, its total when stacked, or each series' value when grouped.
    private func figure(_ index: Int) -> String {
        let values = series.map { value($0.values, index) }
        switch arrangement {
        case .grouped:
            return values.map { format($0) }.joined(separator: " / ")
        case .stacked, .percent:
            return format(values.reduce(0, +))
        }
    }

    var body: some View {
        let ink = ChartInk(theme: theme, palette: palette)
        let targets = series.map(\.values)
        // The scale is the settled data's, so the bars travel under the scale they will end on.
        let upper: Double = switch arrangement {
        case .grouped: ChartScale.nice(targets.flatMap { $0 }).upper
        case .stacked: ChartScale.nice(BarLayout.stackTotals(targets)).upper
        case .percent: 1
        }
        let data = arrangement == .percent ? BarLayout.shares(live) : live
        let rows = arrangement == .grouped ? max(series.count, 1) : 1
        let bar = arrangement == .grouped && series.count > 1 ? ChartMetrics.trackHeight * 0.75 : ChartMetrics.trackHeight
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            ForEach(categories.indices, id: \.self) { index in
                VStack(alignment: .leading, spacing: theme.spacing.xs) {
                    HStack(alignment: .firstTextBaseline, spacing: theme.spacing.sm) {
                        Text(verbatim: categories[index])
                            .font(theme.typography.caption.font)
                            .foregroundStyle(theme.colors.secondaryInk)
                            .lineLimit(1)
                        Spacer(minLength: theme.spacing.sm)
                        Text(verbatim: figure(index))
                            .font(ink.valueFont)
                            .foregroundStyle(emphasis.highlighted.contains(index) ? ink.accentText(theme.colors.ink) : theme.colors.ink)
                            .lineLimit(1)
                    }
                    Canvas { context, size in
                        let local = CGFloat(ChartStagger.local(Double(progress), index: index, count: categories.count))
                        for row in 0..<rows {
                            let y = CGFloat(row) * (bar + BarLayout.groupGap)
                            let track = CGRect(x: 0, y: y, width: size.width, height: bar)
                            context.fill(Path(roundedRect: track, cornerRadius: bar / 2), with: .color(ink.track))
                            let drawn = arrangement == .grouped ? [row] : Array(data.indices)
                            let widths = drawn.map { seriesIndex -> CGFloat in
                                let share = upper > 0 ? max(value(data[seriesIndex], index), 0) / upper : 0
                                return CGFloat(min(share, 1)) * size.width * local
                            }
                            let total = min(widths.reduce(0, +), size.width)
                            guard total > 0 else { continue }
                            // One round-ended bar, cut into its series: the clip rounds both ends.
                            var clipped = context
                            clipped.clip(to: Path(
                                roundedRect: CGRect(x: 0, y: y, width: max(total, bar), height: bar),
                                cornerRadius: bar / 2
                            ))
                            var x: CGFloat = 0
                            for (position, seriesIndex) in drawn.enumerated() where widths[position] > 0 {
                                let gap: CGFloat = position == drawn.count - 1 ? 0 : 1
                                let rect = CGRect(x: x, y: y, width: max(widths[position] - gap, 0), height: bar)
                                let own = colors[seriesIndex % colors.count]
                                clipped.fill(
                                    Path(rect),
                                    color: series.count == 1 && emphasis.highlighted.contains(index) ? ink.accent(own) : own,
                                    style: fill,
                                    from: CGPoint(x: rect.maxX, y: rect.midY),
                                    to: CGPoint(x: rect.minX, y: rect.midY),
                                    opacity: emphasis.tone(index)
                                )
                                x += widths[position]
                            }
                        }
                    }
                    .frame(height: CGFloat(rows) * bar + CGFloat(rows - 1) * BarLayout.groupGap)
                }
                .opacity(ChartSelectionRules.emphasis(index, selected: selected))
                .contentShape(Rectangle())
                .onTapGesture { select(index) }
            }
        }
    }
}
