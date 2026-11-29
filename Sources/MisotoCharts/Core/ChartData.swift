import Foundation
import SwiftUI

/// One named run of values over a chart's categories: a bar group, a line, a radar reading.
public struct ChartSeries: Identifiable, Hashable, Sendable {
    public var name: String
    /// One value per category, in the categories' order. A value that is not a number (`.nan`) is a category
    /// with no reading: a line breaks there, a bar draws nothing, and the callout says so.
    public var values: [Double]
    /// The series' colour; nil takes the next colour of the environment's ``ChartPalette``.
    public var color: Color?

    public var id: String { name }

    public init(_ name: String, values: [Double], color: Color? = nil) {
        self.name = name
        self.values = values
        self.color = color
    }

    /// A series with gaps: nil is a category nothing was measured in. A line through it breaks rather than
    /// drawing a slope across what nobody measured.
    public init(_ name: String, readings: [Double?], color: Color? = nil) {
        self.init(name, values: readings.map { $0 ?? .nan }, color: color)
    }

    /// Which categories have a reading.
    var measured: [Bool] { values.map(\.isFinite) }
}

/// Which categories of a bar chart stand out and which stand back. One column drawn in full ink is the common
/// case (`highlighted: [latest]`); a set covers a tie, and `receded` sets a group a further step back (the
/// weekend's two days).
public struct ChartEmphasis: Hashable, Sendable {
    /// Drawn in full ink (the palette's accent, when it has one) while the rest stand a step back.
    public var highlighted: Set<Int>
    /// Drawn a step further back than the rest.
    public var receded: Set<Int>

    public init(highlighted: Set<Int> = [], receded: Set<Int> = []) {
        self.highlighted = highlighted
        self.receded = receded
    }

    var isEmpty: Bool { highlighted.isEmpty && receded.isEmpty }

    /// The share of its ink category `index` keeps: whole when highlighted, or when nothing is; a step back
    /// beside a highlighted one; a step further back when receded.
    func tone(_ index: Int) -> Double {
        if highlighted.contains(index) { return 1 }
        if receded.contains(index) { return highlighted.isEmpty ? ChartMetrics.secondTone : ChartMetrics.thirdTone }
        return highlighted.isEmpty ? 1 : ChartMetrics.secondTone
    }
}

/// Where a chart prints its value ticks.
public enum ChartValueAxis: Sendable, Hashable {
    /// Down the trailing edge: the default.
    case trailing
    /// Down the leading edge, where a reader of a rate looks first.
    case leading
    /// Not at all: the gridlines go with it and only the floor is ruled. A chart that hides its axis should
    /// print its extremes, so the line still has a scale.
    case hidden
}

/// How closely a chart's category labels may stand.
public enum ChartAxisLabels: Sendable, Hashable {
    /// Thinned to an even stride with room between neighbours: the default.
    case spaced
    /// Every label that physically fits, however close their centres: twelve month numbers under twelve
    /// columns, seven initials under a week.
    case packed
}

/// One labelled value: a donut slice, a strip segment, a horizontal bar.
public struct ChartDatum: Hashable, Sendable {
    public var label: String
    public var value: Double
    /// The mark's colour; nil takes the next colour of the environment's ``ChartPalette``.
    public var color: Color?
    /// The caller's own key for the mark (a flight number, a record id), for a chart that can pick a mark by
    /// it; nil when its place in the array is all there is.
    public var id: String?

    public init(_ label: String, _ value: Double, color: Color? = nil, id: String? = nil) {
        self.label = label
        self.value = value
        self.color = color
        self.id = id
    }
}

/// One labelled low-to-high range, with an optional marker between them: a day's temperatures, a price band.
public struct ChartRange: Hashable, Sendable {
    public var label: String
    public var low: Double
    public var high: Double
    public var marker: Double?

    public init(_ label: String, low: Double, high: Double, marker: Double? = nil) {
        self.label = label
        self.low = min(low, high)
        self.high = max(low, high)
        self.marker = marker
    }
}

/// A level a chart's marks are read against, ruled across the plot and named beneath it: a mean, a target, a
/// budget.
public struct ChartReference: Hashable, Sendable {
    /// What the rule is, in the key: "Average", "Goal".
    public var label: String
    public var value: Double
    /// Whether the label is the kit's own "Average", which is re-read in the chart's locale when it is drawn.
    var isKitAverage = false

    public init(_ label: String, _ value: Double) {
        self.label = label
        self.value = value
    }

    /// The mean of `values`, named "Average" in the reader's language; nil when there is nothing to average.
    /// The name follows the SwiftUI environment's locale where the chart is drawn.
    public static func average(of values: [Double]) -> ChartReference? {
        let finite = values.filter(\.isFinite)
        guard !finite.isEmpty else { return nil }
        var reference = ChartReference(MisotoChartStrings.average, finite.reduce(0, +) / Double(finite.count))
        reference.isKitAverage = true
        return reference
    }

    /// The rule's name in `locale`.
    func name(_ locale: Locale) -> String {
        isKitAverage ? MisotoChartStrings.average(locale) : label
    }
}

