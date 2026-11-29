import Accessibility
import SwiftUI
import Synchronization

/// Localized strings bundled inside `MisotoCharts`: what VoiceOver calls an unnamed chart, its axes and its
/// extremes, and the few words a chart prints itself ("Average", "Today", "No reading").
///
/// Each string has two forms. The property (`average`) resolves in the process's localization, as every
/// `Bundle` lookup does. The function (`average(_:)`) resolves in the `Locale` it is handed, which the charts
/// take from the SwiftUI environment: an app that switches language in place sets `\.locale` on its root and
/// every chart below re-reads its words, with no relaunch.
public enum MisotoChartStrings {
    public static var resourceBundle: Bundle { .module }

    // MARK: - In the process's localization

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

    // MARK: - In a given locale

    public static func chart(_ locale: Locale) -> String { resolve("chart", "Chart", locale) }
    public static func category(_ locale: Locale) -> String { resolve("chart_category", "Category", locale) }
    public static func value(_ locale: Locale) -> String { resolve("chart_value", "Value", locale) }
    public static func noData(_ locale: Locale) -> String { resolve("chart_no_data", "No data", locale) }
    public static func noReading(_ locale: Locale) -> String { resolve("chart_no_reading", "No reading", locale) }
    public static func average(_ locale: Locale) -> String { resolve("chart_average", "Average", locale) }
    public static func median(_ locale: Locale) -> String { resolve("chart_median", "Median", locale) }
    public static func today(_ locale: Locale) -> String { resolve("chart_today", "Today", locale) }
    public static func previous(_ locale: Locale) -> String { resolve("chart_previous", "Previous", locale) }
    public static func next(_ locale: Locale) -> String { resolve("chart_next", "Next", locale) }

    /// "Highest 14:00, 112 bpm. Lowest 04:00, 48 bpm."
    public static func extremes(
        highest: String,
        highestValue: String,
        lowest: String,
        lowestValue: String,
        locale: Locale
    ) -> String {
        String(
            format: resolve("chart_extremes", "Highest %1$@, %2$@. Lowest %3$@, %4$@.", locale),
            locale: locale,
            highest, highestValue, lowest, lowestValue
        )
    }

    /// "Highest 14:00, 112 bpm.": the upper extreme alone, for a chart whose low end says nothing.
    public static func highest(_ name: String, value: String, locale: Locale) -> String {
        String(format: resolve("chart_highest", "Highest %1$@, %2$@.", locale), locale: locale, name, value)
    }

    /// "Peak 18:00": the one emphasised mark, named.
    public static func peak(_ name: String, locale: Locale) -> String {
        String(format: resolve("chart_peak", "Peak %@", locale), locale: locale, name)
    }

    // MARK: - Resolution

    /// The catalog's language for `locale`, as the bundle states it ("zh-Hans" for `zh_CN`); nil when the bundle
    /// carries no compiled localizations (a plain `swift build` copies the catalog uncompiled).
    public static func language(for locale: Locale) -> String? {
        let identifier = locale.identifier(.bcp47)
        if let known = languages.withLock({ $0[identifier] }) { return known.isEmpty ? nil : known }
        let available = Bundle.module.localizations.filter { $0 != "Base" }
        let match = Bundle.preferredLocalizations(from: available, forPreferences: [identifier]).first { language in
            Bundle.module.url(forResource: language, withExtension: "lproj") != nil
        }
        languages.withLock { $0[identifier] = match ?? "" }
        return match
    }

    private static let languages = Mutex<[String: String]>([:])

    /// `key` in the catalog's language for `locale`, or `english` when the bundle has no table for it.
    static func resolve(_ key: String, _ english: String, _ locale: Locale) -> String {
        guard let language = language(for: locale),
              let url = Bundle.module.url(forResource: language, withExtension: "lproj"),
              let bundle = Bundle(url: url)
        else { return english }
        return bundle.localizedString(forKey: key, value: english, table: nil)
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
    /// The language the descriptor's own words are in: the environment's, set by `chartAccessibility`.
    var locale: Locale = .current

    /// - Parameter series: A series with no name is called "Value" in the descriptor's language.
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
            series: [Series(name: title ?? "", values: values, isContinuous: continuous)],
            format: format
        )
    }

    func makeChartDescriptor() -> AXChartDescriptor {
        AXChartDescriptor(
            title: title,
            summary: summary,
            xAxis: AXNumericDataAxisDescriptor(
                title: MisotoChartStrings.category(locale),
                range: 0...Double(max(categories.count - 1, 1)),
                gridlinePositions: [],
                valueDescriptionProvider: { [categories] position in
                    Self.category(at: position, in: categories)
                }
            ),
            yAxis: AXNumericDataAxisDescriptor(
                title: series.count == 1 ? name(series[0]) : MisotoChartStrings.value(locale),
                range: valueRange,
                gridlinePositions: [],
                valueDescriptionProvider: { [format] in format($0) }
            ),
            additionalAxes: [],
            series: series.map { series in
                AXDataSeriesDescriptor(
                    name: name(series),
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

    private func name(_ series: Series) -> String {
        series.name.isEmpty ? MisotoChartStrings.value(locale) : series.name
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
            lowestValue: format(low.value),
            locale: locale
        )
    }
}

extension View {
    /// Makes a chart one accessibility element: named, read by its selected mark or its summary, explored with
    /// the audio graph, and stepped mark by mark with the adjustable action. Its own words ("Chart", "Highest …")
    /// are in the environment's locale.
    func chartAccessibility(
        _ description: ChartDescription,
        reading: String?,
        count: Int,
        selection: @escaping () -> Int?,
        select: @escaping (Int?) -> Void
    ) -> some View {
        modifier(ChartAccessibilityModifier(description: description, reading: reading, count: count, selection: selection, select: select))
    }
}

private struct ChartAccessibilityModifier: ViewModifier {
    let description: ChartDescription
    let reading: String?
    let count: Int
    let selection: () -> Int?
    let select: (Int?) -> Void

    @Environment(\.locale) private var locale

    func body(content: Content) -> some View {
        var description = description
        description.locale = locale
        return content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(description.title ?? MisotoChartStrings.chart(locale))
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
