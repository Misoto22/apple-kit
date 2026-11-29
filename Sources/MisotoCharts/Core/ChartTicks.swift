import CoreGraphics
import Foundation

/// One labelled position on a chart's axis: a decade on a strip of release years, noon on a day.
public struct ChartTick: Hashable, Sendable {
    public var value: Double
    public var label: String

    public init(_ value: Double, _ label: String) {
        self.value = value
        self.label = label
    }
}

/// Round ceilings for a scale that is ruled at its floor, its middle and its top. A scale a reader can use ends
/// on a number they can say (400, not 387) and its halfway line is one too. Pure, so it is tested without a view.
enum ChartTicks {
    /// The leading digits a scale may end on. Each one's half is as round as it is.
    private static let steps: [Double] = [1, 1.2, 1.6, 2, 3, 4, 5, 6, 8, 10]

    /// The least round number at or above `value`. `integral` is for a scale of counts, whose halfway line must
    /// be a whole number too: a chart of plays cannot rule "1.5".
    static func ceiling(_ value: Double, integral: Bool = false) -> Double {
        guard value.isFinite, value > 0 else { return integral ? 2 : 1 }
        let magnitude = pow(10, (log10(value)).rounded(.down))
        for scale in [magnitude, magnitude * 10] {
            for step in steps {
                let candidate = step * scale
                guard candidate >= value * (1 - 1e-9) else { continue }
                if integral, !isWhole(candidate / 2) { continue }
                return candidate
            }
        }
        return magnitude * 100
    }

    private static func isWhole(_ value: Double) -> Bool {
        abs(value - value.rounded()) < 1e-6
    }
}

/// The two scales of ``MisotoShareChart``: the subject's count on the leading edge, from zero to a round ceiling,
/// and its share of the whole on the trailing one, from zero to a round percentage. Both are ruled at the same
/// three heights, so one set of gridlines carries a number at each end. Pure, so it is tested without a view.
struct ShareScale: Equatable, Sendable {
    /// The count the top rule stands for.
    let countCeiling: Double
    /// The share, 0 to 1, the top rule stands for.
    let shareCeiling: Double

    /// The heights the plot is ruled at, as shares of it.
    static let rules: [Double] = [0, 0.5, 1]

    init(counts: [Double], shares: [Double?]) {
        let top = counts.filter(\.isFinite).max() ?? 0
        let whole = counts.allSatisfy { $0 == $0.rounded() }
        countCeiling = ChartTicks.ceiling(top, integral: whole)
        let share = shares.compactMap { $0 }.filter(\.isFinite).max() ?? 0
        // In percent, so the ceiling is a round percentage, and never past the whole.
        shareCeiling = min(ChartTicks.ceiling(share * 100), 100) / 100
    }

    /// A bucket's share of the whole, or nil where the whole is nothing: a month with no listening at all has no
    /// share to plot.
    static func share(count: Double, whole: Double) -> Double? {
        guard whole > 0, count.isFinite, whole.isFinite else { return nil }
        return min(max(count / whole, 0), 1)
    }

    /// The count scale and the share scale, each ruled at the floor, the middle and the top.
    var counts: ChartScale {
        ChartScale(lower: 0, upper: countCeiling, ticks: Self.rules.map { $0 * countCeiling })
    }

    var shares: ChartScale {
        ChartScale(lower: 0, upper: shareCeiling, ticks: Self.rules.map { $0 * shareCeiling })
    }
}

/// One day as an axis: twenty-four hourly values, each covering `[h, h+1)`, so the axis closes at 24:00 and is
/// ticked at the quarter points. One definition, so no two charts disagree about the length of a day.
enum HourAxis {
    static let hours = 24
    /// The quarter points, closing at midnight.
    static let ticks = [0, 6, 12, 18, hours]

    /// "00", "06", "24".
    static func label(_ hour: Int) -> String {
        hour < 10 ? "0\(hour)" : "\(hour)"
    }

    /// "14:00–15:00": the hour a value covers.
    static func window(_ hour: Int) -> String {
        "\(label(hour)):00–\(label(hour + 1)):00"
    }
}

/// How the dots of ``MisotoDotStrip`` avoid each other: every dot keeps its exact place along the axis, and one
/// that would overlap a neighbour is lifted to the next row up. No jitter (a jittered dot is in a place its value
/// did not put it), so a pile's height is how many values fell there. Pure, so it is tested without a view.
enum DotStack {
    /// One dot's place: its index in the input, where it sits along the axis, and how many rows up it was lifted.
    struct Placed: Equatable {
        let index: Int
        let x: CGFloat
        let row: Int
    }

    /// The sizes tried, largest first: a strip of five flights gets dots worth tapping, one of three hundred gets
    /// a texture.
    static let diameters: [CGFloat] = [9, 7, 5.5, 4, 3]
    static let gap: CGFloat = 1.5

