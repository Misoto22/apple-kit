import MisotoMotion
import SwiftUI

extension EnvironmentValues {
    /// Whether the charts below show their marks. Setting it false collapses them the way they arrived: bars
    /// sink to the baseline, lines retract, arcs unwind. Set it with ``SwiftUI/View/chartRevealed(_:)``.
    @Entry public var chartRevealed: Bool = true

    /// Draws the charts below settled, with no arrival: a snapshot, a widget, a print.
    @Entry public var chartEntranceDisabled: Bool = false
}

extension View {
    /// Shows the marks of every chart below on ``MisotoMotion/Motion/draw``, or collapses them on
    /// ``MisotoMotion/Motion/slow``. The chart keeps its
    /// place and its axes; to remove it from the layout as well, use `.transition(.chartMarks)`.
    nonisolated public func chartRevealed(_ revealed: Bool) -> some View {
        environment(\.chartRevealed, revealed)
    }

    /// Draws every chart below settled, skipping the arrival.
    nonisolated public func chartEntranceDisabled(_ disabled: Bool = true) -> some View {
        environment(\.chartEntranceDisabled, disabled)
    }
}

/// A chart leaving or joining the layout: its marks collapse or arrive while the rest of it fades. Drive it with
/// `withAnimation(Motion.draw)` so the view lives as long as its marks take to collapse.
public struct ChartMarksTransition: Transition {
    public init() {}

    public func body(content: Content, phase: TransitionPhase) -> some View {
        content
            .environment(\.chartTransitionRevealed, phase.isIdentity)
            .opacity(phase.isIdentity ? 1 : 0)
    }
}

extension Transition where Self == ChartMarksTransition {
    /// The chart's marks collapse as it leaves and arrive as it joins.
    public static var chartMarks: ChartMarksTransition { ChartMarksTransition() }
}

extension EnvironmentValues {
    @Entry var chartTransitionRevealed: Bool = true
}

extension EnvironmentValues {
    /// What the charts below are a chart *of*. Set it with ``SwiftUI/View/chartIdentity(_:)``.
    @Entry public var chartIdentity: AnyHashable?
}

extension View {
    /// Names the series the charts below draw. While it stays the same, new data moves each mark from its old
    /// value to its new one; when it changes (another artist, another year) the marks arrive afresh, since a
    /// bar morphing from one subject's value to another's would draw a change nobody measured.
    nonisolated public func chartIdentity(_ id: (some Hashable)?) -> some View {
        environment(\.chartIdentity, id.map { AnyHashable($0) })
    }
}

/// When a chart's marks arrive. Pure, so the semantics are tested without a view.
enum ChartEntranceRules {
    /// How much of a chart has to be on screen before it arrives.
    static let visibleShare: Double = 0.2

    /// The progress a chart stands at, 0 (no marks) or 1 (all of them); the animation runs between the two.
    ///
    /// - Parameters:
    ///   - shown: Whether the chart is revealed (``SwiftUI/EnvironmentValues/chartRevealed``) and in the layout.
    ///   - entered: Whether the chart has been on screen yet. It never goes back to false, so scrolling the
    ///     chart away and back replays nothing.
    ///   - rewound: Whether the marks have just been emptied for another series to arrive.
    ///   - instant: Reduce Motion, or the entrance disabled: there is no arrival, the marks are simply there.
    static func progress(shown: Bool, entered: Bool, rewound: Bool, instant: Bool) -> CGFloat {
        guard shown else { return 0 }
        if instant { return 1 }
        return entered && !rewound ? 1 : 0
    }

    /// Whether another series replays the arrival: only for a chart that has already arrived and is showing its
    /// marks. One that has not been on screen yet simply arrives with the new series when it is.
    static func replays(entered: Bool, shown: Bool, instant: Bool) -> Bool {
        entered && shown && !instant
    }
}

