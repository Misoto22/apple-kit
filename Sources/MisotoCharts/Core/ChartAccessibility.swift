import Accessibility
import SwiftUI

/// Localized strings bundled inside `MisotoCharts`: what VoiceOver calls an unnamed chart, its axes and its
/// extremes.
public enum MisotoChartStrings {
    public static var resourceBundle: Bundle { .module }

    public static var chart: String {
        String(localized: "chart", defaultValue: "Chart", bundle: .module)
    }

    public static var category: String {
        String(localized: "chart_category", defaultValue: "Category", bundle: .module)
    }

    public static var value: String {
        String(localized: "chart_value", defaultValue: "Value", bundle: .module)
    }

    public static var noData: String {
        String(localized: "chart_no_data", defaultValue: "No data", bundle: .module)
    }

    public static var noReading: String {
        String(localized: "chart_no_reading", defaultValue: "No reading", bundle: .module)
    }

    public static var average: String {
        String(localized: "chart_average", defaultValue: "Average", bundle: .module)
    }

    public static var median: String {
        String(localized: "chart_median", defaultValue: "Median", bundle: .module)
    }

    public static var today: String {
        String(localized: "chart_today", defaultValue: "Today", bundle: .module)
    }

    public static var previous: String {
        String(localized: "chart_previous", defaultValue: "Previous", bundle: .module)
    }

    public static var next: String {
        String(localized: "chart_next", defaultValue: "Next", bundle: .module)
    }

    public static func extremes(highest: String, highestValue: String, lowest: String, lowestValue: String) -> String {
        String(
            localized: "chart_extremes",
            defaultValue: "Highest \(highest), \(highestValue). Lowest \(lowest), \(lowestValue).",
            bundle: .module
        )
    }
}

/// What VoiceOver's audio graph and its chart details read for one chart: the categories along it, by name, and
/// one or more series of values over them. Every chart in the family builds its descriptor here, so a bar chart,
/// a donut and a heat grid all speak the same way.
///
/// The x axis is numbered, and each number is named by its category. Categories repeat (two years' "Sep" in a
/// thirteen-month window) and a categorical axis keys its points by name, which would fold the two into one.
struct ChartDescription: AXChartDescriptorRepresentable {
    struct Series: Equatable {
        let name: String
        /// One value per category; nil is a slot with no reading, which stays in the graph as silence.
        let values: [Double?]
        /// A line through its points rather than separate marks, which the audio graph plays as one tone.
        var isContinuous = false
    }

    var title: String?
    let categories: [String]
    let series: [Series]
    let format: ChartValueFormat

    init(title: String?, categories: [String], series: [Series], format: ChartValueFormat) {
        self.title = title
        self.categories = categories
        self.series = series
        self.format = format
    }

    /// One unnamed series: the commonest chart.
    init(title: String?, categories: [String], values: [Double?], format: ChartValueFormat, continuous: Bool = false) {
        self.init(
            title: title,
            categories: categories,
            series: [Series(name: title ?? MisotoChartStrings.value, values: values, isContinuous: continuous)],
            format: format
        )
    }

    func makeChartDescriptor() -> AXChartDescriptor {
        AXChartDescriptor(
            title: title,
            summary: summary,
            xAxis: AXNumericDataAxisDescriptor(
                title: MisotoChartStrings.category,
                range: 0...Double(max(categories.count - 1, 1)),
                gridlinePositions: [],
                valueDescriptionProvider: { [categories] position in
                    Self.category(at: position, in: categories)
                }
            ),
            yAxis: AXNumericDataAxisDescriptor(
                title: series.count == 1 ? series[0].name : MisotoChartStrings.value,
                range: valueRange,
                gridlinePositions: [],
                valueDescriptionProvider: { [format] in format($0) }
            ),
            additionalAxes: [],
            series: series.map { series in
                AXDataSeriesDescriptor(
                    name: series.name,
                    isContinuous: series.isContinuous,
                    dataPoints: categories.indices.map { index in
                        let value = series.values.indices.contains(index) ? series.values[index] : nil
                        return AXDataPoint(
                            x: Double(index),
                            y: value.flatMap { $0.isFinite ? $0 : nil },
                            label: categories[index]
                        )
                    }
                )
            }
        )
    }

    /// SwiftUI keeps the descriptor it made and hands it back when the chart's data changes; without this
    /// VoiceOver would go on reading the first data it was given.
    func updateChartDescriptor(_ descriptor: AXChartDescriptor) {
        let fresh = makeChartDescriptor()
        descriptor.title = fresh.title
        descriptor.summary = fresh.summary
        descriptor.xAxis = fresh.xAxis
        descriptor.yAxis = fresh.yAxis
        descriptor.series = fresh.series
    }

    /// The category at a position on the numbered axis. VoiceOver asks about positions that are not numbers, so
    /// those are answered with nothing rather than converted.
    static func category(at position: Double, in categories: [String]) -> String {
        guard position.isFinite else { return "" }
        let index = Int(position.rounded())
        return categories.indices.contains(index) ? categories[index] : ""
    }

    /// From zero, or from below it when a value is negative, to the highest value; never a range of no width,
    /// which the graph cannot scale a tone over.
    var valueRange: ClosedRange<Double> {
        let measured = series.flatMap { $0.values.compactMap { $0 } }.filter(\.isFinite)
        let lower = min(measured.min() ?? 0, 0)
        let upper = measured.max() ?? 0
        return lower...(upper > lower ? upper : lower + 1)
    }

    /// "Highest Mar, 1,204. Lowest Jan, 310." of the first series, when it has two readings that differ.
    var summary: String? {
        guard let first = series.first, categories.count == first.values.count else { return nil }
        let measured = first.values.indices.compactMap { index in
            first.values[index].flatMap { $0.isFinite ? (index: index, value: $0) : nil }
        }
        guard let high = measured.max(by: { $0.value < $1.value }),
              let low = measured.min(by: { $0.value < $1.value }),
              high.value > low.value
        else { return nil }
        return MisotoChartStrings.extremes(
            highest: categories[high.index],
            highestValue: format(high.value),
            lowest: categories[low.index],
            lowestValue: format(low.value)
        )
    }
}

extension View {
    /// Makes a chart one accessibility element: named, read by its selected mark or its summary, explored with
    /// the audio graph, and stepped mark by mark with the adjustable action.
    func chartAccessibility(
        _ description: ChartDescription,
        reading: String?,
        count: Int,
        selection: @escaping () -> Int?,
        select: @escaping (Int?) -> Void
    ) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(description.title ?? MisotoChartStrings.chart)
            .accessibilityValue(reading ?? description.summary ?? "")
            .accessibilityChartDescriptor(description)
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    select(ChartSelectionRules.step(selection(), count: count, forward: true))
                case .decrement:
                    select(ChartSelectionRules.step(selection(), count: count, forward: false))
                @unknown default:
                    break
                }
            }
    }
}
