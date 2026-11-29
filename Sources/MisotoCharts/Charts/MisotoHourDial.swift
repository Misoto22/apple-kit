import MisotoLayout
import MisotoMotion
import MisotoTheme
import SwiftUI

/// A run of hours on a dial. It wraps midnight, so 22 to 6 is one arc rather than two, which is the whole reason
/// a day belongs on a dial.
public struct ChartHourSpan: Hashable, Sendable {
    public var from: Int
    public var to: Int

    public init(from: Int, to: Int) {
        self.from = from
        self.to = to
    }

    /// A default night, for a day with no sleep record to draw one from.
    public static let night = ChartHourSpan(from: 22, to: 6)
}

/// Where the spokes of ``MisotoHourDial`` stand and how long each is. Pure, so it is tested without a view.
enum HourDialLayout {
    /// What an hour at the floor, or an hour with no reading at all, still draws: the dial stays countable when
    /// the day is flat.
    static let stub: CGFloat = 3

    /// The angle of the middle of hour `index` of `count`, midnight at twelve o'clock, clockwise.
    static func angle(_ index: Int, count: Int) -> CGFloat {
        PolarMath.top + (CGFloat(index) + 0.5) / CGFloat(max(count, 1)) * 2 * .pi
    }

    /// The angle of the boundary at `hour` on a dial of `count` hours.
    static func boundary(_ hour: Int, count: Int) -> CGFloat {
        PolarMath.top + CGFloat(hour) / CGFloat(max(count, 1)) * 2 * .pi
    }

    /// The hour a point is in, by angle: hour `h` covers the arc from its own boundary to the next.
    static func hour(at point: CGPoint, centre: CGPoint, count: Int) -> Int? {
        guard count > 0, point != centre else { return nil }
        let turn = PolarMath.angle(of: point, centre: centre) / (2 * .pi)
        return min(Int(turn * CGFloat(count)), count - 1)
    }

    /// A spoke's length within `reach`: the stub at the day's lowest reading, all of the reach at its highest.
    /// The ring is the day's own floor, so the spokes are the variation and the centre carries the magnitude.
    static func length(_ value: Double?, floor: Double, ceiling: Double, reach: CGFloat) -> CGFloat {
        guard let value, value.isFinite, ceiling > floor else { return stub }
        let share = min(max((value - floor) / (ceiling - floor), 0), 1)
        return stub + CGFloat(share) * max(reach - stub, 0)
    }
}

/// A day as a closed cycle: one spoke per hour around a ring, midnight at the top, clockwise. A day has no ends,
/// so drawn as a line the night is cut in half and the last hour is a point on the edge; on a dial the night is
/// one arc and the cycle closes because it is a circle.
///
/// The ring is the day's lowest reading and the longest spoke its highest; both are stated under the dial, which
/// is its scale. The centre carries the day's own figure, or the hour under the finger. The spokes sweep round
/// from midnight when the dial arrives. An hour with no reading draws a stub: an absence, never a zero.
public struct MisotoHourDial: View {
    private let values: [Double?]
    private let centerValue: String?
    private let centerLabel: String?
    private let night: ChartHourSpan?
    private let nightLabel: String?
    private let marksPeak: Bool
    private let showsLowest: Bool
    private let color: Color?
    private let format: ChartValueFormat
    private let diameter: CGFloat?
    private let title: String?

    @ChartSelectionState private var selected: Int?
    @Environment(\.misotoTheme) private var theme
    @Environment(\.chartPalette) private var palette
    @Environment(\.locale) private var locale
    @ReduceMotion private var reduceMotion

    /// The band outside the spokes the quarter points are named in. The dial is laid out by its diameter, so
    /// the band is a fixed share of it and the names inside stop growing at the geometry's ceiling.
    private static func labelBand(_ side: CGFloat) -> CGFloat { max(side * 0.1, 20) }

    /// The ring's radius as a share of the spokes' outer one.
    private static let ringShare: CGFloat = 0.56
    private static let spoke: CGFloat = 5

