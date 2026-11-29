import CoreGraphics
import Foundation

/// A linear value scale with round bounds and round ticks. Pure, so it is tested without a view.
struct ChartScale: Equatable, Sendable {
    let lower: Double
    let upper: Double
    let ticks: [Double]

    /// A share of one, for percent arrangements: 0, 50%, 100%.
    static let unit = ChartScale(lower: 0, upper: 1, ticks: [0, 0.5, 1])

    /// The scale that holds `values` between round bounds with about `target` intervals. It includes zero unless
    /// `includesZero` is off (a line of heart rates has no business starting at zero); a flat or empty series
    /// still gets a scale with width.
    static func nice(_ values: [Double], target: Int = 4, includesZero: Bool = true) -> ChartScale {
        let finite = values.filter(\.isFinite)
        var low = finite.min() ?? 0
        var high = finite.max() ?? 0
        if includesZero {
            low = min(low, 0)
            high = max(high, 0)
        }
        if high <= low {
            // No width: open it around the one value, on round numbers.
            if low == 0 { return ChartScale(lower: 0, upper: 1, ticks: [0, 0.5, 1]) }
            let pad = abs(low) * 0.1
            low -= pad
            high += pad
        }
        let step = niceStep((high - low) / Double(max(target, 1)))
        let lower = (low / step).rounded(.down) * step
        let upper = (high / step).rounded(.up) * step
        let count = Int(((upper - lower) / step).rounded())
        let ticks = (0...max(count, 1)).map { tidy(lower + Double($0) * step, step: step) }
        return ChartScale(lower: tidy(lower, step: step), upper: tidy(upper, step: step), ticks: ticks)
    }

    /// The round step at or above `raw`: 1, 2 or 5 times a power of ten, so a tick never needs a digit more than
    /// its neighbours to print.
    static func niceStep(_ raw: Double) -> Double {
        guard raw > 0, raw.isFinite else { return 1 }
        let magnitude = pow(10, (log10(raw)).rounded(.down))
        let normalised = raw / magnitude
        let step: Double = switch normalised {
        case ...1: 1
        case ...2: 2
        case ...5: 5
        default: 10
        }
        return step * magnitude
    }

    /// Removes the binary dust of `lower + n * step` (0.30000000000000004), so ticks print as written.
    private static func tidy(_ value: Double, step: Double) -> Double {
        let digits = max(0, 3 - Int(log10(step).rounded(.down)))
        let factor = pow(10, Double(min(digits, 12)))
        return (value * factor).rounded() / factor
    }

    /// Where `value` stands between the bounds: 0 at `lower`, 1 at `upper`. Not clamped.
    func fraction(_ value: Double) -> Double {
        guard upper > lower else { return 0 }
        return (value - lower) / (upper - lower)
    }

    /// The y of `value` in a plot `rect` whose top is `upper`.
    func y(_ value: Double, in rect: CGRect) -> CGFloat {
        rect.maxY - CGFloat(fraction(value)) * rect.height
    }

    /// The x of `value` in a plot `rect` whose leading edge is `lower`.
    func x(_ value: Double, in rect: CGRect) -> CGFloat {
        rect.minX + CGFloat(fraction(value)) * rect.width
    }
}

/// Where evenly spaced marks sit across a plot, and which mark a point lands on.
enum ChartSlots: Sendable, Equatable {
    /// Equal bands, each mark centred in its own: bars.
    case bands
    /// The first mark on the leading edge and the last on the trailing one: a line.
    case edges

    /// The centre of mark `index` of `count` across `width`.
    func centre(_ index: Int, count: Int, width: CGFloat) -> CGFloat {
        guard count > 0 else { return 0 }
        switch self {
        case .bands:
            return (CGFloat(index) + 0.5) * width / CGFloat(count)
        case .edges:
            guard count > 1 else { return width / 2 }
            return CGFloat(index) * width / CGFloat(count - 1)
        }
    }

    /// The mark nearest `x`. A point outside `0...width` is no mark unless `clamped`, which a scrub is.
    func index(at x: CGFloat, count: Int, width: CGFloat, clamped: Bool) -> Int? {
        guard count > 0, width > 0 else { return nil }
        if !clamped, x < 0 || x > width { return nil }
        let raw: CGFloat = switch self {
        case .bands: (x / width * CGFloat(count)).rounded(.down)
        case .edges: count > 1 ? (x / width * CGFloat(count - 1)).rounded() : 0
        }
        return min(max(Int(raw), 0), count - 1)
    }
}

/// How the series of a bar chart share a category.
public enum ChartBarArrangement: Sendable, Hashable {
    /// Side by side.
    case grouped
    /// One on another, the total on top.
    case stacked
    /// One on another, each category filling the plot: shares of a whole.
    case percent
}

