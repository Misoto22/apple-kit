import MisotoMotion
import MisotoTheme
import SwiftUI

/// Shares of a whole as a ring with a figure in its centre, or as a pie when `ringRatio` is zero. Each slice's
/// value and share is printed in the legend beneath, so the chart states its numbers without an axis.
///
/// The slices sweep round from twelve o'clock when the chart arrives and unwind when it collapses. A tap or a
/// scrub on a slice lifts it and reads it in the centre.
public struct MisotoDonutChart: View {
    private let data: [ChartDatum]
    private let ringRatio: CGFloat
    private let centerValue: String?
    private let centerLabel: String?
    private let showsLegend: Bool
    private let format: ChartValueFormat
    private let diameter: CGFloat
    private let title: String?

    @ChartSelectionState private var selected: Int?
    @Environment(\.misotoTheme) private var theme
    @Environment(\.chartPalette) private var palette
    @ReduceMotion private var reduceMotion

    /// How far a selected slice stands out from the ring.
    private static let lift: CGFloat = 4

    /// - Parameters:
    ///   - ringRatio: The hole's radius as a share of the ring's, 0 to 0.9. Zero draws a pie, which has no
    ///     centre figure and reads its selection on a line above instead.
    ///   - centerValue: The figure in the hole; nil prints the total.
    ///   - centerLabel: What that figure is, under it.
    ///   - title: What VoiceOver calls the chart. It is spoken, not drawn.
    public init(
        _ data: [ChartDatum],
        ringRatio: CGFloat = 0.64,
        centerValue: String? = nil,
        centerLabel: String? = nil,
        showsLegend: Bool = true,
        format: ChartValueFormat = .number,
        diameter: CGFloat = 180,
        title: String? = nil,
        selection: Binding<Int?>? = nil
    ) {
        self.data = data
        self.ringRatio = min(max(ringRatio, 0), 0.9)
        self.centerValue = centerValue
        self.centerLabel = centerLabel
        self.showsLegend = showsLegend
        self.format = format
        self.diameter = diameter
        self.title = title
        self._selected = ChartSelectionState(selection)
    }

    private var values: [Double] { data.map { $0.value.isFinite ? max($0.value, 0) : 0 } }
    private var total: Double { values.reduce(0, +) }
    private var current: Int? { ChartSelectionRules.valid(selected, count: data.count) }

    private func share(_ index: Int) -> String {
        ChartValueFormat.percent(total > 0 ? values[index] / total : 0)
    }

    private func reading(_ index: Int) -> String {
        "\(ChartCallout.line(data[index].label, format(values[index]))) · \(share(index))"
    }

    public var body: some View {
        let ink = ChartInk(theme: theme, palette: palette)
        let colors = data.indices.map { ink.series($0, explicit: data[$0].color) }
        VStack(alignment: .center, spacing: theme.spacing.sm) {
            if ringRatio == 0 {
                ChartCallout(text: current.map(reading))
            }
            ChartEntrance { progress in
                AnimatedValues([values]) { live in
                    Canvas { context, size in
                        Self.draw(
                            context,
                            size: size,
                            values: live.first ?? [],
                            colors: colors,
                            ringRatio: ringRatio,
                            progress: progress,
                            selected: current,
                            track: ink.track
                        )
                    }
                }
                .chartDataAnimation([values], reduceMotion: reduceMotion)
            }
            .frame(width: diameter, height: diameter)
            .overlay { if ringRatio > 0 { centre } }
            .chartPointer { point, pointer in
                let centre = CGPoint(x: diameter / 2, y: diameter / 2)
                let outer = diameter / 2
                // A scrub follows the angle wherever the finger is; a tap has to land on the ring.
                let hit = PolarMath.slice(
                    at: point,
                    centre: centre,
                    inner: pointer == .scrub ? 0 : outer * ringRatio - Self.lift,
                    outer: pointer == .scrub ? .infinity : outer,
                    slices: PolarMath.slices(values)
                )
                _selected.set(ChartSelectionRules.after(pointer, hit: hit, current: current), by: pointer)
            }
            if showsLegend {
                ChartLegend(
                    items: data.indices.map {
                        .init(id: $0, name: data[$0].label, color: colors[$0], value: "\(format(values[$0])) · \(share($0))")
                    },
                    selected: current
                )
            }
        }
        .frame(maxWidth: .infinity)
        .chartSelectionHaptic(_selected.taps)
        .chartAccessibility(
            ChartDescription(title: title, categories: data.map(\.label), values: values, format: format),
            reading: current.map(reading),
            count: data.count,
            selection: { current },
            select: { selected = $0 }
        )
    }

