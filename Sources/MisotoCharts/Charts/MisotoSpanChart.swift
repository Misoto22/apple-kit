import MisotoMotion
import MisotoTheme
import SwiftUI

/// Intervals on one shared axis, a lane per row: the days of a week with each stay at a place drawn where in the
/// day it fell, or trips and projects drawn where in the calendar they ran. What it shows that a total cannot is
/// *when*: whether the hours at work are one block or scattered, whether two trips overlapped a season.
///
/// Every row has its name at the leading edge and, when `total` says how a length reads, its summed length at
/// the trailing edge; the axis is ticked and labelled under the lanes (``ChartSpanAxis``). The spans grow from
/// their starts when the chart arrives. A tap or a scrub names one span on the line above. A span that runs past
/// the axis is cut square at the edge, so it reads as continuing rather than as ending there.
public struct MisotoSpanChart: View {
    private let rows: [ChartSpanRow]
    private let axis: ChartSpanAxis
    private let mark: Double?
    private let markLabel: String?
    private let color: Color?
    private let total: ChartValueFormat?
    private let title: String?

    @ChartSelectionState private var selected: Int?
    @Environment(\.misotoTheme) private var theme
    @Environment(\.chartPalette) private var palette
    @ReduceMotion private var reduceMotion
    @ScaledMetric(relativeTo: .caption) private var roomyRow: CGFloat = 26
    @ScaledMetric(relativeTo: .caption) private var compactRow: CGFloat = 18
    @ScaledMetric(relativeTo: .caption) private var labelColumn: CGFloat = 96

    /// More rows than this (a month of day lanes) are set tighter.
    private static let roomyRows = 10

    /// - Parameters:
    ///   - axis: `.day` for hours of a day, `.dates(from:through:)` for calendar days, or the caller's own.
    ///   - mark: A position ruled across every lane: now, today.
    ///   - markLabel: What the rule is, printed on the axis under it: "Today".
    ///   - total: How a row's summed length reads, with its unit ("9.5 h", "5 days"); nil leaves the rows
    ///     without a figure.
    ///   - title: What VoiceOver calls the chart. It is spoken, not drawn.
    ///   - selection: The selected span, counted across the rows in order.
    public init(
        rows: [ChartSpanRow],
        axis: ChartSpanAxis,
        mark: Double? = nil,
        markLabel: String? = nil,
        color: Color? = nil,
        total: ChartValueFormat? = nil,
        title: String? = nil,
        selection: Binding<Int?>? = nil
    ) {
        self.rows = rows
        self.axis = axis
        self.mark = mark
        self.markLabel = markLabel
        self.color = color
        self.total = total
        self.title = title
        self._selected = ChartSelectionState(selection)
    }

    private var isCompact: Bool { rows.count > Self.roomyRows }
    private var rowHeight: CGFloat { isCompact ? compactRow : roomyRow }

    /// Every span with the row it lies in, in the order a selection counts them.
    private var flat: [(row: Int, span: ChartSpan)] {
        rows.indices.flatMap { row in rows[row].spans.map { (row, $0) } }
    }

    private var current: Int? { ChartSelectionRules.valid(selected, count: flat.count) }

    private func length(_ span: ChartSpan) -> Double {
        axis.clipped(start: span.start, end: span.end).map { $0.upperBound - $0.lowerBound } ?? 0
    }

    private func rowTotal(_ row: Int) -> Double {
        rows[row].spans.reduce(0) { $0 + length($1) }
    }

    private func geometry(width: CGFloat) -> SpanRowsGeometry {
        SpanRowsGeometry(width: width, rowHeight: rowHeight, barHeight: isCompact ? 8 : 10, rows: rows.count)
    }

    /// Each row's bars from `starts` and `ends`, nil for a span the axis does not cover.
    private func bars(_ geometry: SpanRowsGeometry, starts: [Double], ends: [Double]) -> [[CGRect?]] {
        var index = 0
        return rows.indices.map { row in
            rows[row].spans.map { _ in
                defer { index += 1 }
                guard starts.indices.contains(index), ends.indices.contains(index) else { return nil }
                return axis.clipped(start: starts[index], end: ends[index]).map { geometry.bar(row: row, covering: $0, on: axis) }
            }
        }
    }