/// Holds one chart's arrival and hands its plot a progress from 0 (no marks) to 1 (all of them).
///
/// The marks arrive once, the first time a fifth of the chart is on screen, so a chart below the fold draws when
/// it is scrolled to; scrolling it away and back replays nothing. They arrive again when the chart is handed
/// another series (``SwiftUI/View/chartIdentity(_:)``), and collapse and return with
/// ``SwiftUI/EnvironmentValues/chartRevealed``. Under Reduce Motion, or with the entrance disabled, the progress
/// is simply 0 or 1.
struct ChartEntrance<Content: View>: View {
    @ViewBuilder var content: (CGFloat) -> Content

    @Environment(\.chartRevealed) private var revealed
    @Environment(\.chartTransitionRevealed) private var transitionRevealed
    @Environment(\.chartEntranceDisabled) private var disabled
    @Environment(\.chartIdentity) private var identity
    @ReduceMotion private var reduceMotion
    @State private var entered = false
    @State private var rewound = false

    var body: some View {
        let instant = reduceMotion || disabled
        let shown = revealed && transitionRevealed
        ChartProgress(
            progress: ChartEntranceRules.progress(shown: shown, entered: entered, rewound: rewound, instant: instant),
            content: content
        )
        // Arriving, the marks draw themselves; leaving, they get out of the way on the shorter standard curve.
        // The draw curve run backwards would leave the first marks lingering as stubs through its long tail.
        .animation(instant ? nil : (shown ? Motion.draw : Motion.slow), value: shown)
        .animation(instant ? nil : Motion.draw, value: entered)
        // Emptied at once, then drawn: the old series does not shrink away before the new one grows.
        .animation(instant || rewound ? nil : Motion.draw, value: rewound)
        .onScrollVisibilityChange(threshold: ChartEntranceRules.visibleShare) { visible in
            if visible { entered = true }
        }
        .onChange(of: identity) {
            guard ChartEntranceRules.replays(entered: entered, shown: shown, instant: instant) else { return }
            rewound = true
            // The next turn of the run loop, so the empty plot is committed before the marks grow out of it.
            Task { @MainActor in rewound = false }
        }
    }
}

/// How a plot that cannot grow its own marks arrives: a Swift Charts plot, an image, an app's own canvas.
///
/// This is the vocabulary of one effect, not a component's visual variants, so it is not held to three cases
/// (Decision 0001, rule 2): each case is a direction a mark can arrive from, and there are four.
public enum ChartEntranceStyle: Sendable, Hashable {
    /// Scaled up from the baseline: a plot of bars.
    case rise
    /// Revealed from the leading edge: a line, a strip, a calendar whose time runs across.
    case wipe
    /// Revealed clockwise from twelve o'clock: a dial, a radar.
    case sweep
    /// Faded in where it stands: a grid of cells, which has no direction to travel in.
    case fade
}

extension View {
    /// Runs a chart's arrival into `progress`, 0 to 1, for an app's own chart that grows its marks by it.
    ///
    /// It runs on ``MisotoMotion/Motion/draw`` the first time a fifth of the chart is on screen, and again
    /// whenever `id` (the series' identity) changes; scrolling the chart away and back does not replay it.
    /// Under Reduce Motion, or below ``SwiftUI/View/chartEntranceDisabled(_:)``, the progress goes straight to 1.
    public func chartEntrance(_ progress: Binding<CGFloat>, id: some Equatable) -> some View {
        modifier(ChartEntranceDriver(progress: progress, id: id))
    }

    /// A chart's arrival as an effect on the whole plot, with the same semantics as the bound form: once when the
    /// chart is first on screen, again when `id` changes, never on the way back from a scroll.
    public func chartEntrance(_ style: ChartEntranceStyle, id: some Equatable) -> some View {
        modifier(ChartEntranceEffect(style: style, id: id))
    }
}

private struct ChartEntranceDriver<ID: Equatable>: ViewModifier {
    @Binding var progress: CGFloat
    let id: ID