    /// - Parameters:
    ///   - values: One value per hour, midnight first; nil is an hour nothing was measured in.
    ///   - centerValue: The figure in the ring while nothing is selected: the magnitude the spokes do not carry.
    ///   - night: The hours shaded on the ring as night; nil marks none.
    ///   - nightLabel: What the shaded arc is, said beside a sample of it under the dial ("Asleep 23:00–07:00").
    ///   - marksPeak: Sets the highest hour's spoke apart (the palette's accent, the rest a step back) and names
    ///     it in the centre under the day's figure: "Peak 18:00 · 112 bpm".
    ///   - showsLowest: Whether the line under the dial states the lowest hour beside the highest. Turn it off
    ///     for a count, whose lowest hour is a zero nobody needs told; with `marksPeak` the centre already names
    ///     the highest, so the line goes altogether.
    ///   - diameter: The dial's width and height; nil fills the width it is offered (cap it with a frame on a
    ///     wide screen).
    ///   - title: What VoiceOver calls the dial. It is spoken, not drawn.
    public init(
        _ values: [Double?],
        centerValue: String? = nil,
        centerLabel: String? = nil,
        night: ChartHourSpan? = nil,
        nightLabel: String? = nil,
        marksPeak: Bool = false,
        showsLowest: Bool = true,
        color: Color? = nil,
        format: ChartValueFormat = .number,
        diameter: CGFloat? = 240,
        title: String? = nil,
        selection: Binding<Int?>? = nil
    ) {
        self.values = values
        self.centerValue = centerValue
        self.centerLabel = centerLabel
        self.night = night
        self.nightLabel = nightLabel
        self.marksPeak = marksPeak
        self.showsLowest = showsLowest
        self.color = color
        self.format = format
        self.diameter = diameter
        self.title = title
        self._selected = ChartSelectionState(selection)
    }

    private var current: Int? { ChartSelectionRules.valid(selected, count: values.count) }
    private var measured: [(index: Int, value: Double)] {
        values.indices.compactMap { index in values[index].flatMap { $0.isFinite ? (index, $0) : nil } }
    }

    private func hourName(_ index: Int) -> String { "\(HourAxis.label(index)):00" }

    private func reading(_ index: Int) -> String {
        ChartCallout.line(hourName(index), values[index].map { format($0) } ?? MisotoChartStrings.noReading(locale))
    }

    /// The highest and the lowest measured hour, when the day varies at all.
    nonisolated static func extremes(_ values: [Double?]) -> (high: Int, low: Int)? {
        let measured = values.indices.compactMap { index in values[index].flatMap { $0.isFinite ? (index: index, value: $0) : nil } }
        guard let high = measured.max(by: { $0.value < $1.value }),
              let low = measured.min(by: { $0.value < $1.value }),
              high.value > low.value
        else { return nil }
        return (high.index, low.index)
    }

    /// The hour whose spoke is set apart; nil when the peak is not marked or the day is flat.
    private var peak: Int? { marksPeak ? Self.extremes(values)?.high : nil }

    /// "Peak 18:00 · 112 bpm": the marked spoke, named.
    private var peakLine: String? {
        guard let peak, let value = values[peak] else { return nil }
        return ChartCallout.line(MisotoChartStrings.peak(hourName(peak), locale: locale), format(value))
    }

    /// "Highest 14:00, 112 bpm. Lowest 04:00, 48 bpm.": the dial's scale, in words.
    private var extremes: String? {
        guard let extremes = Self.extremes(values), let high = values[extremes.high], let low = values[extremes.low] else { return nil }
        if showsLowest {
            return MisotoChartStrings.extremes(
                highest: hourName(extremes.high),
                highestValue: format(high),
                lowest: hourName(extremes.low),
                lowestValue: format(low),
                locale: locale
            )
        }
        // The centre already names the peak: a second statement of it under the dial is noise.
        return marksPeak ? nil : MisotoChartStrings.highest(hourName(extremes.high), value: format(high), locale: locale)
    }