    /// Each dot in the lowest row where it clears every dot already there by `diameter + gap`, taken left to
    /// right. Returned in input order.
    static func place(_ xs: [CGFloat], diameter: CGFloat, gap: CGFloat = gap) -> [Placed] {
        let order = xs.indices.sorted { xs[$0] == xs[$1] ? $0 < $1 : xs[$0] < xs[$1] }
        // The last x placed in each row: in ascending order nothing else in the row can be nearer.
        var rowEnds: [CGFloat] = []
        var placed = [Placed?](repeating: nil, count: xs.count)
        for index in order {
            let x = xs[index]
            let row = rowEnds.firstIndex { x - $0 >= diameter + gap } ?? rowEnds.count
            if row == rowEnds.count {
                rowEnds.append(x)
            } else {
                rowEnds[row] = x
            }
            placed[index] = Placed(index: index, x: x, row: row)
        }
        return placed.compactMap { $0 }
    }

    /// How many rows a placement stands.
    static func rows(_ placed: [Placed]) -> Int {
        (placed.map(\.row).max() ?? -1) + 1
    }

    /// The largest dot whose piles stand within `height`, and its placement; the smallest when none does.
    static func fit(_ xs: [CGFloat], height: CGFloat) -> (diameter: CGFloat, placed: [Placed]) {
        for diameter in diameters {
            let placed = place(xs, diameter: diameter)
            if CGFloat(rows(placed)) * (diameter + gap) <= height {
                return (diameter, placed)
            }
        }
        let least = diameters.last ?? 3
        return (least, place(xs, diameter: least))
    }

    /// The distance between two rows of a pile: a dot and its gap, squeezed when even the smallest dot's piles
    /// would stand taller than `height`, so the tallest pile still ends inside the plot.
    static func pitch(diameter: CGFloat, rows: Int, height: CGFloat) -> CGFloat {
        guard rows > 1 else { return diameter + gap }
        return min(diameter + gap, max((height - diameter) / CGFloat(rows - 1), 0))
    }

    /// The middle value: the mean of the middle two of an even count.
    static func median(_ values: [Double]) -> Double? {
        let sorted = values.filter(\.isFinite).sorted()
        guard !sorted.isEmpty else { return nil }
        let middle = sorted.count / 2
        return sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    }

    /// The arithmetic mean.
    static func mean(_ values: [Double]) -> Double? {
        let finite = values.filter(\.isFinite)
        guard !finite.isEmpty else { return nil }
        return finite.reduce(0, +) / Double(finite.count)
    }

    /// The dot nearest a point, among dots at `centres`. A tap must land within `reach` of one; a scrub takes
    /// the nearest however far.
    static func nearest(to point: CGPoint, centres: [CGPoint], reach: CGFloat?) -> Int? {
        func distance(_ centre: CGPoint) -> CGFloat {
            let (dx, dy) = (centre.x - point.x, centre.y - point.y)
            return (dx * dx + dy * dy).squareRoot()
        }
        guard let best = centres.indices.min(by: { distance(centres[$0]) < distance(centres[$1]) }) else { return nil }
        if let reach, distance(centres[best]) > reach { return nil }
        return best
    }
}

/// Where a dumbbell's two dots land on its track. Pure, so the arithmetic is tested without drawing.
enum DumbbellLayout {
    /// Two dots closer than this share of the track overlap into one blob, so a pair that differs at all is
    /// pushed apart to read as two.
    static let minimumSeparation = 0.06

    /// Both dots' places as shares of the track, pushed apart when they would overlap. Two equal readings stay
    /// on top of each other (that is the answer, not a drawing fault), so only a real difference is widened.
    static func positions(from: Double, to: Double, scale: ChartScale) -> (from: Double, to: Double) {
        let a = min(max(scale.fraction(from), 0), 1)
        let b = min(max(scale.fraction(to), 0), 1)
        let gap = b - a
        guard from != to, abs(gap) < minimumSeparation else { return (a, b) }
        let half = minimumSeparation / 2
        let middle = min(max((a + b) / 2, half), 1 - half)
        let push = gap < 0 ? -half : half
        return (middle - push, middle + push)
    }
}

/// The runs and readings of ``MisotoRangeBand``. Pure, so it is tested without a view.
enum RangeBandLayout {
    /// The stretches of consecutive measured buckets. The band and the line are drawn one per run, so a week
    /// without readings is a gap and never a straight line drawn across what nobody measured.
    static func runs(_ measured: [Bool]) -> [Range<Int>] {
        var runs: [Range<Int>] = []
        var start: Int?
        for index in measured.indices {
            if measured[index] {
                if start == nil { start = index }
            } else if let open = start {
                runs.append(open..<index)
                start = nil
            }
        }
        if let open = start { runs.append(open..<measured.count) }
        return runs
    }

    /// The bucket holding the highest high and the one holding the lowest low, when more than one is measured.
    static func extremes(lows: [Double?], highs: [Double?]) -> (high: Int, low: Int)? {
        let measuredHighs = highs.indices.compactMap { index in highs[index].map { (index, $0) } }
        let measuredLows = lows.indices.compactMap { index in lows[index].map { (index, $0) } }
        guard measuredHighs.count > 1,
              let high = measuredHighs.max(by: { $0.1 < $1.1 }),
              let low = measuredLows.min(by: { $0.1 < $1.1 })
        else { return nil }
        return (high.0, low.0)
    }
}
