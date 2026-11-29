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
    let callout: String?
    let selected: Int?
    let select: (Int?) -> Void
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
    let callout: String?
    let selected: Int?
    let select: (Int?) -> Void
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
                            for tick in scale.ticks {
                                let y = scale.y(tick, in: rect)
                                var line = Path()
                                line.move(to: CGPoint(x: rect.minX, y: y))
                                line.addLine(to: CGPoint(x: rect.maxX, y: y))
                                let isBase = tick == 0 || (tick == scale.lower && scale.lower > 0)
                                context.stroke(line, with: .color(isBase ? ink.baseline : ink.grid), lineWidth: ink.hairline)
                            }
                        }
                        plot(rect)
                    }
                    .chartPointer { point, pointer in
                        let hit = slots.index(
                            at: point.x,
                            count: categories.count,
                            width: proxy.size.width,
                            clamped: pointer == .scrub
                        )
                        select(ChartSelectionRules.after(pointer, hit: hit, current: selected))
                    }
                }
                .frame(height: height)
                .alignmentGuide(.plotTop) { $0[.top] }
                CategoryAxisRow(labels: categories, slots: slots)
            }
            ValueAxisLabels(scale: scale, format: tickFormat, topInset: topInset)
                .frame(height: height)
                .alignmentGuide(.plotTop) { $0[.top] }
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

    @Environment(\.misotoTheme) private var theme

    var body: some View {
        let font = theme.typography.caption.font.monospacedDigit()
        ZStack {
            ForEach(scale.ticks, id: \.self) { tick in
                Text(verbatim: format(tick)).font(font).hidden()
            }
        }
        .frame(maxHeight: .infinity)
        .overlay {
            GeometryReader { proxy in
                let rect = CGRect(x: 0, y: topInset, width: proxy.size.width, height: max(proxy.size.height - topInset, 1))
                ForEach(scale.ticks, id: \.self) { tick in
                    Text(verbatim: format(tick))
                        .font(font)
                        .foregroundStyle(theme.colors.secondaryInk)
                        .fixedSize()
                        .frame(width: proxy.size.width, alignment: .leading)
                        .position(x: proxy.size.width / 2, y: scale.y(tick, in: rect))
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A chart's category labels on one caption line under its plot, thinned to the width by
/// ``AxisLabelPlacement``. The plot spans the same width, so the marks and their labels share one geometry.
struct CategoryAxisRow: View {
    let labels: [String]
    var slots: ChartSlots = .bands

    @Environment(\.misotoTheme) private var theme
    @ScaledMetric(relativeTo: .caption) private var height: CGFloat = 16

    var body: some View {
        let font = theme.typography.caption.font.monospacedDigit()
        let color = theme.colors.secondaryInk
        Canvas { context, size in
            let texts = labels.map { context.resolve(Text(verbatim: $0).font(font).foregroundStyle(color)) }
            let widths = texts.map { $0.measure(in: size).width }
            let centres = labels.indices.map { slots.centre($0, count: labels.count, width: size.width) }
            for placed in AxisLabelPlacement.place(centres: centres, widths: widths, width: size.width) {
                context.draw(texts[placed.slot], at: CGPoint(x: placed.x, y: size.height / 2), anchor: .leading)
            }
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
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
        labels: ValueLabels?
    ) {
        let marks = BarLayout.vertical(values: values, arrangement: arrangement, scale: scale, in: rect)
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
            let color = colors.isEmpty ? Color.primary : colors[mark.series % colors.count]
            context.fill(
                path,
                color: color,
                style: fill,
                from: CGPoint(x: grown.midX, y: rises ? grown.minY : grown.maxY),
                to: CGPoint(x: grown.midX, y: rises ? grown.maxY : grown.minY),
                opacity: ChartSelectionRules.emphasis(mark.category, selected: selected)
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
            if crowded, item.value != high, item.value != low, item.category != selected { continue }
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
                color: labels.color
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
        ink: ChartInk
    ) {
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

        // The reveal: everything left of the progress, with room for a halo and a dot past the plot's edges.
        var revealed = context
        let reveal = rect.minX - bleed + (rect.width + 2 * bleed) * progress
        revealed.clip(to: Path(CGRect(x: rect.minX - bleed, y: rect.minY - bleed, width: reveal - rect.minX + bleed, height: rect.height + 2 * bleed)))

        if let area {
            for index in points.indices.reversed() where points[index].count > 1 {
                let path = stacked && index > 0
                    ? ChartPath.band(top: points[index], bottom: points[index - 1], interpolation: interpolation)
                    : ChartPath.area(points[index], baseline: baseline, interpolation: interpolation)
                let top = points[index].map(\.y).min() ?? rect.minY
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
        if let selected, let x = points.first.flatMap({ $0.indices.contains(selected) ? $0[selected].x : nil }) {
            var rule = Path()
            rule.move(to: CGPoint(x: x, y: rect.minY))
            rule.addLine(to: CGPoint(x: x, y: rect.maxY))
            context.stroke(rule, with: .color(ink.baseline), lineWidth: ink.hairline)
        }
        for index in points.indices {
            let color = colors[index % colors.count]
            if points[index].count > 1 {
                revealed.stroke(ChartPath.line(points[index], interpolation: interpolation), color: color, style: stroke)
            }
            if showsPoints || points[index].count == 1 {
                for point in points[index] {
                    revealed.fill(dot(point, radius: ChartMetrics.dotRadius), with: .color(color))
                }
            }
            if let selected, points[index].indices.contains(selected) {
                let point = points[index][selected]
                revealed.ring(at: point, radius: ChartMetrics.selectedDotRadius, color: color)
            }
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

/// "Mar · 1,204" for one series, "Mar · Food 120 · Rent 300" for several.
func calloutLine(category: String, series: [ChartSeries], index: Int, format: ChartValueFormat) -> String {
    let readings = series.compactMap { series -> String? in
        guard series.values.indices.contains(index) else { return nil }
        return "\(series.name) \(format(series.values[index]))"
    }
    if series.count == 1, let only = series.first, only.values.indices.contains(index) {
        return ChartCallout.line(category, format(only.values[index]))
    }
    return ([category] + readings).filter { !$0.isEmpty }.joined(separator: " · ")
}