/// How a chart prints and speaks a value, with its unit.
public struct ChartValueFormat: Sendable {
    public var string: @Sendable (Double) -> String
    /// How the same value prints on an axis tick, where the gutter is narrow; nil prints it as `string` does.
    public var tick: (@Sendable (Double) -> String)?
    /// The value at a given number of decimals, for a scale whose ticks are closer together than the format's
    /// own rounding: 70.02 and 70.04 must not both print "70". The built-in formats have one.
    var precise: (@Sendable (Double, Int) -> String)?

    /// - Parameters:
    ///   - tick: A shorter form for axis ticks (`12M` beside a plot whose callout says `12,000,000`).
    public init(_ string: @escaping @Sendable (Double) -> String, tick: (@Sendable (Double) -> String)? = nil) {
        self.string = string
        self.tick = tick
    }

    public func callAsFunction(_ value: Double) -> String {
        value.isFinite ? string(value) : ""
    }

    /// The format an axis prints its ticks in.
    var axis: ChartValueFormat {
        var format = tick.map { ChartValueFormat($0) } ?? self
        format.precise = precise
        return format
    }

    /// The labels of a scale's ticks. When two ticks would print alike, they are printed with the decimals their
    /// spacing needs instead, where the format knows how.
    func labels(for ticks: [Double]) -> [String] {
        let plain = ticks.map { self($0) }
        guard let precise, Set(plain).count < plain.count else { return plain }
        let sorted = ticks.filter(\.isFinite).sorted()
        let spacing = zip(sorted, sorted.dropFirst()).map { $1 - $0 }.filter { $0 > 0 }.min() ?? 1
        let digits = min(max(Int((-log10(spacing)).rounded(.up)), 0), 6)
        return ticks.map { $0.isFinite ? precise($0, digits) : "" }
    }

    /// Grouped digits: `1,204.5`. A value under one keeps the digits that tell it from its neighbours (`0.004`,
    /// not `0`); on an axis, ten thousand and up prints compact (`12K`, `3.4M`) so the gutter stays narrow.
    public static let number: ChartValueFormat = {
        var format = ChartValueFormat(
            { $0.formatted(.number.precision(.fractionLength(0...fractionDigits($0)))) },
            tick: { value in
                abs(value) >= 10_000
                    ? value.formatted(.number.notation(.compactName).precision(.fractionLength(0...1)))
                    : value.formatted(.number.precision(.fractionLength(0...fractionDigits(value))))
            }
        )
        format.precise = { value, digits in value.formatted(.number.precision(.fractionLength(digits))) }
        return format
    }()

    /// The decimals a value needs to be told from zero: one for ordinary values, up to four for small ones.
    static func fractionDigits(_ value: Double) -> Int {
        let size = abs(value)
        guard size > 0, size < 1, size.isFinite else { return 1 }
        return min(max(Int((-log10(size)).rounded(.up)) + 1, 1), 4)
    }
    /// Compact: `1.2K`, `3.4M`.
    public static let compact = ChartValueFormat {
        $0.formatted(.number.notation(.compactName).precision(.fractionLength(0...1)))
    }
    /// A share of one as a whole percentage: `0.42` reads `42%`.
    public static let percent = ChartValueFormat { $0.formatted(.percent.precision(.fractionLength(0))) }

    /// A number followed by a unit: `72 bpm`.
    ///
    /// - Parameter maximumFractionDigits: The most decimals a value prints: two for a body mass that moves by
    ///   tens of grams.
    public static func unit(_ unit: String, maximumFractionDigits: Int = 1) -> ChartValueFormat {
        var format = ChartValueFormat {
            "\($0.formatted(.number.precision(.fractionLength(0...max(maximumFractionDigits, 0))))) \(unit)"
        }
        format.precise = { value, digits in "\(value.formatted(.number.precision(.fractionLength(digits)))) \(unit)" }
        return format
    }
}

/// How a mark's body is filled. Closed at three (Decision 0001, rule 2).
public enum ChartFill: Sendable, Hashable {
    /// The series colour, flat.
    case solid
    /// The series colour fading towards the baseline.
    case gradient
    /// Diagonal hatching in the series colour over a faint wash: a provisional or secondary series.
    case hatched
}

/// How a line runs between its points.
public enum ChartInterpolation: Sendable, Hashable {
    /// Straight from point to point.
    case linear
    /// A curve through the points, rounded by `curvature` from 0 (straight) to 1 (fully rounded). It is a
    /// monotone cubic at any curvature, so it never draws a value the data does not reach.
    case curved(Double)
    /// Level at each value, changing halfway between two points.
    case stepped

    /// The fully rounded curve: the house default for a line.
    public static let smooth = ChartInterpolation.curved(1)
    /// A gentler bend, between a straight line and ``smooth``.
    public static let soft = ChartInterpolation.curved(0.5)
}

/// How a line is stroked.
public enum ChartStroke: Sendable, Hashable {
    case solid
    /// A projection or a comparison series.
    case dashed
    /// The series colour with a soft halo of itself.
    case glowing
}