    public var body: some View {
        let ink = ChartInk(theme: theme, palette: palette)
        let tint = ink.series(0, explicit: color)
        let flat = flat
        let live = [flat.map(\.span.start), flat.map(\.span.end)]
        let anchor: CGFloat = current.map { CGFloat(axis.fraction((flat[$0].span.start + flat[$0].span.end) / 2)) } ?? 0.5
        VStack(alignment: .leading, spacing: theme.spacing.xs) {
            // The names and totals stand beside the lanes alone: the three meet on the lanes' top edge, whatever
            // the height of the callout above them.
            HStack(alignment: .plotTop, spacing: theme.spacing.sm) {
                rowColumn(rows.map(\.label), alignment: .leading, color: theme.colors.secondaryInk, font: ink.labelFont)
                    // As wide as the widest name, up to the column's limit, where a longer one is cut.
                    .frame(maxWidth: labelColumn, alignment: .leading)
                    .fixedSize(horizontal: true, vertical: false)
                    .alignmentGuide(.plotTop) { $0[.top] }
                VStack(alignment: .leading, spacing: theme.spacing.xs) {
                    ChartCallout(text: current.map { flat[$0].span.label }, anchor: anchor)
                    if rows.isEmpty {
                        ChartEmptyLabel().frame(height: roomyRow * 2)
                    } else {
                        lanes(ink: ink, tint: tint, live: live)
                            .alignmentGuide(.plotTop) { $0[.top] }
                    }
                    TickAxisRow(
                        ticks: axis.ticks.filter { axis.domain.contains($0.value) }.map { (CGFloat(axis.fraction($0.value)), $0.label) },
                        mark: markLabel.flatMap { label in
                            mark.flatMap { axis.domain.contains($0) ? (CGFloat(axis.fraction($0)), label) : nil }
                        },
                        markColor: palette?.accentText ?? palette?.accent
                    )
                    .dynamicTypeSize(...ChartMetrics.geometryTextCeiling)
                }
                if let total {
                    // A row with nothing on the axis has no figure: thirty "0 h" down a month's weekends is noise.
                    rowColumn(
                        rows.indices.map { rowTotal($0) > 0 ? total(rowTotal($0)) : "" },
                        alignment: .trailing,
                        color: theme.colors.ink,
                        font: ink.valueFont
                    )
                    .fixedSize(horizontal: true, vertical: false)
                    .alignmentGuide(.plotTop) { $0[.top] }
                }
            }
        }
        .chartSelectionHaptic(_selected.taps)
        .chartAccessibility(
            ChartDescription(
                title: title,
                categories: flat.map { "\(rows[$0.row].label), \($0.span.label)" },
                values: flat.map { length($0.span) },
                format: total ?? .number
            ),
            reading: current.map { "\(rows[flat[$0].row].label), \(flat[$0].span.label)" },
            count: flat.count,
            selection: { current },
            select: { selected = $0 }
        )
    }

    private func rowColumn(_ texts: [String], alignment: HorizontalAlignment, color: Color, font: Font) -> some View {
        VStack(alignment: alignment, spacing: 0) {
            ForEach(texts.indices, id: \.self) { index in
                Text(verbatim: texts[index])
                    .font(font)
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .frame(height: rowHeight)
            }
        }
        .dynamicTypeSize(...ChartMetrics.geometryTextCeiling)
        .accessibilityHidden(true)
    }

