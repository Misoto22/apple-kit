import MisotoLayout
import MisotoTheme
import SwiftUI

/// The frame every chart with a value axis shares: the callout line, the plot over its gridlines, the value
/// ticks beside it and the category labels beneath, all on one geometry. It also reads the finger: a tap or a
/// scrub across the plot names a category.
struct CartesianFrame<Plot: View>: View {
    let scale: ChartScale
    let tickFormat: ChartValueFormat
    let categories: [String]
    let slots: ChartSlots
    let height: CGFloat
    /// Whether the plot prints values above its marks, which takes a line of headroom.
    var reservesValueRow = false
    /// A second scale printed down the leading edge, ruled at the same heights as `scale`: a chart whose columns
    /// and line read against different units states both.
    var leadingScale: (scale: ChartScale, format: ChartValueFormat)?
    /// The labels under the plot when they are not one per category: the hour boundaries under hourly columns.
    var axis: CartesianAxis?
    /// Where the value ticks stand, or whether they are printed at all.
    var valueAxis: ChartValueAxis = .trailing
    /// How closely the category labels may stand.
    var axisLabels: ChartAxisLabels = .spaced
    let callout: String?
    let selected: Int?
    let select: (Int?, ChartPointer) -> Void
    /// The plot, handed the rect inside its own bounds that the scale spans.
    @ViewBuilder let plot: (CGRect) -> Plot

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        CartesianBody(
            scale: scale,
            tickFormat: tickFormat,
            categories: categories,
            slots: slots,
            height: height,
            reservesValueRow: reservesValueRow,
            leadingScale: leadingScale,
            axis: axis,
            valueAxis: valueAxis,
            axisLabels: axisLabels,
            callout: callout,
            selected: selected,
            select: select,
            readerTextSize: textSize,
            plot: plot
        )
        // Labels inside the geometry stop growing where they would overprint; the callout keeps the reader's size.
        .dynamicTypeSize(...ChartMetrics.geometryTextCeiling)
    }
}

private struct CartesianBody<Plot: View>: View {
    let scale: ChartScale
    let tickFormat: ChartValueFormat
    let categories: [String]
    let slots: ChartSlots
    let height: CGFloat
    let reservesValueRow: Bool
    let leadingScale: (scale: ChartScale, format: ChartValueFormat)?
    let axis: CartesianAxis?
    let valueAxis: ChartValueAxis
    let axisLabels: ChartAxisLabels
    let callout: String?
    let selected: Int?
    let select: (Int?, ChartPointer) -> Void
    let readerTextSize: DynamicTypeSize
    let plot: (CGRect) -> Plot

    @Environment(\.misotoTheme) private var theme
    @Environment(\.chartPalette) private var palette
    @ScaledMetric(relativeTo: .caption) private var valueRow: CGFloat = 18
    @ScaledMetric(relativeTo: .caption) private var headroom: CGFloat = 8

    private var topInset: CGFloat { reservesValueRow ? valueRow : headroom }