    /// The figure in the hole: the selected slice when there is one, the caller's figure or the total otherwise.
    private var centre: some View {
        let figure = current.map { format(values[$0]) } ?? centerValue ?? format(total)
        let caption = current.map { "\(data[$0].label) · \(share($0))" } ?? centerLabel
        return VStack(spacing: 0) {
            Text(verbatim: figure)
                .font(theme.typography.title.font.monospacedDigit())
                .foregroundStyle(theme.colors.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let caption {
                Text(verbatim: caption)
                    .font(theme.typography.caption.font)
                    .foregroundStyle(theme.colors.secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .frame(width: diameter * ringRatio - theme.spacing.md)
        .dynamicTypeSize(...ChartMetrics.geometryTextCeiling)
        .transaction { $0.animation = nil }
        .allowsHitTesting(false)
    }

    private static func draw(
        _ context: GraphicsContext,
        size: CGSize,
        values: [Double],
        colors: [Color],
        ringRatio: CGFloat,
        progress: CGFloat,
        selected: Int?,
        track: Color
    ) {
        let centre = CGPoint(x: size.width / 2, y: size.height / 2)
        let outer = min(size.width, size.height) / 2 - lift
        let inner = outer * ringRatio
        let slices = PolarMath.slices(values, sweep: 2 * .pi * progress)
        guard outer > 0 else { return }
        if slices.isEmpty {
            // Nothing to share out: the empty ring, so the chart keeps its place.
            var ring = Path(ellipseIn: CGRect(x: centre.x - outer, y: centre.y - outer, width: outer * 2, height: outer * 2))
            if inner > 0 {
                ring.addEllipse(in: CGRect(x: centre.x - inner, y: centre.y - inner, width: inner * 2, height: inner * 2))
            }
            context.fill(ring, with: .color(track), style: FillStyle(eoFill: true))
            return
        }
        let corner = ChartMetrics.sliceCorner
        let single = values.filter { $0 > 0 }.count == 1
        for (index, angles) in slices.enumerated() where angles.upperBound > angles.lowerBound {
            let reach = index == selected ? lift : 0
            let color = colors[index % colors.count].opacity(ChartSelectionRules.emphasis(index, selected: selected))
            // Inset by the gap and the corner, then stroked by the corner: the stroke rounds the corners and
            // gives back the inset, leaving the gap.
            let inset = single ? corner : ChartMetrics.sliceGap / 2 + corner
            let path = PolarMath.sector(
                centre: centre,
                inner: inner > 0 ? inner : 0,
                outer: outer + reach,
                angles: angles,
                inset: inset
            )
            if path.isEmpty {
                // Too thin for a rounded body: a sliver the width of its share, so a small value is still drawn.
                let sliver = PolarMath.sector(centre: centre, inner: inner, outer: outer + reach, angles: angles, inset: 0)
                context.fill(sliver, with: .color(color))
            } else {
                // One shape, filled once: a colour with alpha must not be laid over itself where the two meet.
                let rounded = path.strokedPath(StrokeStyle(lineWidth: corner * 2, lineJoin: .round)).union(path)
                context.fill(rounded, with: .color(color))
            }
        }
    }
}

/// How a gauge's arc runs.
public enum ChartGaugeShape: Sendable, Hashable {
    /// A full ring from twelve o'clock.
    case ring
    /// A half ring from nine o'clock to three, with its range's ends printed under it.
    case semicircle
}

/// One value against a range, as an arc with the figure in its centre: a goal, a share used, a score.
///
/// The arc sweeps to its value when the gauge arrives and when the value changes, and unwinds on collapse.
public struct MisotoGauge: View {
    private let value: Double
    private let range: ClosedRange<Double>
    private let shape: ChartGaugeShape
    private let label: String?
    private let color: Color?
    private let format: ChartValueFormat
    private let diameter: CGFloat
    private let title: String?

    @Environment(\.misotoTheme) private var theme
    @Environment(\.chartPalette) private var palette
    @Environment(\.locale) private var locale
    @ReduceMotion private var reduceMotion

    /// The arc's thickness as a share of the diameter.
    private static let thickness: CGFloat = 0.1

    /// - Parameters:
    ///   - range: The value at an empty arc and at a full one.
    ///   - label: What the figure is, under it.
    ///   - format: How the figure and the range's ends are printed; the default reads a share of one as a percentage.
    ///   - title: What VoiceOver calls the gauge. It is spoken, not drawn.
    public init(
        value: Double,
        in range: ClosedRange<Double> = 0...1,
        shape: ChartGaugeShape = .ring,
        label: String? = nil,
        color: Color? = nil,
        format: ChartValueFormat = .percent,
        diameter: CGFloat = 140,
        title: String? = nil
    ) {
        self.value = value
        self.range = range
        self.shape = shape
        self.label = label
        self.color = color
        self.format = format
        self.diameter = diameter
        self.title = title
    }

    /// The share of the arc the value fills.
    static func fraction(_ value: Double, in range: ClosedRange<Double>) -> Double {
        guard value.isFinite, range.upperBound > range.lowerBound else { return 0 }
        return min(max((value - range.lowerBound) / (range.upperBound - range.lowerBound), 0), 1)
    }

    public var body: some View {
        let ink = ChartInk(theme: theme, palette: palette)
        let tint = ink.series(0, explicit: color)
        let line = diameter * Self.thickness
        let isHalf = shape == .semicircle
        VStack(spacing: theme.spacing.xs) {
            ChartEntrance { progress in
                AnimatedValues([[Self.fraction(value, in: range)]]) { live in
                    Canvas { context, size in
                        let radius = (size.width - line) / 2
                        let centre = CGPoint(x: size.width / 2, y: isHalf ? size.height - line / 2 : size.height / 2)
                        let start: CGFloat = isHalf ? .pi : PolarMath.top
                        let sweep: CGFloat = isHalf ? .pi : 2 * .pi
                        let stroke = StrokeStyle(lineWidth: line, lineCap: .round)
                        var track = Path()
                        track.addArc(center: centre, radius: radius, startAngle: .radians(start), endAngle: .radians(start + sweep), clockwise: false)
                        context.stroke(track, with: .color(ink.track), style: stroke)
                        let filled = CGFloat(live.first?.first ?? 0) * progress
                        guard filled > 0 else { return }
                        var arc = Path()
                        arc.addArc(center: centre, radius: radius, startAngle: .radians(start), endAngle: .radians(start + sweep * filled), clockwise: false)
                        context.stroke(arc, with: .color(tint), style: stroke)
                    }
                }
                .chartDataAnimation([[value]], reduceMotion: reduceMotion)
            }
            .frame(width: diameter, height: isHalf ? diameter / 2 + line / 2 : diameter)
            .overlay(alignment: isHalf ? .bottom : .center) {
                VStack(spacing: 0) {
                    Text(verbatim: format(value))
                        .font(theme.typography.title.font.monospacedDigit())
                        .foregroundStyle(theme.colors.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .numericRoll()
                        .animation(Motion.unless(reduceMotion, Motion.snappy), value: value)
                    if let label {
                        Text(verbatim: label)
                            .font(theme.typography.caption.font)
                            .foregroundStyle(theme.colors.secondaryInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
                .frame(width: diameter - line * 2 - theme.spacing.md)
                .dynamicTypeSize(...ChartMetrics.geometryTextCeiling)
            }
            if isHalf {
                // The range's ends under the arc's ends: the gauge's scale.
                HStack {
                    Text(verbatim: format(range.lowerBound))
                    Spacer()
                    Text(verbatim: format(range.upperBound))
                }
                .font(ink.labelFont)
                .foregroundStyle(theme.colors.secondaryInk)
                .frame(width: diameter)
                .dynamicTypeSize(...ChartMetrics.geometryTextCeiling)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title ?? label ?? MisotoChartStrings.chart(locale))
        .accessibilityValue(format(value))
        .accessibilityChartDescriptor(description)
    }

    private var description: ChartDescription {
        var description = ChartDescription(title: title ?? label, categories: [label ?? title ?? ""], values: [value], format: format)
        description.locale = locale
        return description
    }
}

/// Several values against one maximum, as concentric arcs: goals met, quotas used, scores out of a hundred.
/// Each ring's value is printed in the legend beneath; the first is outermost.
///
/// The arcs sweep round one after another when the chart arrives and unwind when it collapses. A tap or a scrub
/// names one ring in the centre.
public struct MisotoRadialBarChart: View {
    private let data: [ChartDatum]
    private let maximum: Double?
    private let centerValue: String?
    private let centerLabel: String?
    private let format: ChartValueFormat
    private let diameter: CGFloat
    private let title: String?

    @ChartSelectionState private var selected: Int?
    @Environment(\.misotoTheme) private var theme
    @Environment(\.chartPalette) private var palette
    @ReduceMotion private var reduceMotion

    /// The hole's radius as a share of the chart's, and the space between two rings.
    private static let hole: CGFloat = 0.42
    private static let gap: CGFloat = 4

    /// - Parameters:
    ///   - maximum: The value of a full ring; nil rounds up from the data.
    ///   - centerValue: The figure in the hole while no ring is selected.
    ///   - centerLabel: What that figure is, under it.
    ///   - title: What VoiceOver calls the chart. It is spoken, not drawn.
    public init(
        _ data: [ChartDatum],
        maximum: Double? = nil,
        centerValue: String? = nil,
        centerLabel: String? = nil,
        format: ChartValueFormat = .number,
        diameter: CGFloat = 180,
        title: String? = nil,
        selection: Binding<Int?>? = nil
    ) {
        self.data = data
        self.maximum = maximum
        self.centerValue = centerValue
        self.centerLabel = centerLabel
        self.format = format
        self.diameter = diameter
        self.title = title
        self._selected = ChartSelectionState(selection)
    }

    private var values: [Double] { data.map { $0.value.isFinite ? max($0.value, 0) : 0 } }
    private var current: Int? { ChartSelectionRules.valid(selected, count: data.count) }
    private var full: Double {
        if let maximum, maximum > 0 { return maximum }
        return ChartScale.nice(values).upper
    }

    private func reading(_ index: Int) -> String {
        ChartCallout.line(data[index].label, format(values[index]))
    }

    public var body: some View {
        let ink = ChartInk(theme: theme, palette: palette)
        let colors = data.indices.map { ink.series($0, explicit: data[$0].color) }
        let full = full
        let outer = diameter / 2
        let thickness = PolarMath.ringThickness(count: data.count, outer: outer, hole: Self.hole, gap: Self.gap)
        VStack(alignment: .center, spacing: theme.spacing.sm) {
            ChartEntrance { progress in
                AnimatedValues([values]) { live in
                    Canvas { context, size in
                        let centre = CGPoint(x: size.width / 2, y: size.height / 2)
                        let shares = live.first ?? []
                        for index in data.indices {
                            let radius = PolarMath.ringRadius(index, outer: outer, thickness: thickness, gap: Self.gap)
                            guard radius > 0 else { continue }
                            let emphasis = ChartSelectionRules.emphasis(index, selected: current)
                            let stroke = StrokeStyle(lineWidth: thickness, lineCap: .round)
                            let track = Path(ellipseIn: CGRect(x: centre.x - radius, y: centre.y - radius, width: radius * 2, height: radius * 2))
                            context.stroke(track, with: .color(ink.track.opacity(emphasis)), lineWidth: thickness)
                            let local = CGFloat(ChartStagger.local(Double(progress), index: index, count: data.count))
                            let share = full > 0 && shares.indices.contains(index) ? min(max(shares[index] / full, 0), 1) : 0
                            let sweep = CGFloat(share) * local
                            guard sweep > 0 else { continue }
                            var arc = Path()
                            arc.addArc(
                                center: centre,
                                radius: radius,
                                startAngle: .radians(PolarMath.top),
                                endAngle: .radians(PolarMath.top + 2 * .pi * sweep),
                                clockwise: false
                            )
                            context.stroke(arc, with: .color(colors[index].opacity(emphasis)), style: stroke)
                        }
                    }
                }
                .chartDataAnimation([values], reduceMotion: reduceMotion)
            }
            .frame(width: diameter, height: diameter)
            .overlay {
                let figure = current.map { format(values[$0]) } ?? centerValue
                let caption = current.map { data[$0].label } ?? centerLabel
                VStack(spacing: 0) {
                    if let figure {
                        Text(verbatim: figure)
                            .font(theme.typography.headline.font.monospacedDigit())
                            .foregroundStyle(theme.colors.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    if let caption {
                        Text(verbatim: caption)
                            .font(theme.typography.caption.font)
                            .foregroundStyle(theme.colors.secondaryInk)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
                .frame(width: diameter * Self.hole - theme.spacing.sm)
                .dynamicTypeSize(...ChartMetrics.geometryTextCeiling)
                .transaction { $0.animation = nil }
                .allowsHitTesting(false)
            }
            .chartPointer { point, pointer in
                let hit = PolarMath.ringIndex(
                    at: point,
                    centre: CGPoint(x: outer, y: outer),
                    outer: outer,
                    thickness: thickness,
                    gap: Self.gap,
                    count: data.count
                )
                _selected.set(ChartSelectionRules.after(pointer, hit: hit, current: current), by: pointer)
            }
            ChartLegend(
                items: data.indices.map { .init(id: $0, name: data[$0].label, color: colors[$0], value: format(values[$0])) },
                selected: current
            )
        }
        .frame(maxWidth: .infinity)
        .chartSelectionHaptic(_selected.taps)
        .chartAccessibility(
            ChartDescription(title: title, categories: data.map(\.label), values: values, format: format),
            reading: current.map(reading),
            count: data.count,
            selection: { current },
            select: { selected = $0 }
        )
    }
}

/// The rings of a radar's scale.
public enum ChartRadarGrid: Sendable, Hashable {
    /// Straight between the spokes: the rings are the polygon a full reading would draw.
    case polygon
    case circle
}

/// One or more readings across a fixed set of axes, as closed polygons over a ring scale.
///
/// Only the radii carry data: the area a polygon encloses changes with the order of the axes, so the axes and
/// their order should come from the subject, never from the data. The rings print the scale; a tap or a scrub
/// names one axis and reads every series on it.
public struct MisotoRadarChart: View {
    private let axes: [String]
    private let series: [ChartSeries]
    private let maximum: Double?
    private let grid: ChartRadarGrid
    private let filled: Bool
    private let showsLegend: Bool
    private let format: ChartValueFormat
    private let diameter: CGFloat
    private let title: String?

    @ChartSelectionState private var selected: Int?
    @Environment(\.misotoTheme) private var theme
    @Environment(\.chartPalette) private var palette
    @ReduceMotion private var reduceMotion

    /// - Parameters:
    ///   - axes: The axis names, clockwise from twelve o'clock. Three or more.
    ///   - maximum: The value at the outer ring; nil rounds up from the data.
    ///   - filled: Washes each polygon in its colour; off draws outlines only, which reads better past two series.
    ///   - showsLegend: Names the series under the chart when there are several. Turn it off where the page
    ///     states the series itself (rows beneath that carry each one's figures).
    ///   - title: What VoiceOver calls the chart. It is spoken, not drawn.
    public init(
        axes: [String],
        series: [ChartSeries],
        maximum: Double? = nil,
        grid: ChartRadarGrid = .polygon,
        filled: Bool = true,
        showsLegend: Bool = true,
        format: ChartValueFormat = .number,
        diameter: CGFloat = 260,
        title: String? = nil,
        selection: Binding<Int?>? = nil
    ) {
        self.axes = axes
        self.series = series
        self.maximum = maximum
        self.grid = grid
        self.filled = filled
        self.showsLegend = showsLegend
        self.format = format
        self.diameter = diameter
        self.title = title
        self._selected = ChartSelectionState(selection)
    }

    private var values: [[Double]] { series.map(\.values) }
    private var current: Int? { ChartSelectionRules.valid(selected, count: axes.count) }

    private var scale: ChartScale {
        if let maximum, maximum > 0 {
            return ChartScale(lower: 0, upper: maximum, ticks: [0, maximum / 2, maximum])
        }
        return .nice(values.flatMap { $0 }.map { max($0, 0) }, target: 3)
    }

    private func reading(_ index: Int) -> String {
        calloutLine(category: axes[index], series: series, index: index, format: format)
    }

    public var body: some View {
        let ink = ChartInk(theme: theme, palette: palette)
        let colors = ink.colors(series)
        let scale = scale
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            ChartCallout(text: current.map(reading))
            ChartEntrance { progress in
                AnimatedValues(values) { live in
                    Canvas { context, size in
                        Self.draw(
                            context,
                            size: size,
                            axes: axes,
                            values: live,
                            colors: colors,
                            scale: scale,
                            format: format,
                            grid: grid,
                            filled: filled,
                            progress: progress,
                            selected: current,
                            ink: ink
                        )
                    }
                }
                .chartDataAnimation(values, reduceMotion: reduceMotion)
            }
            .frame(height: diameter)
            .frame(maxWidth: .infinity)
            .dynamicTypeSize(...ChartMetrics.geometryTextCeiling)
            .overlay {
                GeometryReader { proxy in
                    Color.clear.chartPointer { point, pointer in
                        let centre = CGPoint(x: proxy.size.width / 2, y: proxy.size.height / 2)
                        let hit = PolarMath.spokeIndex(at: point, centre: centre, count: axes.count)
                        _selected.set(ChartSelectionRules.after(pointer, hit: hit, current: current), by: pointer)
                    }
                }
            }
            if showsLegend, series.count > 1 {
                ChartLegend(items: series.indices.map { .init(id: $0, name: series[$0].name, color: colors[$0]) })
            }
        }
        .chartSelectionHaptic(_selected.taps)
        .chartAccessibility(
            ChartDescription(
                title: title,
                categories: axes,
                series: series.map { .init(name: $0.name, values: $0.values) },
                format: format
            ),
            reading: current.map(reading),
            count: axes.count,
            selection: { current },
            select: { selected = $0 }
        )
    }

    private static func draw(
        _ context: GraphicsContext,
        size: CGSize,
        axes: [String],
        values: [[Double]],
        colors: [Color],
        scale: ChartScale,
        format: ChartValueFormat,
        grid: ChartRadarGrid,
        filled: Bool,
        progress: CGFloat,
        selected: Int?,
        ink: ChartInk
    ) {
        guard axes.count >= 3 else { return }
        let centre = CGPoint(x: size.width / 2, y: size.height / 2)
        // The radius leaves room for the axis names: a line above and below, the widest name at each side.
        let names = axes.map { context.measure($0, font: ink.labelFont) }
        let widest = names.map(\.width).max() ?? 0
        let line = names.map(\.height).max() ?? 0
        let gap: CGFloat = 6
        let radius = max(min(size.height / 2 - line - gap, size.width / 2 - widest - gap), 1)

        func ring(_ share: CGFloat) -> Path {
            switch grid {
            case .circle:
                let r = radius * share
                return Path(ellipseIn: CGRect(x: centre.x - r, y: centre.y - r, width: r * 2, height: r * 2))
            case .polygon:
                var path = Path()
                path.addLines(PolarMath.polygon(Array(repeating: Double(share), count: axes.count), centre: centre, radius: radius))
                path.closeSubpath()
                return path
            }
        }
        for tick in scale.ticks where tick > scale.lower {
            let share = CGFloat(scale.fraction(tick))
            context.stroke(ring(share), with: .color(tick == scale.upper ? ink.baseline : ink.grid), lineWidth: ink.hairline)
        }
        for index in axes.indices {
            let angle = PolarMath.spoke(index, count: axes.count)
            var spoke = Path()
            spoke.move(to: centre)
            spoke.addLine(to: PolarMath.point(centre: centre, radius: radius, angle: angle))
            context.stroke(spoke, with: .color(index == selected ? ink.baseline : ink.grid), lineWidth: ink.hairline)
            // The name stands off the spoke's end, anchored on the side facing the centre.
            let direction = CGPoint(x: cos(angle), y: sin(angle))
            let anchor = UnitPoint(x: 0.5 - direction.x * 0.5, y: 0.5 - direction.y * 0.5)
            context.label(
                axes[index],
                at: PolarMath.point(centre: centre, radius: radius + gap, angle: angle),
                anchor: anchor,
                font: index == selected ? ink.valueFont : ink.labelFont,
                color: index == selected ? ink.value : ink.label
            )
        }
        // The ring scale, printed beside the first spoke and under each ring, clear of the axis name above.
        for tick in scale.ticks where tick > scale.lower {
            let point = PolarMath.point(centre: centre, radius: radius * CGFloat(scale.fraction(tick)), angle: PolarMath.top)
            let text = format(tick)
            context.label(text, at: CGPoint(x: point.x + 5, y: point.y + 3), anchor: .topLeading, font: ink.labelFont, color: ink.label)
        }
        guard progress > 0 else { return }
        for (index, reading) in values.enumerated() {
            let shares = axes.indices.map { reading.indices.contains($0) ? scale.fraction(reading[$0]) : 0 }
            let points = PolarMath.polygon(shares, centre: centre, radius: radius * progress)
            var path = Path()
            path.addLines(points)
            path.closeSubpath()
            let color = colors[index % colors.count]
            if filled {
                context.fill(path, with: .color(color.opacity(ChartMetrics.areaOpacity * Double(progress))))
            }
            context.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: ChartMetrics.lineWidth, lineJoin: .round))
            for (axis, point) in points.enumerated() {
                if axis == selected {
                    context.ring(at: point, radius: ChartMetrics.selectedDotRadius, color: color)
                } else {
                    context.fill(CartesianMarks.dot(point, radius: ChartMetrics.dotRadius), with: .color(color))
                }
            }
        }
    }
}