    private func lanes(ink: ChartInk, tint: Color, live: [[Double]]) -> some View {
        GeometryReader { proxy in
            let geometry = geometry(width: proxy.size.width)
            ChartEntrance { progress in
                AnimatedValues(live) { values in
                    Canvas { context, _ in
                        draw(
                            context,
                            geometry: geometry,
                            bars: bars(geometry, starts: values.first ?? [], ends: values.last ?? []),
                            tint: tint,
                            ink: ink,
                            progress: progress
                        )
                    }
                }
                .chartDataAnimation(live, reduceMotion: reduceMotion)
            }
            .chartPointer { point, pointer in
                let settled = bars(geometry, starts: live[0], ends: live[1])
                let hit = geometry.hit(at: point, bars: settled, pointer: pointer).map { hit in
                    rows.prefix(hit.row).reduce(0) { $0 + $1.spans.count } + hit.span
                }
                _selected.set(ChartSelectionRules.after(pointer, hit: hit, current: current), by: pointer)
            }
        }
        .frame(height: CGFloat(rows.count) * rowHeight)
    }

    private func draw(
        _ context: GraphicsContext,
        geometry: SpanRowsGeometry,
        bars: [[CGRect?]],
        tint: Color,
        ink: ChartInk,
        progress: CGFloat
    ) {
        let radius = geometry.barHeight / 3
        for tick in axis.ticks where axis.domain.contains(tick.value) {
            let x = geometry.x(axis.fraction(tick.value))
            var rule = Path()
            rule.move(to: CGPoint(x: x, y: 0))
            rule.addLine(to: CGPoint(x: x, y: geometry.height))
            context.stroke(rule, with: .color(ink.grid), lineWidth: ink.hairline)
        }
        var index = 0
        for row in rows.indices {
            context.fill(
                Path(roundedRect: geometry.track(row: row), cornerRadius: radius, style: .continuous),
                with: .color(ink.track)
            )
            let local = CGFloat(ChartStagger.local(Double(progress), index: row, count: rows.count))
            for (position, span) in rows[row].spans.enumerated() {
                defer { index += 1 }
                guard local > 0, let bar = bars[row][position] else { continue }
                // Cut square where the span runs on past the axis.
                let startsBefore = span.start < axis.domain.lowerBound
                let endsAfter = span.end > axis.domain.upperBound
                let radii = RectangleCornerRadii(
                    topLeading: startsBefore ? 0 : radius,
                    bottomLeading: startsBefore ? 0 : radius,
                    bottomTrailing: endsAfter ? 0 : radius,
                    topTrailing: endsAfter ? 0 : radius
                )
                var rect = bar
                rect.size.width = max(bar.width * local, min(bar.width, SpanRowsGeometry.minimumSpan))
                let tone = span.isQuiet ? ChartMetrics.thirdTone : 1
                context.fill(
                    Path(roundedRect: rect, cornerRadii: radii, style: .continuous),
                    with: .color(tint.opacity(tone * ChartSelectionRules.emphasis(index, selected: current)))
                )
            }
        }
        if let mark, axis.domain.contains(mark) {
            let x = geometry.x(axis.fraction(mark))
            var rule = Path()
            rule.move(to: CGPoint(x: x, y: 0))
            rule.addLine(to: CGPoint(x: x, y: geometry.height))
            // "Now" is the chart's one emphasised mark.
            context.stroke(rule, with: .color(ink.accent(ink.value)), lineWidth: ink.hairline * 2)
        }
    }
}

/// The key of marks shaded by level: the shades in order between the names of their two ends ("★" … "★★★★★").
public struct ChartShadeKey: Hashable, Sendable {
    /// What the first shade stands for.
    public var low: String
    /// What the last shade stands for.
    public var high: String
    /// The shades, lowest level first: the colours the caller gave its marks.
    public var colors: [Color]

    public init(low: String, high: String, colors: [Color]) {
        self.low = low
        self.high = high
        self.colors = colors
    }
}

/// A ``ChartShadeKey`` drawn as dots between its two names.
struct ChartShadeKeyRow: View {
    let key: ChartShadeKey
    /// Whether each sample carries the hairline its dot does.
    var isOutlined = false

    @Environment(\.misotoTheme) private var theme
    @ScaledMetric(relativeTo: .caption) private var swatch: CGFloat = 8