    public var body: some View {
        let ink = ChartInk(theme: theme, palette: palette)
        let tint = ink.series(0, explicit: color)
        let live = [values.map { $0 ?? 0 }]
        VStack(spacing: theme.spacing.sm) {
            if let diameter {
                plot(side: diameter, ink: ink, tint: tint, live: live)
            } else {
                // As wide as it is offered, and as tall: the dial is laid out by the side it is given.
                Color.clear
                    .aspectRatio(1, contentMode: .fit)
                    .frame(maxWidth: .infinity)
                    .overlay {
                        GeometryReader { proxy in
                            plot(side: min(proxy.size.width, proxy.size.height), ink: ink, tint: tint, live: live)
                                .frame(width: proxy.size.width, height: proxy.size.height)
                        }
                    }
            }
            if let extremes {
                Text(verbatim: extremes)
                    .font(theme.typography.caption.font.monospacedDigit())
                    .foregroundStyle(theme.colors.secondaryInk)
                    .multilineTextAlignment(.center)
                    .accessibilityHidden(true)
            }
            if night != nil, let nightLabel {
                HStack(spacing: theme.spacing.xs) {
                    Capsule().fill(theme.colors.tertiaryInk).frame(width: Self.spoke * 4, height: Self.spoke)
                    Text(verbatim: nightLabel)
                        .font(theme.typography.caption.font)
                        .foregroundStyle(theme.colors.secondaryInk)
                }
                .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity)
        .chartSelectionHaptic(_selected.taps)
        .chartAccessibility(
            ChartDescription(title: title, categories: values.indices.map(hourName), values: values, format: format, continuous: true),
            reading: current.map(reading) ?? spoken,
            count: values.count,
            selection: { current },
            select: { selected = $0 }
        )
    }

    /// What VoiceOver reads with nothing selected: the day's figure, and the peak when it is marked.
    private var spoken: String? {
        let figure = centerValue.map { [$0, centerLabel].compactMap { $0 }.joined(separator: " ") }
        let parts = [figure, peakLine].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The dial at one side length, with its centre and its finger.
    private func plot(side: CGFloat, ink: ChartInk, tint: Color, live: [[Double]]) -> some View {
        ChartEntrance { progress in
            AnimatedValues(live) { animated in
                Canvas { context, size in
                    draw(context, size: size, values: animated.first ?? [], tint: tint, ink: ink, progress: progress)
                }
            }
            .chartDataAnimation(live, reduceMotion: reduceMotion)
        }
        .frame(width: side, height: side)
        .overlay { centre(side: side, ink: ink) }
        .dynamicTypeSize(...ChartMetrics.geometryTextCeiling)
        .chartPointer { point, pointer in
            let middle = CGPoint(x: side / 2, y: side / 2)
            let inside = hypot(point.x - middle.x, point.y - middle.y) <= side / 2
            // A scrub follows the angle wherever the finger is; a tap has to land on the dial.
            let hit = inside || pointer == .scrub ? HourDialLayout.hour(at: point, centre: middle, count: values.count) : nil
            _selected.set(ChartSelectionRules.after(pointer, hit: hit, current: current), by: pointer)
        }
    }

    /// The figure in the ring: the hour under the finger when there is one, the day's own figure otherwise.
    private func centre(side: CGFloat, ink: ChartInk) -> some View {
        let figure = current.map { values[$0].map { format($0) } ?? "–" } ?? centerValue
        let caption = current.map(hourName) ?? centerLabel
        let room = (side / 2 - Self.labelBand(side)) * Self.ringShare * 2 - theme.spacing.md
        return VStack(spacing: 0) {
            if let figure {
                Text(verbatim: figure)
                    .font(theme.typography.title.font.monospacedDigit())
                    .foregroundStyle(theme.colors.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
            }
            if let caption {
                Text(verbatim: caption)
                    .font(theme.typography.caption.font.monospacedDigit())
                    .foregroundStyle(theme.colors.secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            if current == nil, let peakLine {
                Text(verbatim: peakLine)
                    .font(theme.typography.caption.font.monospacedDigit().weight(.medium))
                    .foregroundStyle(ink.accentText(theme.colors.ink))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.top, theme.spacing.xs)
            }
        }
        .frame(width: max(room, 0))
        .transaction { $0.animation = nil }
        .allowsHitTesting(false)
    }

    private func draw(_ context: GraphicsContext, size: CGSize, values live: [Double], tint: Color, ink: ChartInk, progress: CGFloat) {
        let count = values.count
        guard count > 0 else { return }
        let labelBand = Self.labelBand(size.width)
        let middle = CGPoint(x: size.width / 2, y: size.height / 2)
        let outer = size.width / 2 - labelBand
        let ring = outer * Self.ringShare
        let reach = outer - ring - Self.spoke
        // The quarter points, named outside the spokes.
        for hour in stride(from: 0, to: count, by: max(count / 4, 1)) {
            let point = PolarMath.point(centre: middle, radius: outer + labelBand / 2, angle: HourDialLayout.boundary(hour, count: count))
            context.label(HourAxis.label(hour), at: point, anchor: .center, font: ink.labelFont, color: ink.label)
        }
        var floor = Path()
        floor.addEllipse(in: CGRect(x: middle.x - ring, y: middle.y - ring, width: ring * 2, height: ring * 2))
        context.stroke(floor, with: .color(ink.grid), lineWidth: ink.hairline)
        if let night {
            let start = HourDialLayout.boundary(night.from, count: count)
            var end = HourDialLayout.boundary(night.to, count: count)
            if end <= start { end += 2 * .pi }
            var arc = Path()
            arc.addArc(center: middle, radius: ring - Self.spoke, startAngle: .radians(start), endAngle: .radians(end), clockwise: false)
            context.stroke(arc, with: .color(theme.colors.tertiaryInk), style: StrokeStyle(lineWidth: Self.spoke, lineCap: .round))
        }
        let readings = measured.map(\.value)
        let low = readings.min() ?? 0
        let high = readings.max() ?? 0
        let peak = peak
        for index in 0..<count {
            let angle = HourDialLayout.angle(index, count: count)
            let isMeasured = values[index].map(\.isFinite) ?? false
            let local = CGFloat(ChartStagger.local(Double(progress), index: index, count: count))
            let value = isMeasured && live.indices.contains(index) ? live[index] : nil
            let length = HourDialLayout.length(value, floor: low, ceiling: high, reach: reach) * local
            guard length > 0 else { continue }
            var spoke = Path()
            spoke.move(to: PolarMath.point(centre: middle, radius: ring + Self.spoke / 2, angle: angle))
            spoke.addLine(to: PolarMath.point(centre: middle, radius: ring + Self.spoke / 2 + length, angle: angle))
            // With the peak marked it alone keeps full ink, in the accent; the other hours stand a step back.
            let own = index == peak ? ink.accent(tint) : tint
            let tone = peak == nil || index == peak ? 1 : ChartMetrics.secondTone
            let color = isMeasured ? own.opacity(ChartSelectionRules.emphasis(index, selected: current) * tone) : ink.track
            context.stroke(spoke, with: .color(color), style: StrokeStyle(lineWidth: Self.spoke, lineCap: .round))
        }
    }
}

/// One pair of readings of one quantity: last year and this, before and after.
public struct ChartPair: Hashable, Sendable {
    public var label: String
    /// The reading the comparison is made from.
    public var from: Double
    /// The reading it is made to: the emphasised end.
    public var to: Double

    public init(_ label: String, from: Double, to: Double) {
        self.label = label
        self.from = from
        self.to = to
    }
}

/// Rows of two readings joined by a rule, on one shared scale: the mark for a comparison of exactly two values.
/// A line through two points invents a trend between them and a pair of bars invents a series; the dumbbell
/// states the two readings and the distance between them, which is the whole question.
///
/// The end the comparison is made to is a full dot, the one it is made from a ring; the key under the rows names
/// both, each row prints its two figures, and the scale's ends are printed under the tracks. The rule draws from
/// the first reading to the second when the chart arrives. A tap names one row.
public struct MisotoDumbbellChart: View {
    private let pairs: [ChartPair]
    private let fromName: String
    private let toName: String
    private let color: Color?
    private let format: ChartValueFormat
    private let title: String?

    @ChartSelectionState private var selected: Int?
    @Environment(\.misotoTheme) private var theme
    @Environment(\.chartPalette) private var palette
    @ReduceMotion private var reduceMotion

    /// - Parameters:
    ///   - from: What every pair's first reading is, in the key: "2025".
    ///   - to: What every pair's second reading is, in the key: "2026".
    ///   - title: What VoiceOver calls the chart. It is spoken, not drawn.
    public init(
        _ pairs: [ChartPair],
        from fromName: String,
        to toName: String,
        color: Color? = nil,
        format: ChartValueFormat = .number,
        title: String? = nil,
        selection: Binding<Int?>? = nil
    ) {
        self.pairs = pairs
        self.fromName = fromName
        self.toName = toName
        self.color = color
        self.format = format
        self.title = title
        self._selected = ChartSelectionState(selection)
    }

    private var current: Int? { ChartSelectionRules.valid(selected, count: pairs.count) }
    private var scale: ChartScale { .nice(pairs.flatMap { [$0.from, $0.to] }, includesZero: false) }

    private func figure(_ pair: ChartPair) -> String {
        "\(format(pair.from)) → \(format(pair.to))"
    }

    public var body: some View {
        let ink = ChartInk(theme: theme, palette: palette)
        let tint = ink.series(0, explicit: color)
        let scale = scale
        let live = [pairs.map(\.from), pairs.map(\.to)]
        let dot = ChartMetrics.trackHeight
        let figures = pairs.map(figure)
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            if pairs.isEmpty {
                ChartEmptyLabel().frame(height: dot * 6)
            }
            ChartEntrance { progress in
                AnimatedValues(live, scale: scale) { values in
                    VStack(alignment: .leading, spacing: theme.spacing.sm) {
                        ForEach(pairs.indices, id: \.self) { index in
                            ChartTrackRow(
                                label: pairs[index].label,
                                labels: pairs.map(\.label),
                                figure: figures[index],
                                figures: figures,
                                labelFont: theme.typography.caption.font,
                                figureFont: ink.valueFont
                            ) {
                                Canvas { context, size in
                                    let local = CGFloat(ChartStagger.local(Double(progress), index: index, count: pairs.count))
                                    let width = size.width - dot - 2
                                    let y = size.height / 2
                                    let lead = dot / 2 + 1
                                    var track = Path()
                                    track.move(to: CGPoint(x: lead, y: y))
                                    track.addLine(to: CGPoint(x: lead + width, y: y))
                                    context.stroke(track, with: .color(ink.grid), style: StrokeStyle(lineWidth: ink.hairline * 2, lineCap: .round))
                                    guard local > 0, values.count == 2, values[0].indices.contains(index), values[1].indices.contains(index) else { return }
                                    let places = DumbbellLayout.positions(from: values[0][index], to: values[1][index], scale: scale)
                                    let from = lead + CGFloat(places.from) * width
                                    let to = from + (lead + CGFloat(places.to) * width - from) * local
                                    var rule = Path()
                                    rule.move(to: CGPoint(x: from, y: y))
                                    rule.addLine(to: CGPoint(x: to, y: y))
                                    context.stroke(rule, with: .color(tint.opacity(ChartMetrics.secondTone)), style: StrokeStyle(lineWidth: ChartMetrics.lineWidth, lineCap: .round))
                                    context.ring(at: CGPoint(x: from, y: y), radius: dot / 2, color: tint)
                                    context.fill(CartesianMarks.dot(CGPoint(x: to, y: y), radius: dot / 2 + 1), with: .color(tint))
                                }
                                .frame(height: dot + 8)
                                .frame(maxWidth: .infinity)
                            }
                            .opacity(ChartSelectionRules.emphasis(index, selected: current))
                            .contentShape(Rectangle())
                            .onTapGesture { _selected.set(ChartSelectionRules.afterTap(index, current: current), by: .tap) }
                        }
                        if !pairs.isEmpty {
                            // The scale's ends under the tracks' ends.
                            ChartTrackRow(
                                label: "",
                                labels: pairs.map(\.label),
                                figure: "",
                                figures: figures,
                                labelFont: theme.typography.caption.font,
                                figureFont: ink.valueFont
                            ) {
                                HStack {
                                    Text(verbatim: format.axis(scale.lower))
                                    Spacer()
                                    Text(verbatim: format.axis(scale.upper))
                                }
                                .font(ink.labelFont)
                                .foregroundStyle(theme.colors.secondaryInk)
                                .lineLimit(1)
                            }
                        }
                    }
                }
                .chartDataAnimation(live, reduceMotion: reduceMotion)
            }
            // Which end is which: the ring is where the comparison starts, the dot where it ends.
            FlowLayout(spacing: theme.spacing.md, lineSpacing: theme.spacing.xs) {
                HStack(spacing: theme.spacing.xs) {
                    Circle().strokeBorder(tint, lineWidth: ChartMetrics.lineWidth).frame(width: dot, height: dot)
                    Text(verbatim: fromName)
                }
                HStack(spacing: theme.spacing.xs) {
                    Circle().fill(tint).frame(width: dot, height: dot)
                    Text(verbatim: toName)
                }
            }
            .font(theme.typography.caption.font)
            .foregroundStyle(theme.colors.secondaryInk)
            .accessibilityHidden(true)
        }
        .chartSelectionHaptic(_selected.taps)
        .chartAccessibility(
            ChartDescription(
                title: title,
                categories: pairs.map(\.label),
                series: [
                    .init(name: toName, values: pairs.map(\.to)),
                    .init(name: fromName, values: pairs.map(\.from)),
                ],
                format: format
            ),
            reading: current.map { "\(pairs[$0].label), \(fromName) \(format(pairs[$0].from)), \(toName) \(format(pairs[$0].to))" },
            count: pairs.count,
            selection: { current },
            select: { selected = $0 }
        )
    }
}
