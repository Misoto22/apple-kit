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

/// How a chart prints and speaks a value, with its unit.
public struct ChartValueFormat: Sendable {
    public var string: @Sendable (Double) -> String

    public init(_ string: @escaping @Sendable (Double) -> String) {
        self.string = string
    }

    public func callAsFunction(_ value: Double) -> String {
        value.isFinite ? string(value) : ""
    }

    /// Grouped digits with at most one decimal: `1,204.5`.
    public static let number = ChartValueFormat { $0.formatted(.number.precision(.fractionLength(0...1))) }
    /// Compact: `1.2K`, `3.4M`.
    public static let compact = ChartValueFormat {
        $0.formatted(.number.notation(.compactName).precision(.fractionLength(0...1)))
    }
    /// A share of one as a whole percentage: `0.42` reads `42%`.
    public static let percent = ChartValueFormat { $0.formatted(.percent.precision(.fractionLength(0))) }

    /// A number followed by a unit: `72 bpm`.
    public static func unit(_ unit: String) -> ChartValueFormat {
        ChartValueFormat { "\($0.formatted(.number.precision(.fractionLength(0...1)))) \(unit)" }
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