    var body: some View {
        HStack(spacing: theme.spacing.xs) {
            Text(verbatim: key.low)
            ForEach(key.colors.indices, id: \.self) { index in
                Circle()
                    .fill(key.colors[index])
                    .overlay {
                        if isOutlined {
                            Circle().strokeBorder(theme.colors.tertiaryInk, lineWidth: theme.elevation.strokeWidth)
                        }
                    }
                    .frame(width: swatch, height: swatch)
            }
            Text(verbatim: key.high)
        }
        .font(theme.typography.caption.font)
        .foregroundStyle(theme.colors.secondaryInk)
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        // The strip's own reading names each dot's level.
        .accessibilityHidden(true)
    }
}

/// Values as dots along one axis: every flight on a route by how long it took, every title a director made by
/// the year it came out. What a mean hides and a histogram's bins blur, the strip shows as it is: where the
/// values bunch, how far the outliers sit, and which one each is, since every dot can be tapped.
///
/// Dots that would overlap stack upward, never jitter, so a pile's height is how many values fell there. The
/// lowest and the highest value are printed on the axis where they fall, and the median (or the mean) is ruled
/// with its figure. The piles rise when the chart arrives.
public struct MisotoDotStrip: View {
    /// Which centre is ruled.
    public enum Centre: Sendable, Hashable {
        case median
        case mean
        case none
    }

    private let dots: [ChartDatum]
    private let domain: ClosedRange<Double>?
    private let ticks: [ChartTick]
    private let centre: Centre
    private let highlighted: Int?
    private let highlightedID: String?
    private let legend: ChartShadeKey?
    private let outlinesDots: Bool
    private let color: Color?
    private let format: ChartValueFormat
    private let title: String?

    @ChartSelectionState private var selected: Int?
    @Environment(\.misotoTheme) private var theme
    @Environment(\.chartPalette) private var palette
    @Environment(\.locale) private var locale
    @ReduceMotion private var reduceMotion
    @ScaledMetric(relativeTo: .caption) private var headroom: CGFloat = 18

    /// The tallest the piles stand before the dots shrink.
    private static let reach: CGFloat = 72
    /// How far from a dot a tap still names it.
    private static let tapReach: CGFloat = 16
    /// Room either side of the axis for half a dot.
    private static let inset: CGFloat = 6

    /// - Parameters:
    ///   - dots: One value each; a datum's own colour sets it apart (a rating, a category).
    ///   - domain: The axis's ends; nil fits the values.
    ///   - ticks: Labelled positions between the extremes: the decades of a release-year axis.
    ///   - highlighted: One dot ringed in ink: the flight this page is about.
    ///   - highlightedID: The same, named by the dot's own ``ChartDatum/id`` instead of its place, for a strip
    ///     whose order the caller does not hold; `highlighted` wins when both are given.
    ///   - legend: A key under the axis for dots shaded by level (a rating): the shades between the names of
    ///     their two ends.
    ///   - outlinesDots: Gives every dot a hairline edge, so the palest shade of a ramp still shows on paper.
    ///   - title: What VoiceOver calls the chart. It is spoken, not drawn.
    public init(
        _ dots: [ChartDatum],
        domain: ClosedRange<Double>? = nil,
        ticks: [ChartTick] = [],
        centre: Centre = .median,
        highlighted: Int? = nil,
        highlightedID: String? = nil,
        legend: ChartShadeKey? = nil,
        outlinesDots: Bool = false,
        color: Color? = nil,
        format: ChartValueFormat = .number,
        title: String? = nil,
        selection: Binding<Int?>? = nil
    ) {
        self.dots = dots
        self.domain = domain
        self.ticks = ticks
        self.centre = centre
        self.highlighted = highlighted
        self.highlightedID = highlightedID
        self.legend = legend
        self.outlinesDots = outlinesDots
        self.color = color
        self.format = format
        self.title = title
        self._selected = ChartSelectionState(selection)
    }

