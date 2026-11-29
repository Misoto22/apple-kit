import MisotoMotion
import MisotoTheme
import SwiftUI

#if os(iOS)
import UIKit

/// A one-finger drag across a chart that only begins when the finger's first movement runs more across than down.
/// A chart usually sits in a vertical scroll view: a SwiftUI `DragGesture` there either blocks the page's scroll
/// or scrubs while the page scrolls, whereas a UIKit pan can decline to begin and hand a vertical drag back.
struct ChartScrubRecognizer: UIGestureRecognizerRepresentable {
    let moved: (CGPoint) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator {
        Coordinator()
    }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let recognizer = UIPanGestureRecognizer()
        recognizer.maximumNumberOfTouches = 1
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        guard recognizer.state == .began || recognizer.state == .changed else { return }
        moved(context.converter.localLocation)
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            return ChartScrub.isAcross(
                translation: pan.translation(in: pan.view),
                velocity: pan.velocity(in: pan.view)
            )
        }
    }
}
#endif

enum ChartScrub {
    /// Whether a movement reads as a scrub: more across than down. The translation decides; a pan asked before
    /// it has moved falls back on its velocity.
    static func isAcross(translation: CGPoint, velocity: CGPoint) -> Bool {
        let movement = translation == .zero ? velocity : translation
        return abs(movement.x) > abs(movement.y)
    }
}

extension View {
    /// Reads a tap and a horizontal scrub on a chart's plot, in the plot's own coordinates.
    func chartPointer(_ handle: @escaping (CGPoint, ChartPointer) -> Void) -> some View {
        modifier(ChartPointerModifier(handle: handle))
    }
}

private struct ChartPointerModifier: ViewModifier {
    let handle: (CGPoint, ChartPointer) -> Void

    func body(content: Content) -> some View {
        let tappable = content
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { handle($0, .tap) }
        #if os(iOS)
        tappable.gesture(ChartScrubRecognizer { handle($0, .scrub) })
        #else
        tappable.gesture(
            DragGesture(minimumDistance: 8, coordinateSpace: .local).onChanged { handle($0.location, .scrub) }
        )
        #endif
    }
}

/// What a tap that changes a chart's selection feels like. A scrub is silent whatever this says
/// (`docs/haptics.md`, rule 1).
public enum ChartSelectionFeedback: Sendable, Hashable {
    /// The system's selection tick: the default.
    case selection
    /// Nothing: for an app whose rule is that reading a chart is silent.
    case none

    /// The haptic a tap plays, or nil for none.
    var sensory: SensoryFeedback? {
        switch self {
        case .selection: .selection
        case .none: nil
        }
    }
}

extension EnvironmentValues {
    /// What a selecting tap feels like in the charts below. Set it with
    /// ``SwiftUI/View/chartSelectionFeedback(_:)``.
    @Entry public var chartSelectionFeedback: ChartSelectionFeedback = .selection
}

extension View {
    /// What a tap that changes the selection feels like in every chart below: `.selection` (the default tick) or
    /// `.none`.
    nonisolated public func chartSelectionFeedback(_ feedback: ChartSelectionFeedback) -> some View {
        environment(\.chartSelectionFeedback, feedback)
    }

    /// Plays the environment's selection feedback each time `taps` changes.
    func chartSelectionHaptic(_ taps: Int) -> some View {
        modifier(ChartSelectionHaptic(taps: taps))
    }
}

private struct ChartSelectionHaptic: ViewModifier {
    let taps: Int

    @Environment(\.chartSelectionFeedback) private var feedback

    func body(content: Content) -> some View {
        content.sensoryFeedback(trigger: taps) { _, _ in feedback.sensory }
    }
}

/// A chart's selection: the caller's binding when one is given, the chart's own state otherwise.
@propertyWrapper
struct ChartSelectionState: DynamicProperty {
    @State private var local: Int?
    /// How many taps have changed the selection: what the selection haptic fires on. A scrub moves the selection
    /// continuously and stays silent (`docs/haptics.md`, rule 1).
    @State private(set) var taps = 0
    private let external: Binding<Int?>?

    init(_ external: Binding<Int?>?) {
        self.external = external
    }

    var wrappedValue: Int? {
        get { external?.wrappedValue ?? local }
        nonmutating set {
            // A selection never animates: a fading reading over a moving rule is two readings at once.
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) {
                if let external { external.wrappedValue = newValue } else { local = newValue }
            }
        }
    }
}

extension ChartSelectionState {
    /// Sets the selection as a finger did: a tap that changes it is felt, a scrub is not.
    func set(_ value: Int?, by pointer: ChartPointer) {
        if pointer == .tap, value != wrappedValue { taps += 1 }
        wrappedValue = value
    }
}

/// The reading of the selected mark, on one line above the plot: centred over the mark and held inside the plot's
/// edges. The line keeps its height when nothing is selected, so the chart never moves under a finger, and it
/// sits above the plot, so it never covers the mark it names.
struct ChartCallout: View {
    let text: String?
    /// The selected mark's centre as a share of the width.
    var anchor: CGFloat = 0.5

    @Environment(\.misotoTheme) private var theme

    var body: some View {
        CalloutLine(anchor: anchor) {
            // The placeholder holds the line's height at the reader's text size.
            Text(verbatim: text ?? " ")
                .font(theme.typography.caption.font.monospacedDigit().weight(.medium))
                .foregroundStyle(theme.colors.ink)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .transaction { $0.animation = nil }
        .accessibilityHidden(true)
    }

    /// "Mar · 1,204 steps": a mark's label and its value.
    nonisolated static func line(_ label: String, _ value: String) -> String {
        label.isEmpty ? value : "\(label) · \(value)"
    }
}

private struct CalloutLine: Layout {
    let anchor: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let line = subviews.first?.sizeThatFits(.unspecified) ?? .zero
        return CGSize(width: proposal.width ?? line.width, height: line.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            let natural = subview.sizeThatFits(.unspecified)
            let width = min(natural.width, bounds.width)
            let x = ChartSelectionRules.calloutOrigin(textWidth: width, anchor: anchor, span: 0...bounds.width)
            subview.place(
                at: CGPoint(x: bounds.minX + x, y: bounds.midY),
                anchor: .leading,
                proposal: ProposedViewSize(width: width, height: natural.height)
            )
        }
    }
}