/// One bar, fully grown: which value it draws and where.
struct BarMark: Equatable, Sendable {
    let series: Int
    let category: Int
    /// The bar from its baseline end to its value end. Its growth is applied when it is drawn.
    let rect: CGRect
    /// Whether this is the bar's outermost segment, which carries the rounded end.
    let isOuter: Bool
}

/// The rects of a bar chart's marks. Pure, so grouping and stacking are tested without drawing.
enum BarLayout {
    /// The widest a single bar is drawn, so three bars are not three slabs.
    static let maximumBarWidth: CGFloat = 32
    /// The share of its band a bar, or a group of bars, fills.
    static let bandFill: CGFloat = 0.64
    /// Between the bars of a group.
    static let groupGap: CGFloat = 2

    /// The width of one bar when `groups` bars share a band `band` wide.
    static func barWidth(band: CGFloat, groups: Int, maximum: CGFloat = maximumBarWidth) -> CGFloat {
        let groups = CGFloat(max(groups, 1))
        let room = band * bandFill - groupGap * (groups - 1)
        return max(min(room / groups, max(maximum, 1)), 1)
    }

    /// Each category's values as shares of its own total; a category summing to nothing stays empty.
    static func shares(_ values: [[Double]]) -> [[Double]] {
        let categories = values.map(\.count).max() ?? 0
        let totals = (0..<categories).map { category in
            values.reduce(0) { $0 + max(value($1, category), 0) }
        }
        return values.map { series in
            (0..<categories).map { totals[$0] > 0 ? max(value(series, $0), 0) / totals[$0] : 0 }
        }
    }

    /// The largest stack: what a stacked chart's scale has to reach.
    static func stackTotals(_ values: [[Double]]) -> [Double] {
        let categories = values.map(\.count).max() ?? 0
        return (0..<categories).map { category in values.reduce(0) { $0 + max(value($1, category), 0) } }
    }

    /// Vertical bars in `rect`: `values` is one array per series, each one value per category.
    static func vertical(
        values: [[Double]],
        arrangement: ChartBarArrangement,
        scale: ChartScale,
        in rect: CGRect,
        maximumBarWidth: CGFloat = maximumBarWidth
    ) -> [BarMark] {
        let categories = values.map(\.count).max() ?? 0
        guard categories > 0, rect.width > 0 else { return [] }
        let band = rect.width / CGFloat(categories)
        let data = arrangement == .percent ? shares(values) : values
        var marks: [BarMark] = []
        switch arrangement {
        case .grouped:
            let width = barWidth(band: band, groups: data.count, maximum: maximumBarWidth)
            let group = width * CGFloat(data.count) + groupGap * CGFloat(data.count - 1)
            let zero = scale.y(min(max(0, scale.lower), scale.upper), in: rect)
            for category in 0..<categories {
                let start = rect.minX + (CGFloat(category) + 0.5) * band - group / 2
                for (series, seriesValues) in data.enumerated() {
                    let y = scale.y(value(seriesValues, category), in: rect)
                    marks.append(BarMark(
                        series: series,
                        category: category,
                        rect: CGRect(
                            x: start + CGFloat(series) * (width + groupGap),
                            y: min(y, zero),
                            width: width,
                            height: abs(zero - y)
                        ),
                        isOuter: true
                    ))
                }
            }
        case .stacked, .percent:
            let width = barWidth(band: band, groups: 1, maximum: maximumBarWidth)
            for category in 0..<categories {
                var running = 0.0
                let last = data.lastIndex { value($0, category) > 0 }
                for (series, seriesValues) in data.enumerated() {
                    let amount = max(value(seriesValues, category), 0)
                    let bottom = scale.y(running, in: rect)
                    let top = scale.y(running + amount, in: rect)
                    running += amount
                    marks.append(BarMark(
                        series: series,
                        category: category,
                        rect: CGRect(
                            x: rect.minX + (CGFloat(category) + 0.5) * band - width / 2,
                            y: top,
                            width: width,
                            height: bottom - top
                        ),
                        isOuter: series == last
                    ))
                }
            }
        }
        return marks
    }

    /// `rect` grown to `progress` of itself away from the line `baseline` (a y for vertical bars).
    static func grown(_ rect: CGRect, fromY baseline: CGFloat, progress: CGFloat) -> CGRect {
        let top = baseline + (rect.minY - baseline) * progress
        let bottom = baseline + (rect.maxY - baseline) * progress
        return CGRect(x: rect.minX, y: min(top, bottom), width: rect.width, height: abs(bottom - top))
    }

    private static func value(_ series: [Double], _ index: Int) -> Double {
        guard series.indices.contains(index), series[index].isFinite else { return 0 }
        return series[index]
    }
}