    /// The dot set apart: the one at `highlighted`, or the first carrying `highlightedID`.
    nonisolated static func highlightedIndex(_ dots: [ChartDatum], index: Int?, id: String?) -> Int? {
        if let index { return index }
        guard let id else { return nil }
        return dots.firstIndex { $0.id == id }
    }

    private var values: [Double] { dots.map { $0.value.isFinite ? $0.value : 0 } }
    private var current: Int? { ChartSelectionRules.valid(selected, count: dots.count) }

    private var fitted: ClosedRange<Double> {
        if let domain { return domain }
        let finite = dots.map(\.value).filter(\.isFinite)
        let low = finite.min() ?? 0
        let high = finite.max() ?? 1
        return low...max(high, low)
    }

    private var centreValue: (name: String, value: Double)? {
        // One value has no centre to speak of.
        guard dots.count > 1 else { return nil }
        switch centre {
        case .median: return DotStack.median(dots.map(\.value)).map { (MisotoChartStrings.median(locale), $0) }
        case .mean: return DotStack.mean(dots.map(\.value)).map { (MisotoChartStrings.average(locale), $0) }
        case .none: return nil
        }
    }

    private func fraction(_ value: Double) -> CGFloat {
        let domain = fitted
        let span = domain.upperBound - domain.lowerBound
        guard span > 0 else { return 0.5 }
        return CGFloat(min(max((value - domain.lowerBound) / span, 0), 1))
    }

    /// Where every dot stands at `width`: its centre, and the diameter they all share.
    private func board(_ values: [Double], width: CGFloat) -> (diameter: CGFloat, centres: [CGPoint]) {
        let track = max(width - 2 * Self.inset, 1)
        let xs = values.map { Self.inset + fraction($0) * track }
        let fit = DotStack.fit(xs, height: Self.reach)
        let pitch = DotStack.pitch(diameter: fit.diameter, rows: DotStack.rows(fit.placed), height: Self.reach)
        let baseline = headroom + Self.reach
        let centres = fit.placed.map { CGPoint(x: $0.x, y: baseline - fit.diameter / 2 - CGFloat($0.row) * pitch) }
        return (fit.diameter, centres)
    }

    private func reading(_ index: Int) -> String {
        ChartCallout.line(dots[index].label, format(dots[index].value))
    }

    public var body: some View {
        let ink = ChartInk(theme: theme, palette: palette)
        let tint = ink.series(0, explicit: color)
        let values = values
        let centreValue = centreValue
        let finite = dots.map(\.value).filter(\.isFinite)
        VStack(alignment: .leading, spacing: theme.spacing.xs) {
            ChartCallout(text: current.map(reading), anchor: current.map { fraction(values[$0]) } ?? 0.5)
            GeometryReader { proxy in
                if dots.isEmpty {
                    ChartEmptyLabel()
                } else {
                    ChartEntrance { progress in
                        AnimatedValues([values]) { live in
                            Canvas { context, size in
                                draw(context, size: size, values: live.first ?? [], centre: centreValue, tint: tint, ink: ink, progress: progress)
                            }
                        }
                        .chartDataAnimation([values], reduceMotion: reduceMotion)
                    }
                    .chartPointer { point, pointer in
                        let hit = DotStack.nearest(
                            to: point,
                            centres: board(values, width: proxy.size.width).centres,
                            reach: pointer == .tap ? Self.tapReach : nil
                        )
                        _selected.set(ChartSelectionRules.after(pointer, hit: hit, current: current), by: pointer)
                    }
                }
            }
            .frame(height: headroom + Self.reach + 1)
            .dynamicTypeSize(...ChartMetrics.geometryTextCeiling)
            // The lowest and the highest value where they fall, and the caller's ticks between them.
            TickAxisRow(ticks: axisTicks(finite))
                .padding(.horizontal, Self.inset)
                .dynamicTypeSize(...ChartMetrics.geometryTextCeiling)
            if let legend {
                ChartShadeKeyRow(key: legend, isOutlined: outlinesDots)
            }
        }
        .chartSelectionHaptic(_selected.taps)
        .chartAccessibility(
            ChartDescription(title: title, categories: dots.map(\.label), values: dots.map(\.value), format: format),
            reading: current.map(reading) ?? centreValue.map { "\($0.name) \(format($0.value))" },
            count: dots.count,
            selection: { current },
            select: { selected = $0 }
        )
    }