    var body: some View {
        let ink = ChartInk(theme: theme, palette: palette)
        let anchor = selected.map { slots.centre($0, count: categories.count, width: 1) } ?? 0.5
        // The value ticks stand beside the plot alone: the two meet on the plot's top edge, whatever the height
        // of the callout above it.
        HStack(alignment: .plotTop, spacing: theme.spacing.sm) {
            if let leadingScale {
                ValueAxisLabels(scale: leadingScale.scale, format: leadingScale.format.axis, topInset: topInset, alignment: .trailing)
                    .frame(height: height)
                    .alignmentGuide(.plotTop) { $0[.top] }
            } else if valueAxis == .leading, !categories.isEmpty {
                ValueAxisLabels(scale: scale, format: tickFormat.axis, topInset: topInset, alignment: .trailing)
                    .frame(height: height)
                    .alignmentGuide(.plotTop) { $0[.top] }
            }
            VStack(alignment: .leading, spacing: theme.spacing.xs) {
                ChartCallout(text: callout, anchor: anchor)
                    .dynamicTypeSize(readerTextSize)
                GeometryReader { proxy in
                    let rect = CGRect(
                        x: 0,
                        y: topInset,
                        width: proxy.size.width,
                        height: max(proxy.size.height - topInset, 1)
                    )
                    ZStack {
                        Canvas { context, _ in
                            // A plot with nothing in it has no scale to rule: the gridlines of an invented
                            // 0-to-1 axis would say something was measured.
                            for tick in scale.ticks where !categories.isEmpty {
                                let y = scale.y(tick, in: rect)
                                var line = Path()
                                line.move(to: CGPoint(x: rect.minX, y: y))
                                line.addLine(to: CGPoint(x: rect.maxX, y: y))
                                let isBase = tick == 0 || (tick == scale.lower && scale.lower > 0)
                                // With the axis hidden the gridlines have no numbers to carry: only the floor
                                // is ruled.
                                if valueAxis == .hidden, !isBase { continue }
                                context.stroke(line, with: .color(isBase ? ink.baseline : ink.grid), lineWidth: ink.hairline)
                            }
                        }
                        if categories.isEmpty {
                            ChartEmptyLabel()
                        } else {
                            plot(rect)
                        }
                    }
                    .chartPointer { point, pointer in
                        let hit = slots.index(
                            at: point.x,
                            count: categories.count,
                            width: proxy.size.width,
                            clamped: pointer == .scrub
                        )
                        select(ChartSelectionRules.after(pointer, hit: hit, current: selected), pointer)
                    }
                }
                .frame(height: height)
                .alignmentGuide(.plotTop) { $0[.top] }
                CategoryAxisRow(
                    labels: axis?.labels ?? categories,
                    slots: axis?.slots ?? slots,
                    candidates: axis?.candidates,
                    density: axisLabels
                )
            }
            if !categories.isEmpty, valueAxis == .trailing || (valueAxis == .leading && leadingScale != nil) {
                ValueAxisLabels(scale: scale, format: tickFormat.axis, topInset: topInset)
                    .frame(height: height)
                    .alignmentGuide(.plotTop) { $0[.top] }
            }
        }
    }
}

extension VerticalAlignment {
    private enum PlotTop: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context[.top] }
    }

    /// The top edge of a chart's plot, which its value ticks are laid against.
    static let plotTop = VerticalAlignment(PlotTop.self)
}

/// The value ticks beside a plot, each centred on its gridline. The column is as wide as its widest label.
private struct ValueAxisLabels: View {
    let scale: ChartScale
    let format: ChartValueFormat
    let topInset: CGFloat
    /// The edge of the column the labels stand against: leading beside a trailing axis, trailing beside a
    /// leading one, so every label is the same distance from the plot.
    var alignment: Alignment = .leading

    @Environment(\.misotoTheme) private var theme

