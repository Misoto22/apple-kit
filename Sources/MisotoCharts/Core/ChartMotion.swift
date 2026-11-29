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

/// Holds one chart's arrival and hands its plot a progress from 0 (no marks) to 1 (all of them).
///
/// The marks arrive once, the first time a fifth of the chart is on screen, so a chart below the fold draws when
/// it is scrolled to. They collapse and return with ``SwiftUI/EnvironmentValues/chartRevealed``. Under Reduce
/// Motion, or with the entrance disabled, the progress is simply 0 or 1.
struct ChartEntrance<Content: View>: View {
    @ViewBuilder var content: (CGFloat) -> Content

    @Environment(\.chartRevealed) private var revealed
    @Environment(\.chartTransitionRevealed) private var transitionRevealed
    @Environment(\.chartEntranceDisabled) private var disabled
    @ReduceMotion private var reduceMotion
    @State private var entered = false

    /// How much of a chart has to be on screen before it arrives.
    static var visibleShare: Double { 0.2 }

    var body: some View {
        let instant = reduceMotion || disabled
        let shown = revealed && transitionRevealed
        ChartProgress(progress: shown && (entered || instant) ? 1 : 0, content: content)
            // Arriving, the marks draw themselves; leaving, they get out of the way on the shorter standard curve.
            // The draw curve run backwards would leave the first marks lingering as stubs through its long tail.
            .animation(instant ? nil : (shown ? Motion.draw : Motion.slow), value: shown)
            .animation(instant ? nil : Motion.draw, value: entered)
            .onScrollVisibilityChange(threshold: Self.visibleShare) { visible in
                if visible { entered = true }
            }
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
struct AnimatedValues<Content: View>: View, Animatable {
    private var vector: AnimatableValues
    private let shape: [Int]
    private let content: ([[Double]]) -> Content

    init(_ values: [[Double]], @ViewBuilder content: @escaping ([[Double]]) -> Content) {
        self.vector = AnimatableValues(values.flatMap { $0.map { $0.isFinite ? $0 : 0 } })
        self.shape = values.map(\.count)
        self.content = content
    }

    nonisolated var animatableData: AnimatableValues {
        get { vector }
        set { vector = newValue }
    }

    var body: some View {
        var offset = 0
        let series: [[Double]] = shape.map { count in
            defer { offset += count }
            return (0..<count).map { offset + $0 < vector.values.count ? vector.values[offset + $0] : 0 }
        }
        content(series)
    }
}

extension View {
    /// Moves the chart's marks to new data on ``MisotoMotion/Motion/draw``, or at once under Reduce Motion.
    func chartDataAnimation(_ values: [[Double]], reduceMotion: Bool) -> some View {
        animation(Motion.unless(reduceMotion, Motion.draw), value: values)
    }
}