    private func axisTicks(_ finite: [Double]) -> [(fraction: CGFloat, label: String)] {
        var marks = ticks.filter { fitted.contains($0.value) }
        if let low = finite.min(), let high = finite.max() {
            marks.removeAll { $0.value == low || $0.value == high }
            marks.append(ChartTick(low, format(low)))
            if high > low { marks.append(ChartTick(high, format(high))) }
        }
        return marks.sorted { $0.value < $1.value }.map { (fraction($0.value), $0.label) }
    }

    private func draw(
        _ context: GraphicsContext,
        size: CGSize,
        values: [Double],
        centre: (name: String, value: Double)?,
        tint: Color,
        ink: ChartInk,
        progress: CGFloat
    ) {
        let baseline = headroom + Self.reach
        var floor = Path()
        floor.move(to: CGPoint(x: 0, y: baseline + 0.5))
        floor.addLine(to: CGPoint(x: size.width, y: baseline + 0.5))
        context.stroke(floor, with: .color(ink.baseline), lineWidth: ink.hairline)
        guard progress > 0 else { return }
        let board = board(values, width: size.width)
        let radius = board.diameter / 2
        let highlighted = Self.highlightedIndex(dots, index: highlighted, id: highlightedID)
        for (index, settled) in board.centres.enumerated() {
            // Each dot rises from the axis to its place in the pile.
            let y = baseline - radius + (settled.y - (baseline - radius)) * progress
            let centre = CGPoint(x: settled.x, y: y)
            let fill = dots.indices.contains(index) ? ink.series(0, explicit: dots[index].color ?? color) : tint
            let emphasis = ChartSelectionRules.emphasis(index, selected: current)
            // A highlighted dot keeps its ink while the rest stand a step back.
            let tone = highlighted == nil || highlighted == index ? 1 : ChartMetrics.secondTone
            context.fill(CartesianMarks.dot(centre, radius: radius), with: .color(fill.opacity(Double(progress) * emphasis * tone)))
            if outlinesDots {
                // The palest shade of a ramp is a dot of nearly the paper's colour: the edge is what shows it.
                context.stroke(
                    CartesianMarks.dot(centre, radius: radius - ink.hairline / 2),
                    with: .color(theme.colors.tertiaryInk.opacity(Double(progress) * emphasis)),
                    lineWidth: ink.hairline
                )
            }
            if index == highlighted || index == current {
                // The finger's ring is ink; the dot the page is about takes the accent.
                let ring = index == current ? ink.value : ink.accent(ink.value)
                context.stroke(
                    CartesianMarks.dot(centre, radius: radius + 2),
                    with: .color(ring.opacity(Double(progress))),
                    lineWidth: ChartMetrics.lineWidth * 0.75
                )
            }
        }
        if let centre {
            let track = max(size.width - 2 * Self.inset, 1)
            let x = Self.inset + fraction(centre.value) * track
            var rule = Path()
            rule.move(to: CGPoint(x: x, y: headroom))
            rule.addLine(to: CGPoint(x: x, y: baseline))
            var layer = context
            layer.opacity = Double(progress)
            layer.stroke(rule, with: .color(ink.accent(ink.value)), style: StrokeStyle(lineWidth: ink.hairline * 2, dash: ChartMetrics.dash))
            let text = "\(centre.name) \(format(centre.value))"
            let width = layer.measure(text, font: ink.valueFont).width
            layer.label(
                text,
                at: CGPoint(x: min(max(x - width / 2, 0), max(size.width - width, 0)), y: headroom - 2),
                anchor: .bottomLeading,
                font: ink.valueFont,
                color: ink.accentText(ink.value)
            )
        }
    }
}
