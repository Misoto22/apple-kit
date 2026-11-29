import SwiftUI

/// The paths of a line and of the area under it. Pure geometry over points already placed in the plot.
enum ChartPath {
    /// The points of `values` in `rect`, spread by `slots`.
    static func points(_ values: [Double], scale: ChartScale, slots: ChartSlots, in rect: CGRect) -> [CGPoint] {
        values.indices.map { index in
            CGPoint(
                x: rect.minX + slots.centre(index, count: values.count, width: rect.width),
                y: scale.y(values[index].isFinite ? values[index] : scale.lower, in: rect)
            )
        }
    }

    /// The line through `points`.
    static func line(_ points: [CGPoint], interpolation: ChartInterpolation) -> Path {
        var path = Path()
        guard let first = points.first else { return path }
        path.move(to: first)
        extend(&path, through: points, interpolation: interpolation)
        return path
    }

    /// The area between the line through `top` and the horizontal `baseline`.
    static func area(_ top: [CGPoint], baseline: CGFloat, interpolation: ChartInterpolation) -> Path {
        guard let first = top.first, let last = top.last else { return Path() }
        var path = line(top, interpolation: interpolation)
        path.addLine(to: CGPoint(x: last.x, y: baseline))
        path.addLine(to: CGPoint(x: first.x, y: baseline))
        path.closeSubpath()
        return path
    }

    /// The band between two lines over the same x positions: one layer of a stacked area.
    static func band(top: [CGPoint], bottom: [CGPoint], interpolation: ChartInterpolation) -> Path {
        guard !top.isEmpty, top.count == bottom.count, let end = bottom.last else { return Path() }
        var path = line(top, interpolation: interpolation)
        path.addLine(to: end)
        extend(&path, through: bottom.reversed(), interpolation: interpolation)
        path.closeSubpath()
        return path
    }

    /// Continues `path`, which stands on `points[0]`, through the rest of them.
    private static func extend(_ path: inout Path, through points: [CGPoint], interpolation: ChartInterpolation) {
        guard points.count > 1 else { return }
        switch interpolation {
        case .linear:
            for point in points.dropFirst() { path.addLine(to: point) }
        case .stepped:
            // The step falls halfway between two points, so each value owns the ground around its own mark.
            for index in 1..<points.count {
                let middle = (points[index - 1].x + points[index].x) / 2
                path.addLine(to: CGPoint(x: middle, y: points[index - 1].y))
                path.addLine(to: CGPoint(x: middle, y: points[index].y))
                path.addLine(to: points[index])
            }
        case .curved(let curvature):
            let bend = CGFloat(min(max(curvature.isFinite ? curvature : 1, 0), 1))
            guard bend > 0 else {
                for point in points.dropFirst() { path.addLine(to: point) }
                return
            }
            let tangents = monotoneTangents(points)
            for index in 1..<points.count {
                let from = points[index - 1]
                let to = points[index]
                let third = (to.x - from.x) / 3
                // Each control point slides from where a straight segment would put it to where the monotone
                // curve does: the bend is a share of the full curve, and stays inside it.
                let chord = (to.y - from.y) / 3
                path.addCurve(
                    to: to,
                    control1: CGPoint(
                        x: from.x + third,
                        y: from.y + chord + (tangents[index - 1] * third - chord) * bend
                    ),
                    control2: CGPoint(
                        x: to.x - third,
                        y: to.y - chord - (tangents[index] * third - chord) * bend
                    )
                )
            }
        }
    }

    /// Fritsch–Carlson tangents: a cubic through the points that never overshoots them, so a smooth line does not
    /// draw a value the data never had.
    static func monotoneTangents(_ points: [CGPoint]) -> [CGFloat] {
        let count = points.count
        guard count > 1 else { return Array(repeating: 0, count: count) }
        let slopes: [CGFloat] = (0..<count - 1).map { index in
            let run = points[index + 1].x - points[index].x
            return run == 0 ? 0 : (points[index + 1].y - points[index].y) / run
        }
        var tangents = [CGFloat](repeating: 0, count: count)
        tangents[0] = slopes[0]
        tangents[count - 1] = slopes[count - 2]
        for index in 1..<max(count - 1, 1) {
            let before = slopes[index - 1]
            let after = slopes[index]
            if before * after <= 0 {
                tangents[index] = 0
            } else {
                let mean = (before + after) / 2
                let limit = 3 * min(abs(before), abs(after))
                tangents[index] = mean < 0 ? -min(abs(mean), limit) : min(abs(mean), limit)
            }
        }
        return tangents
    }
}

/// Angles and points on a circle: donut slices, gauge arcs, radar spokes. Angles are radians, clockwise on screen,
/// from twelve o'clock.
enum PolarMath {
    static let top: CGFloat = -.pi / 2

    static func point(centre: CGPoint, radius: CGFloat, angle: CGFloat) -> CGPoint {
        CGPoint(x: centre.x + cos(angle) * radius, y: centre.y + sin(angle) * radius)
    }

    /// The start and end of each slice of `values` over `sweep` radians from `start`, in order. Values that are
    /// negative or not numbers take no angle; a total of nothing gives no slices at all.
    static func slices(_ values: [Double], start: CGFloat = top, sweep: CGFloat = 2 * .pi) -> [ClosedRange<CGFloat>] {
        let clean = values.map { $0.isFinite ? max($0, 0) : 0 }
        let total = clean.reduce(0, +)
        guard total > 0 else { return [] }
        var angle = start
        return clean.map { value in
            let end = angle + CGFloat(value / total) * sweep
            defer { angle = end }
            return angle...end
        }
    }