    var body: some View {
        let font = theme.typography.caption.font.monospacedDigit()
        let labels = format.labels(for: scale.ticks)
        ZStack {
            ForEach(labels.indices, id: \.self) { index in
                Text(verbatim: labels[index]).font(font).hidden()
            }
        }
        .frame(maxHeight: .infinity)
        .overlay {
            GeometryReader { proxy in
                let rect = CGRect(x: 0, y: topInset, width: proxy.size.width, height: max(proxy.size.height - topInset, 1))
                ForEach(labels.indices, id: \.self) { index in
                    Text(verbatim: labels[index])
                        .font(font)
                        .foregroundStyle(theme.colors.secondaryInk)
                        .fixedSize()
                        .frame(width: proxy.size.width, alignment: alignment)
                        .position(x: proxy.size.width / 2, y: scale.y(scale.ticks[index], in: rect))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// Labels under a plot that are not one per category.
struct CartesianAxis {
    let labels: [String]
    let slots: ChartSlots
    /// The labels allowed to print; nil offers every one.
    var candidates: [Int]?
}

/// A chart's category labels on one caption line under its plot, thinned to the width by
/// ``AxisLabelPlacement``. The plot spans the same width, so the marks and their labels share one geometry.
///
/// A name too long for its share of the row is cut with an ellipsis rather than left to push its neighbours
/// off the axis; the callout and VoiceOver still say it whole.
struct CategoryAxisRow: View {
    let labels: [String]
    var slots: ChartSlots = .bands
    /// The labels allowed to print, for an axis with a natural period (the quarter points of a day); nil offers
    /// every one.
    var candidates: [Int]?
    var density: ChartAxisLabels = .spaced

    @Environment(\.misotoTheme) private var theme
    @ScaledMetric(relativeTo: .caption) private var height: CGFloat = 16
    /// The room a short word takes at the reader's text size: no label is cut to less.
    @ScaledMetric(relativeTo: .caption) private var shortWord: CGFloat = 56

    var body: some View {
        let font = theme.typography.caption.font.monospacedDigit()
        let color = theme.colors.secondaryInk
        Canvas { context, size in
            let offered = (candidates ?? Array(labels.indices)).filter { labels.indices.contains($0) }
            let limit = AxisLabelPlacement.longestLabel(width: size.width, count: offered.count, minimum: shortWord)
            let fitted = offered.map { index in
                AxisLabelPlacement.truncated(labels[index], to: limit) { context.measure($0, font: font).width }
            }
            let texts = fitted.map { context.resolve(Text(verbatim: $0).font(font).foregroundStyle(color)) }
            let widths = texts.map { $0.measure(in: size).width }
            let centres = offered.map { slots.centre($0, count: labels.count, width: size.width) }
            // Packed, only the labels' own widths decide: twelve month numbers all print under twelve columns.
            let placement = density == .packed
                ? AxisLabelPlacement.place(centres: centres, widths: widths, width: size.width, minimumSpacing: 0, gap: AxisLabelPlacement.gap / 2)
                : AxisLabelPlacement.place(centres: centres, widths: widths, width: size.width)
            for placed in placement {
                context.draw(texts[placed.slot], at: CGPoint(x: placed.x, y: size.height / 2), anchor: .leading)
            }
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}

/// Labelled positions under a plot that is not a run of categories: the hours under a day's lanes, the lowest
/// and highest value under a strip of dots. Thinned like every other axis; a `mark` (today, the median) takes
/// the place of any tick it would print over.
struct TickAxisRow: View {
    /// Each tick's place as a share of the row, and its label.
    let ticks: [(fraction: CGFloat, label: String)]
    var mark: (fraction: CGFloat, label: String)?
    /// The mark's colour; nil is the theme's ink.
    var markColor: Color?

    @Environment(\.misotoTheme) private var theme
    @ScaledMetric(relativeTo: .caption) private var height: CGFloat = 16

    var body: some View {
        let font = theme.typography.caption.font.monospacedDigit()
        Canvas { context, size in
            var taken: ClosedRange<CGFloat>?
            if let mark {
                let width = context.measure(mark.label, font: font.weight(.medium)).width
                let x = min(max(mark.fraction * size.width - width / 2, 0), max(size.width - width, 0))
                context.label(mark.label, at: CGPoint(x: x, y: size.height / 2), anchor: .leading, font: font.weight(.medium), color: markColor ?? theme.colors.ink)
                taken = (x - AxisLabelPlacement.gap)...(x + width + AxisLabelPlacement.gap)
            }
            let widths = ticks.map { context.measure($0.label, font: font).width }
            let centres = ticks.map { $0.fraction * size.width }
            for placed in AxisLabelPlacement.place(centres: centres, widths: widths, width: size.width) {
                let span = placed.x...(placed.x + widths[placed.slot])
                if let taken, span.overlaps(taken) { continue }
                context.label(ticks[placed.slot].label, at: CGPoint(x: placed.x, y: size.height / 2), anchor: .leading, font: font, color: theme.colors.secondaryInk)
            }
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
    }
}

/// What a plot says when it has nothing to draw: a quiet line where the marks would be, so an empty chart reads
/// as "no data" rather than as a chart that failed to load.
struct ChartEmptyLabel: View {
    @Environment(\.misotoTheme) private var theme
    @Environment(\.locale) private var locale

    var body: some View {
        Text(verbatim: MisotoChartStrings.noData(locale))
            .font(theme.typography.caption.font)
            .foregroundStyle(theme.colors.tertiaryInk)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .accessibilityHidden(true)
    }
}

/// The series of a chart by name, each beside its colour; with `values`, each also carries its printed figure,
/// so the legend is where a chart without an axis states its numbers.
struct ChartLegend: View {
    struct Item: Identifiable {
        let id: Int
        let name: String
        let color: Color
        var value: String?
    }

    let items: [Item]
    var selected: Int?

    @Environment(\.misotoTheme) private var theme
    @ScaledMetric(relativeTo: .caption) private var swatch: CGFloat = 8

    var body: some View {
        FlowLayout(spacing: theme.spacing.md, lineSpacing: theme.spacing.xs) {
            ForEach(items) { item in
                HStack(spacing: theme.spacing.xs) {
                    Circle()
                        .fill(item.color)
                        .frame(width: swatch, height: swatch)
                    Text(verbatim: item.name)
                        .font(theme.typography.caption.font)
                        .foregroundStyle(theme.colors.secondaryInk)
                    if let value = item.value {
                        Text(verbatim: value)
                            .font(theme.typography.caption.font.monospacedDigit().weight(.medium))
                            .foregroundStyle(theme.colors.ink)
                    }
                }
                .opacity(ChartSelectionRules.emphasis(item.id, selected: selected))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityHidden(true)
    }
}

/// The marks of the charts that share a value axis, drawn into a canvas: bars from their baseline and lines over
/// their areas. `MisotoBarChart`, `MisotoLineChart` and `MisotoComboChart` all draw through here, so a bar is the
/// same bar in each.
enum CartesianMarks {
    struct ValueLabels {
        let format: ChartValueFormat
        let font: Font
        let color: Color
        /// The only categories that print a figure; nil prints every one that fits.
        var only: Set<Int>?
        /// The colour of a highlighted category's figure; nil is `color`.
        var accent: Color?
    }

    /// Bars growing from the baseline, each category starting a little after the one before it.
    static func bars(
        _ context: GraphicsContext,
        in rect: CGRect,
        values: [[Double]],
        colors: [Color],
        arrangement: ChartBarArrangement,
        scale: ChartScale,
        fill: ChartFill,
        radius: CGFloat,
        progress: CGFloat,
        selected: Int?,
        labels: ValueLabels?,
        emphasis: ChartEmphasis = ChartEmphasis(),
        accent: Color? = nil,
        maximumBarWidth: CGFloat? = nil
    ) {
        let marks = BarLayout.vertical(
            values: values,
            arrangement: arrangement,
            scale: scale,
            in: rect,
            maximumBarWidth: maximumBarWidth ?? BarLayout.maximumBarWidth
        )
        let categories = values.map(\.count).max() ?? 0
        let zero = scale.y(min(max(0, scale.lower), scale.upper), in: rect)
        for mark in marks where mark.rect.height > 0 {
            let local = CGFloat(ChartStagger.local(Double(progress), index: mark.category, count: categories))
            var grown = BarLayout.grown(mark.rect, fromY: zero, progress: local)
            let rises = mark.rect.minY < zero
            // A hairline of ground between two segments of a stack, so they read as two.
            if !mark.isOuter, grown.height > 2 { grown = grown.insetBy(dx: 0, dy: 0.5) }
            guard grown.height > 0 else { continue }
            let path = barPath(grown, radius: mark.isOuter ? radius : 0, roundsTop: rises)
            let own = colors.isEmpty ? Color.primary : colors[mark.series % colors.count]
            // The category set apart takes the palette's accent, when it has one.
            let color = emphasis.highlighted.contains(mark.category) ? accent ?? own : own
            context.fill(
                path,
                color: color,
                style: fill,
                from: CGPoint(x: grown.midX, y: rises ? grown.minY : grown.maxY),
                to: CGPoint(x: grown.midX, y: rises ? grown.maxY : grown.minY),
                // One category set apart (the peak hour, the latest month): the rest stand a step back.
                opacity: ChartSelectionRules.emphasis(mark.category, selected: selected) * emphasis.tone(mark.category)
            )
        }
        guard let labels, arrangement != .percent, progress > 0 else { return }
        // One figure per bar, or per stack: its own value on its own end.
        let printed: [(category: Int, value: Double, rect: CGRect)]
        if arrangement == .stacked {
            let totals = BarLayout.stackTotals(values)
            printed = totals.indices.compactMap { category in
                let stack = marks.filter { $0.category == category }
                guard let top = stack.map(\.rect.minY).min(), let first = stack.first else { return nil }
                return (category, totals[category], CGRect(x: first.rect.minX, y: top, width: first.rect.width, height: zero - top))
            }
        } else {
            printed = marks.map { mark in
                let series = values[mark.series]
                return (mark.category, series.indices.contains(mark.category) ? series[mark.category] : 0, mark.rect)
            }
        }
        let texts = printed.map { labels.format($0.value) }
        let widths = texts.map { context.measure($0, font: labels.font).width }
        let slot = rect.width / CGFloat(max(printed.count, 1))
        // When the figures cannot all stand side by side, the extremes and the selected mark keep theirs.
        let crowded = widths.contains { $0 + 4 > slot }
        let high = printed.max { $0.value < $1.value }?.value
        let low = printed.min { $0.value < $1.value }?.value
        for (index, item) in printed.enumerated() {
            if let only = labels.only {
                // The named marks carry their figure until a finger asks about another; then the callout says it.
                guard only.contains(item.category), selected == nil || selected == item.category else { continue }
            } else if crowded, item.value != high, item.value != low, item.category != selected {
                continue
            }
            let local = CGFloat(ChartStagger.local(Double(progress), index: item.category, count: categories))
            let grown = BarLayout.grown(item.rect, fromY: zero, progress: local)
            // A bar hanging under zero carries its figure under it, unless that would leave the plot: then the
            // figure stands on the zero line, over the bar.
            let height = context.measure(texts[index], font: labels.font).height
            let below = item.value < 0 && grown.maxY + 3 + height <= rect.maxY
            let onZero = item.value < 0 && !below
            var layer = context
            layer.opacity = Double(local) * ChartSelectionRules.emphasis(item.category, selected: selected)
            let x = min(max(grown.midX, rect.minX + widths[index] / 2), rect.maxX - widths[index] / 2)
            layer.label(
                texts[index],
                at: CGPoint(x: x, y: below ? grown.maxY + 3 : (onZero ? zero : grown.minY) - 3),
                anchor: below ? .top : .bottom,
                font: labels.font,
                color: emphasis.highlighted.contains(item.category) ? labels.accent ?? labels.color : labels.color
            )
        }
    }

    /// Lines drawing on from the leading edge, over their areas when they have one.
    static func lines(
        _ context: GraphicsContext,
        in rect: CGRect,
        values: [[Double]],
        colors: [Color],
        scale: ChartScale,
        slots: ChartSlots,
        interpolation: ChartInterpolation,
        stroke: ChartStroke,
        area: ChartFill?,
        stacked: Bool,
        showsPoints: Bool,
        progress: CGFloat,
        selected: Int?,
        ink: ChartInk,
        reference: Double? = nil,
        extremes: ValueLabels? = nil,
        provisionalLast: Bool = false,
        measured: [[Bool]]? = nil
    ) {
        if let reference, reference.isFinite {
            // The line every point is read against: a mean, a target, a budget.
            let y = scale.y(reference, in: rect)
            var rule = Path()
            rule.move(to: CGPoint(x: rect.minX, y: y))
            rule.addLine(to: CGPoint(x: rect.maxX, y: y))
            context.stroke(rule, with: .color(ink.baseline), style: StrokeStyle(lineWidth: ink.hairline * 2, dash: ChartMetrics.dash))
        }
        guard progress > 0 else { return }
        // Stacked, each series stands on the sum of those before it.
        var tops: [[Double]] = []
        for series in values {
            if stacked, let below = tops.last {
                tops.append(series.indices.map { series[$0] + (below.indices.contains($0) ? below[$0] : 0) })
            } else {
                tops.append(series)
            }
        }
        let points = tops.map { ChartPath.points($0, scale: scale, slots: slots, in: rect) }
        let baseline = scale.y(min(max(0, scale.lower), scale.upper), in: rect)
        let bleed = ChartMetrics.glowRadius * 2
        // Which points of a series are readings. A stack has no gaps: a part that is missing is a part of nothing.
        func readings(_ index: Int) -> [Bool] {
            let count = points[index].count
            guard !stacked, let measured, measured.indices.contains(index) else { return Array(repeating: true, count: count) }
            return (0..<count).map { measured[index].indices.contains($0) ? measured[index][$0] : true }
        }

        // The reveal: everything left of the progress, with room for a halo and a dot past the plot's edges.
        var revealed = context
        let reveal = rect.minX - bleed + (rect.width + 2 * bleed) * progress
        revealed.clip(to: Path(CGRect(x: rect.minX - bleed, y: rect.minY - bleed, width: reveal - rect.minX + bleed, height: rect.height + 2 * bleed)))

        if let area {
            for index in points.indices.reversed() where points[index].count > 1 {
                let top = points[index].map(\.y).min() ?? rect.minY
                // One area per run of readings: a gap in the line is a gap in the ground under it.
                let paths = stacked && index > 0
                    ? [ChartPath.band(top: points[index], bottom: points[index - 1], interpolation: interpolation)]
                    : RangeBandLayout.runs(readings(index)).filter { $0.count > 1 }.map {
                        ChartPath.area(Array(points[index][$0]), baseline: baseline, interpolation: interpolation)
                    }
                for path in paths {
                    revealed.fill(
                        path,
                        color: colors[index % colors.count],
                        style: area,
                        from: CGPoint(x: rect.midX, y: top),
                        to: CGPoint(x: rect.midX, y: baseline),
                        opacity: ChartMetrics.areaOpacity
                    )
                }
            }
        }
        if let selected, let x = points.first.flatMap({ $0.indices.contains(selected) ? $0[selected].x : nil }) {
            var rule = Path()
            rule.move(to: CGPoint(x: x, y: rect.minY))
            rule.addLine(to: CGPoint(x: x, y: rect.maxY))
            context.stroke(rule, with: .color(ink.baseline), lineWidth: ink.hairline)
        }
        for index in points.indices {
            let color = colors[index % colors.count]
            let isReading = readings(index)
            let count = points[index].count
            // A last point still running (a month seventeen days old) is not a point of the trend: the line
            // reaches it dashed and it is drawn hollow, so the trajectory does not end in a nose-dive.
            let provisional = provisionalLast && count > 2 && isReading[count - 1]
            let settled = provisional ? count - 1 : count
            // The line is drawn one run of readings at a time: it breaks over a category nobody measured rather
            // than slope across it.
            let runs = RangeBandLayout.runs(Array(isReading.prefix(settled)))
            for run in runs where run.count > 1 {
                revealed.stroke(ChartPath.line(Array(points[index][run]), interpolation: interpolation), color: color, style: stroke)
            }
            if provisional, let last = points[index].last {
                if isReading[count - 2] {
                    var tail = Path()
                    tail.move(to: points[index][count - 2])
                    tail.addLine(to: last)
                    revealed.stroke(tail, color: color, style: .dashed)
                }
                if selected != count - 1 {
                    revealed.ring(at: last, radius: ChartMetrics.dotRadius, color: color, lineWidth: ChartMetrics.lineWidth * 0.75)
                }
            }
            // A reading alone between two gaps has no line to stand on: it is the point it is.
            for run in runs where showsPoints || count == 1 || run.count == 1 {
                for point in points[index][run] {
                    revealed.fill(dot(point, radius: ChartMetrics.dotRadius), with: .color(color))
                }
            }
            if let extremes, index == 0, selected == nil, values.indices.contains(0) {
                // The highest and the lowest settled point carry their values: a line with a shape and no
                // figure on it leaves the reader the axis alone to judge by.
                let measured = values[0].indices.dropLast(provisional ? 1 : 0).filter {
                    values[0][$0].isFinite && isReading.indices.contains($0) && isReading[$0]
                }
                if let high = measured.max(by: { values[0][$0] < values[0][$1] }),
                   let low = measured.min(by: { values[0][$0] < values[0][$1] }),
                   values[0][high] > values[0][low] {
                    figure(revealed, extremes.format(values[0][high]), at: points[0][high], above: true, in: rect, labels: extremes)
                    figure(revealed, extremes.format(values[0][low]), at: points[0][low], above: false, in: rect, labels: extremes)
                }
            }
            if let selected, points[index].indices.contains(selected), isReading[selected] {
                let point = points[index][selected]
                revealed.ring(at: point, radius: ChartMetrics.selectedDotRadius, color: color)
            }
        }
    }

    /// A reading's figure beside its point: above a high, below a low, and held inside the plot's edges. A low
    /// on the plot's floor has no room beneath it, so its figure stands beside the point instead.
    static func figure(_ context: GraphicsContext, _ text: String, at point: CGPoint, above: Bool, in rect: CGRect, labels: ValueLabels) {
        let size = context.measure(text, font: labels.font)
        context.fill(dot(point, radius: ChartMetrics.dotRadius * 0.75), with: .color(labels.color))
        let gap = ChartMetrics.dotRadius + 2
        if above || point.y + gap + size.height <= rect.maxY {
            let x = min(max(point.x, rect.minX + size.width / 2), rect.maxX - size.width / 2)
            // A figure over the plot's highest point stays whole: it stops at the canvas's top edge.
            let y = above ? max(point.y - gap, size.height) : point.y + gap
            context.label(text, at: CGPoint(x: x, y: y), anchor: above ? .bottom : .top, font: labels.font, color: labels.color)
        } else {
            let leads = point.x + gap + size.width <= rect.maxX
            context.label(
                text,
                at: CGPoint(x: point.x + (leads ? gap : -gap), y: min(point.y, rect.maxY - size.height / 2)),
                anchor: leads ? .leading : .trailing,
                font: labels.font,
                color: labels.color
            )
        }
    }

    static func dot(_ centre: CGPoint, radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
    }
}

extension ChartInk {
    /// The colour of each series in order: its own, or the palette's.
    func colors(_ series: [ChartSeries], offset: Int = 0) -> [Color] {
        series.indices.map { self.series($0 + offset, explicit: series[$0].color) }
    }
}

/// "Mar · 1,204" for one series, "Mar · Food 120 · Rent 300" for several. A category a series has no reading
/// for says so, in `locale`.
func calloutLine(category: String, series: [ChartSeries], index: Int, format: ChartValueFormat, locale: Locale = .current) -> String {
    func stated(_ value: Double) -> String {
        value.isFinite ? format(value) : MisotoChartStrings.noReading(locale)
    }
    let readings = series.compactMap { series -> String? in
        guard series.values.indices.contains(index) else { return nil }
        return "\(series.name) \(stated(series.values[index]))"
    }
    if series.count == 1, let only = series.first, only.values.indices.contains(index) {
        return ChartCallout.line(category, stated(only.values[index]))
    }
    return ([category] + readings).filter { !$0.isEmpty }.joined(separator: " · ")
}
