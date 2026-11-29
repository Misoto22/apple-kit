import SwiftUI

/// Adaptive multi-column grid for cards.
public struct CardGrid<Content: View>: View {
    private let minColumnWidth: CGFloat
    private let spacing: CGFloat
    private let content: Content

    public init(minColumnWidth: CGFloat = 280, spacing: CGFloat = 12, @ViewBuilder content: () -> Content) {
        self.minColumnWidth = minColumnWidth
        self.spacing = spacing
        self.content = content()
    }

    public var body: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: minColumnWidth), spacing: spacing)],
            spacing: spacing
        ) {
            content
        }
    }
}

/// Expands a view's bounds around its center to at least `minSize × minSize` (`44 × 44 pt` by default) for touch hit
/// testing without altering visual layout size: the shape behind ``SwiftUI/View/hitShapeOutset(minSize:)``.
public struct HitArea: Shape, Sendable {
    public static let minimum: CGFloat = 44
    public var minSize: CGFloat

    public init(minSize: CGFloat = Self.minimum) {
        self.minSize = minSize
    }

    public func path(in rect: CGRect) -> Path {
        Path(
            rect.insetBy(
                dx: min(0, (rect.width - minSize) / 2),
                dy: min(0, (rect.height - minSize) / 2)
            )
        )
    }
}

/// Lays the view out in at least `minSize × minSize` and makes all of that room its hit target: neighbouring controls
/// keep clear of the target, so two targets never overlap.
private struct HitTargetOutsetModifier: ViewModifier {
    let minSize: CGFloat

    func body(content: Content) -> some View {
        content
            .frame(minWidth: minSize, minHeight: minSize)
            .contentShape(.rect)
    }
}

/// Widens only the hit shape to at least `minSize × minSize`, centred on the view; the layout keeps the view's own size.
private struct HitShapeOutsetModifier: ViewModifier {
    let minSize: CGFloat

    func body(content: Content) -> some View {
        content.contentShape(HitArea(minSize: minSize))
    }
}

private struct ReadableWidthModifier: ViewModifier {
    let maxWidth: CGFloat

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: maxWidth)
            .frame(maxWidth: .infinity)
    }
}

extension View {
    /// Constrains content to a comfortable reading measure (default `640 pt`) centred in wider containers (iPad/Mac).
    public func readableWidth(maxWidth: CGFloat = 640) -> some View {
        modifier(ReadableWidthModifier(maxWidth: maxWidth))
    }

    /// Gives the view a hit target of at least `minSize × minSize` (`44 pt` by default) **and lays that room out**: a
    /// 12 pt glyph takes 44 × 44 pt in its container, centred, so the targets of two neighbours cannot overlap.
    ///
    /// This is the behaviour of 0.3.0 and 0.3.1. Releases 0.3.2 and 0.4.0 widened only the hit shape under this name,
    /// which silently shrank every adopter's control; that form is now ``SwiftUI/View/hitShapeOutset(minSize:)``.
    public func hitTargetOutset(minSize: CGFloat = HitArea.minimum) -> some View {
        modifier(HitTargetOutsetModifier(minSize: minSize))
    }

    /// Widens only the hit shape to at least `minSize × minSize` (`44 pt` by default), centred on the view, without
    /// altering its layout size: for a control drawn inside a tight geometry (a pager chevron beside a legend, a toggle
    /// in a row) where the surrounding layout already keeps neighbours apart. The target may overlap a neighbour's;
    /// prefer ``SwiftUI/View/hitTargetOutset(minSize:)`` wherever the room can be laid out.
    public func hitShapeOutset(minSize: CGFloat = HitArea.minimum) -> some View {
        modifier(HitShapeOutsetModifier(minSize: minSize))
    }
}
