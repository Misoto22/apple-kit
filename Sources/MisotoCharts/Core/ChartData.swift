import Foundation
import SwiftUI

/// One named run of values over a chart's categories: a bar group, a line, a radar reading.
public struct ChartSeries: Identifiable, Hashable, Sendable {
    public var name: String
    /// One value per category, in the categories' order.
    public var values: [Double]
    /// The series' colour; nil takes the next colour of the environment's ``ChartPalette``.
    public var color: Color?

    public var id: String { name }

    public init(_ name: String, values: [Double], color: Color? = nil) {
        self.name = name
        self.values = values
        self.color = color
    }
}

/// One labelled value: a donut slice, a strip segment, a horizontal bar.
public struct ChartDatum: Hashable, Sendable {
    public var label: String
    public var value: Double
    /// The mark's colour; nil takes the next colour of the environment's ``ChartPalette``.
    public var color: Color?

    public init(_ label: String, _ value: Double, color: Color? = nil) {
        self.label = label
        self.value = value
        self.color = color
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

    public init(_ label: String, _ value: Double) {
        self.label = label
        self.value = value
    }

    /// The mean of `values`, named "Average" in the reader's language; nil when there is nothing to average.
    public static func average(of values: [Double]) -> ChartReference? {
        let finite = values.filter(\.isFinite)
        guard !finite.isEmpty else { return nil }
        return ChartReference(MisotoChartStrings.average, finite.reduce(0, +) / Double(finite.count))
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