    @Environment(\.chartEntranceDisabled) private var disabled
    @ReduceMotion private var reduceMotion
    @State private var entered = false

    func body(content: Content) -> some View {
        content
            .onScrollVisibilityChange(threshold: ChartEntranceRules.visibleShare) { visible in
                guard visible, !entered else { return }
                entered = true
                play()
            }
            .onChange(of: id) {
                // A series it has not shown yet arrives with the chart.
                guard entered else { return }
                var instant = Transaction(animation: nil)
                instant.disablesAnimations = true
                withTransaction(instant) { progress = 0 }
                Task { @MainActor in play() }
            }
    }

    private func play() {
        withAnimation(reduceMotion || disabled ? nil : Motion.draw) { progress = 1 }
    }
}

private struct ChartEntranceEffect<ID: Equatable>: ViewModifier {
    let style: ChartEntranceStyle
    let id: ID

    @Environment(\.chartEntranceDisabled) private var disabled
    @State private var progress: CGFloat = 0

    /// How far past its own bounds a masked plot may still draw: a figure above a column, a label past an edge.
    private static var bleed: CGFloat { ChartMetrics.glowRadius * 4 }

    func body(content: Content) -> some View {
        // Disabled, the plot is settled from its first frame: a snapshot never sees an empty one.
        effect(content, progress: disabled ? 1 : progress).chartEntrance($progress, id: id)
    }

    @ViewBuilder
    private func effect(_ content: Content, progress: CGFloat) -> some View {
        switch style {
        case .rise:
            content.scaleEffect(x: 1, y: progress, anchor: .bottom)
        case .wipe:
            content.mask {
                Rectangle()
                    .padding(-Self.bleed)
                    .scaleEffect(x: progress, y: 1, anchor: .leading)
            }
        case .sweep:
            content.mask {
                ChartEntranceSweep(progress: progress).padding(-Self.bleed)
            }
        case .fade:
            content.opacity(progress)
        }
    }
}

/// The sector of a dial that has arrived: from twelve o'clock clockwise through `progress` of the circle, wide
/// enough to cover the corners of the rect it is drawn in.
struct ChartEntranceSweep: Shape {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let share = min(max(progress, 0), 1)
        guard share > 0 else { return Path() }
        guard share < 1 else { return Path(rect) }
        let centre = CGPoint(x: rect.midX, y: rect.midY)
        // The half diagonal: the sector reaches the rect's corners.
        let radius = (rect.width * rect.width + rect.height * rect.height).squareRoot() / 2
        var path = Path()
        path.move(to: centre)
        path.addArc(
            center: centre,
            radius: radius,
            startAngle: .radians(PolarMath.top),
            endAngle: .radians(PolarMath.top + 2 * .pi * share),
            clockwise: false
        )
        path.closeSubpath()
        return path
    }
}

/// Re-evaluates its content on every frame of the progress's animation, so a canvas can draw the frame.
private struct ChartProgress<Content: View>: View, Animatable {
    var progress: CGFloat
    let content: (CGFloat) -> Content

    nonisolated var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        content(progress)
    }
}

/// A chart's values as one animatable vector, so a change of data moves every mark from its old value to its new
/// one. Vectors of different lengths meet by treating the missing values as zero: a new bar grows from the
/// baseline, a removed one sinks to it.
struct AnimatableValues: VectorArithmetic, Sendable {
    var values: [Double]

    init(_ values: [Double] = []) {
        self.values = values
    }

    static var zero: AnimatableValues { AnimatableValues() }

    static func + (lhs: AnimatableValues, rhs: AnimatableValues) -> AnimatableValues {
        combine(lhs, rhs, +)
    }

    static func - (lhs: AnimatableValues, rhs: AnimatableValues) -> AnimatableValues {
        combine(lhs, rhs, -)
    }

    mutating func scale(by rhs: Double) {
        for index in values.indices { values[index] *= rhs }
    }