    /// The clockwise angle of `point` about `centre`, measured from `start` and wrapped into `0..<2π`.
    static func angle(of point: CGPoint, centre: CGPoint, from start: CGFloat = top) -> CGFloat {
        var angle = atan2(point.y - centre.y, point.x - centre.x) - start
        while angle < 0 { angle += 2 * .pi }
        while angle >= 2 * .pi { angle -= 2 * .pi }
        return angle
    }

    /// The slice a point is on: inside the ring `inner...outer` and inside a slice's angles.
    static func slice(
        at point: CGPoint,
        centre: CGPoint,
        inner: CGFloat,
        outer: CGFloat,
        slices: [ClosedRange<CGFloat>]
    ) -> Int? {
        let distance = hypot(point.x - centre.x, point.y - centre.y)
        guard distance >= inner, distance <= outer else { return nil }
        let angle = angle(of: point, centre: centre) + top
        return slices.firstIndex { $0.upperBound > $0.lowerBound && angle >= $0.lowerBound && angle < $0.upperBound }
    }

    /// One slice of a ring, its sides held `inset` clear of its neighbours' and its corners rounded by stroking
    /// the result (see `MisotoDonutChart`). A slice too thin for its inset comes back empty.
    static func sector(
        centre: CGPoint,
        inner: CGFloat,
        outer: CGFloat,
        angles: ClosedRange<CGFloat>,
        inset: CGFloat
    ) -> Path {
        let outerRadius = outer - inset
        let innerRadius = inner > 0 ? inner + inset : 0
        guard outerRadius > innerRadius, outerRadius > 0 else { return Path() }
        let outerPad = inset / outerRadius
        let span = angles.upperBound - angles.lowerBound
        guard span > 2 * outerPad else { return Path() }
        var path = Path()
        if innerRadius > 0 {
            // The same clearance at the inner edge takes a wider angle; a slice that closes there keeps a point.
            let innerPad = min(inset / innerRadius, span / 2)
            path.addArc(
                center: centre,
                radius: outerRadius,
                startAngle: .radians(angles.lowerBound + outerPad),
                endAngle: .radians(angles.upperBound - outerPad),
                clockwise: false
            )
            path.addArc(
                center: centre,
                radius: innerRadius,
                startAngle: .radians(angles.upperBound - innerPad),
                endAngle: .radians(angles.lowerBound + innerPad),
                clockwise: true
            )
        } else {
            // A pie: the tip stands off the centre along the bisector by the same clearance.
            let middle = (angles.lowerBound + angles.upperBound) / 2
            // Past a half turn the sides open away from each other, and the clearance itself is the reach.
            let reach = span >= .pi ? inset : min(inset / max(sin(span / 2), 0.05), outerRadius / 2)
            path.move(to: point(centre: centre, radius: reach, angle: middle))
            path.addArc(
                center: centre,
                radius: outerRadius,
                startAngle: .radians(angles.lowerBound + outerPad),
                endAngle: .radians(angles.upperBound - outerPad),
                clockwise: false
            )
        }
        path.closeSubpath()
        return path
    }

    /// The mid-radius of concentric ring `index`, the first outermost, each `thickness` wide with `gap` between.
    static func ringRadius(_ index: Int, outer: CGFloat, thickness: CGFloat, gap: CGFloat) -> CGFloat {
        outer - thickness / 2 - CGFloat(index) * (thickness + gap)
    }

    /// The thickness that fits `count` rings between `outer` and a hole of `hole` times it, `gap` apart.
    static func ringThickness(count: Int, outer: CGFloat, hole: CGFloat, gap: CGFloat) -> CGFloat {
        guard count > 0 else { return 0 }
        return max((outer * (1 - hole) - gap * CGFloat(count - 1)) / CGFloat(count), 1)
    }

    /// The concentric ring a point is on, a gap counting for the ring outside it; nil in the hole or beyond.
    static func ringIndex(
        at point: CGPoint,
        centre: CGPoint,
        outer: CGFloat,
        thickness: CGFloat,
        gap: CGFloat,
        count: Int
    ) -> Int? {
        let depth = outer - hypot(point.x - centre.x, point.y - centre.y)
        guard depth >= 0, thickness + gap > 0 else { return nil }
        let index = Int(depth / (thickness + gap))
        return index < count ? index : nil
    }

    /// The angle of radar axis `index` of `count`, the first at twelve o'clock.
    static func spoke(_ index: Int, count: Int) -> CGFloat {
        guard count > 0 else { return top }
        return top + CGFloat(index) / CGFloat(count) * 2 * .pi
    }

    /// A radar reading as a closed polygon: one vertex per axis, at its share of `radius`.
    static func polygon(_ shares: [Double], centre: CGPoint, radius: CGFloat) -> [CGPoint] {
        shares.indices.map { index in
            let share = shares[index].isFinite ? min(max(shares[index], 0), 1) : 0
            return point(centre: centre, radius: radius * CGFloat(share), angle: spoke(index, count: shares.count))
        }
    }

    /// The radar axis nearest a point, by angle.
    static func spokeIndex(at point: CGPoint, centre: CGPoint, count: Int) -> Int? {
        guard count > 0, point != centre else { return nil }
        let turn = angle(of: point, centre: centre) / (2 * .pi)
        return Int((turn * CGFloat(count)).rounded()) % count
    }
}