    var magnitudeSquared: Double {
        values.reduce(0) { $0 + $1 * $1 }
    }

    private static func combine(
        _ lhs: AnimatableValues,
        _ rhs: AnimatableValues,
        _ operation: (Double, Double) -> Double
    ) -> AnimatableValues {
        let count = max(lhs.values.count, rhs.values.count)
        return AnimatableValues((0..<count).map { index in
            operation(
                index < lhs.values.count ? lhs.values[index] : 0,
                index < rhs.values.count ? rhs.values[index] : 0
            )
        })
    }
}

/// Draws a chart's data as it stands on each frame of a change: the plot is handed the values in flight.
///
/// `values` is one array per series. They are flattened into one vector for the animation and handed back in the
/// shape they came in.
///
/// With a `scale`, what travels is each value's place on its own scale, not the value. New data usually brings
/// a new scale with it: a bar worth 10 moving to 2 while the axis shrinks from 10 to 2 would otherwise be drawn,
/// under the axis it is heading for, five plots tall until the last frame. Travelling by place, it glides from
/// where it stood to where it will stand.
struct AnimatedValues<Content: View>: View, Animatable {
    private var vector: AnimatableValues
    private let shape: [Int]
    private let scales: [ChartScale?]
    private let content: ([[Double]]) -> Content

    init(_ values: [[Double]], scale: ChartScale? = nil, @ViewBuilder content: @escaping ([[Double]]) -> Content) {
        self.init(values, scales: values.map { _ in scale }, content: content)
    }

    /// One scale per series, for a chart whose series read against different axes.
    init(_ values: [[Double]], scales: [ChartScale?], @ViewBuilder content: @escaping ([[Double]]) -> Content) {
        self.vector = AnimatableValues(values.indices.flatMap { series in
            values[series].map { Self.place($0, on: scales.indices.contains(series) ? scales[series] : nil) }
        })
        self.shape = values.map(\.count)
        self.scales = scales
        self.content = content
    }

    /// A value's place on `scale` (not clamped), or the value itself without one.
    static func place(_ value: Double, on scale: ChartScale?) -> Double {
        guard value.isFinite else { return 0 }
        guard let scale, scale.upper > scale.lower else { return value }
        return scale.fraction(value)
    }

    /// The value standing at `place` of `scale`: the inverse of ``place(_:on:)``.
    static func value(at place: Double, on scale: ChartScale?) -> Double {
        guard let scale, scale.upper > scale.lower else { return place }
        return scale.lower + place * (scale.upper - scale.lower)
    }

    nonisolated var animatableData: AnimatableValues {
        get { vector }
        set { vector = newValue }
    }

    var body: some View {
        var offset = 0
        let series: [[Double]] = shape.indices.map { index in
            let count = shape[index]
            let scale = scales.indices.contains(index) ? scales[index] : nil
            defer { offset += count }
            return (0..<count).map {
                Self.value(at: offset + $0 < vector.values.count ? vector.values[offset + $0] : Self.place(0, on: scale), on: scale)
            }
        }
        content(series)
    }
}

extension View {
    /// Moves the chart's marks to new data on ``MisotoMotion/Motion/draw``, or at once under Reduce Motion. Data
    /// of another series (``SwiftUI/View/chartIdentity(_:)``) is not travelled to: it replaces the old at once,
    /// under the arrival ``ChartEntrance`` replays.
    func chartDataAnimation(_ values: [[Double]], reduceMotion: Bool) -> some View {
        modifier(ChartDataAnimation(values: values, reduceMotion: reduceMotion))
    }
}

private struct ChartDataAnimation: ViewModifier {
    let values: [[Double]]
    let reduceMotion: Bool

    @Environment(\.chartIdentity) private var identity

    func body(content: Content) -> some View {
        content
            .id(identity)
            .transition(.identity)
            .animation(Motion.unless(reduceMotion, Motion.draw), value: values)
    }
}
