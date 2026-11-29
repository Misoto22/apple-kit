import MisotoCharts
import MisotoMotion
import MisotoTheme
import SwiftUI

/// Every chart of `MisotoCharts` with fixed sample data, one per case, so each can be looked at on its own and
/// snapshotted on its own.
public enum MisotoChartSample: String, CaseIterable, Identifiable, Sendable {
    case barValues
    case barGrouped
    case barStacked
    case barPercent
    case barHorizontal
    case barHorizontalStacked
    case barNegative
    case line
    case lineCurvature
    case lineStyles
    case area
    case areaStacked
    case sparkline
    case donut
    case pie
    case gauge
    case radialBars
    case radar
    case heatCalendar
    case heatMatrix
    case proportionStrip
    case range
    case combo
    case barHighlighted
    case lineTrend
    case share
    case hourColumns
    case hourDial
    case deviation
    case rangeBand
    case dumbbell
    case dotStrip
    case spanDay
    case spanDates
    case heatYear
    case heatYears
    case edgeEmpty
    case edgeSinglePoint
    case edgeRanges
    case edgeLongNames
    case accentRole
    case lineGaps
    case barEmphasis
    case hourDialPeak
    case heatOptions
    case heatStrip
    case dotStripLevels
    case shareQuiet
    case rangeBandKey
    case deviationPacked
    case quietOptions

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .barValues: "Bar · printed values"
        case .barGrouped: "Bar · grouped, gradient"
        case .barStacked: "Bar · stacked"
        case .barPercent: "Bar · percent, hatched"
        case .barHorizontal: "Bar · horizontal"
        case .barHorizontalStacked: "Bar · horizontal, stacked"
        case .barNegative: "Bar · above and below zero"
        case .line: "Line · multi-series"
        case .lineCurvature: "Line · curvature"
        case .lineStyles: "Line · stepped, dashed, glowing"
        case .area: "Area · gradient"
        case .areaStacked: "Area · stacked"
        case .sparkline: "Sparkline"
        case .donut: "Donut · centre figure"
        case .pie: "Pie"
        case .gauge: "Gauge · ring and semicircle"
        case .radialBars: "Radial bars"
        case .radar: "Radar"
        case .heatCalendar: "Heat grid · calendar"
        case .heatMatrix: "Heat grid · matrix"
        case .proportionStrip: "Proportion strip"
        case .range: "Range"
        case .combo: "Combo · bar and line"
        case .barHighlighted: "Bar · one column set apart"
        case .lineTrend: "Line · mean, extremes, month so far"
        case .share: "Share · count columns, share line"
        case .hourColumns: "Hour columns"
        case .hourDial: "Hour dial"
        case .deviation: "Deviation from the mean"
        case .rangeBand: "Range band · low, average, high"
        case .dumbbell: "Dumbbell"
        case .dotStrip: "Dot strip · median"
        case .spanDay: "Spans · day lanes"
        case .spanDates: "Spans · calendar"
        case .heatYear: "Heat grid · a year, today marked"
        case .heatYears: "Heat grid · three years, paged"
        case .edgeEmpty: "Edge · no data"
        case .edgeSinglePoint: "Edge · one point"
        case .edgeRanges: "Edge · tiny and huge values"
        case .edgeLongNames: "Edge · long names"
        case .accentRole: "Palette · accent on the emphasised mark"
        case .lineGaps: "Line · gaps, hidden axis, provisional key"
        case .barEmphasis: "Bar · emphasis sets, bare figures, packed axis"
        case .hourDialPeak: "Hour dial · peak marked, fills the width"
        case .heatOptions: "Heat calendar · centred, legend reading, opening year"
        case .heatStrip: "Heat matrix · labels in cells, peak ringed"
        case .dotStripLevels: "Dot strip · shade key, outlines, highlight by id"
        case .shareQuiet: "Share · quiet columns"
        case .rangeBandKey: "Range band · key, leading ticks, axis candidates"
        case .deviationPacked: "Deviation · every month labelled"
        case .quietOptions: "Sparkline in a row · radar without a legend"
        }
    }
}

/// One sample chart in a titled card. `alternate` swaps in a second set of data, to watch the marks move.
public struct MisotoChartCard: View {
    public let sample: MisotoChartSample
    public var alternate: Bool

    @Environment(\.misotoTheme) private var theme

    public init(_ sample: MisotoChartSample, alternate: Bool = false) {
        self.sample = sample
        self.alternate = alternate
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            Text(sample.title)
                .font(theme.typography.headline.font)
                .foregroundStyle(theme.colors.ink)
            chart
        }
        .padding(theme.spacing.md)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(theme.colors.surface, in: RoundedRectangle(cornerRadius: theme.radii.card, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: theme.radii.card, style: .continuous)
                .strokeBorder(theme.colors.hairline, lineWidth: theme.elevation.strokeWidth)
        )
    }

    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    private static let week = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    private static let quarters = ["Q1", "Q2", "Q3", "Q4"]

    /// The sample's values, or the same values the other way round.
    private func data(_ values: [Double]) -> [Double] {
        alternate ? values.reversed() : values
    }

    @ViewBuilder private var chart: some View {
        switch sample {
        case .barValues:
            MisotoBarChart(
                categories: Self.week,
                series: [ChartSeries("Steps", values: data([6.2, 8.1, 7.4, 9.8, 5.3, 11.6, 10.2]))],
                showsValues: true,
                format: Self.thousands,
                title: "Steps this week"
            )
        case .barGrouped:
            MisotoBarChart(
                categories: Array(Self.months.prefix(6)),
                series: [
                    ChartSeries("Income", values: data([42, 44, 41, 48, 52, 50])),
                    ChartSeries("Spending", values: data([31, 38, 29, 35, 44, 33])),
                ],
                fill: .gradient,
                title: "Income and spending"
            )
        case .barStacked:
            MisotoBarChart(
                categories: Self.week,
                series: [
                    ChartSeries("Walk", values: data([32, 41, 28, 45, 30, 62, 55])),
                    ChartSeries("Run", values: data([0, 24, 0, 31, 0, 40, 12])),
                    ChartSeries("Ride", values: data([18, 0, 22, 0, 15, 35, 48])),
                ],
                arrangement: .stacked,
                showsValues: true,
                title: "Active minutes"
            )
        case .barPercent:
            MisotoBarChart(
                categories: Self.quarters,
                series: [
                    ChartSeries("Rent", values: data([54, 54, 56, 56])),
                    ChartSeries("Food", values: data([22, 26, 21, 28])),
                    ChartSeries("Other", values: data([18, 12, 25, 16])),
                ],
                arrangement: .percent,
                fill: .hatched,
                height: 140,
                title: "Share of spending"
            )
        case .barHorizontal:
            MisotoBarChart(
                [
                    ChartDatum("Tokyo", data([48, 31, 22, 14, 9])[0]),
                    ChartDatum("Melbourne", data([48, 31, 22, 14, 9])[1]),
                    ChartDatum("Shanghai", data([48, 31, 22, 14, 9])[2]),
                    ChartDatum("Kyoto", data([48, 31, 22, 14, 9])[3]),
                    ChartDatum("Hobart", data([48, 31, 22, 14, 9])[4]),
                ],
                orientation: .horizontal,
                format: .unit("days"),
                title: "Days by city"
            )
        case .barHorizontalStacked:
            MisotoBarChart(
                categories: ["Weekdays", "Saturday", "Sunday"],
                series: [
                    ChartSeries("Walk", values: data([164, 62, 55])),
                    ChartSeries("Run", values: data([55, 40, 12])),
                    ChartSeries("Ride", values: data([55, 35, 48])),
                ],
                orientation: .horizontal,
                arrangement: .stacked,
                format: .unit("min"),
                title: "Active minutes by day"
            )
        case .barNegative:
            MisotoBarChart(
                categories: Array(Self.months.prefix(8)),
                series: [ChartSeries("Net", values: data([11, 6, -4, 13, -9, 8, 17, -2]))],
                showsValues: true,
                title: "Net cash flow"
            )
        case .line:
            MisotoLineChart(
                categories: Self.months,
                series: [
                    ChartSeries("2026", values: data([62, 64, 61, 66, 71, 69, 74, 78, 76, 81, 79, 84])),
                    ChartSeries("2025", values: data([58, 57, 60, 59, 63, 66, 65, 68, 71, 70, 73, 72])),
                ],
                includesZero: false,
                title: "Resting heart rate"
            )
        case .lineCurvature:
            // One series at three bends: straight, soft, and the fully rounded default.
            VStack(alignment: .leading, spacing: theme.spacing.md) {
                ForEach([0, 0.5, 1], id: \.self) { bend in
                    MisotoLineChart(
                        categories: Self.week,
                        series: [ChartSeries("Curvature \(bend.formatted())", values: data([12, 19, 14, 22, 16, 25, 21]))],
                        interpolation: .curved(bend),
                        showsPoints: true,
                        height: 100,
                        title: "Curvature \(bend.formatted())"
                    )
                }
            }
        case .lineStyles:
            VStack(alignment: .leading, spacing: theme.spacing.md) {
                MisotoLineChart(
                    categories: Self.week,
                    series: [ChartSeries("Plan", values: data([2, 2, 3, 3, 3, 5, 5]))],
                    interpolation: .stepped,
                    showsPoints: true,
                    height: 110,
                    title: "Stepped"
                )
                MisotoLineChart(
                    categories: Self.week,
                    series: [ChartSeries("Forecast", values: data([12, 14, 13, 17, 16, 19, 22]))],
                    interpolation: .linear,
                    stroke: .dashed,
                    height: 110,
                    title: "Dashed"
                )
                MisotoLineChart(
                    categories: Self.week,
                    series: [ChartSeries("Pace", values: data([5.4, 5.1, 5.6, 4.9, 5.2, 4.7, 4.8]))],
                    stroke: .glowing,
                    includesZero: false,
                    height: 110,
                    title: "Glowing"
                )
            }
        case .area:
            MisotoLineChart(
                categories: Self.months,
                series: [ChartSeries("Balance", values: data([12, 14, 13, 18, 21, 19, 24, 28, 26, 31, 29, 36]))],
                area: .gradient,
                format: Self.thousands,
                title: "Balance"
            )
        case .areaStacked:
            MisotoLineChart(
                categories: Self.months,
                series: [
                    ChartSeries("Savings", values: data([8, 9, 9, 10, 12, 12, 13, 15, 15, 16, 18, 19])),
                    ChartSeries("Shares", values: data([4, 5, 4, 6, 7, 6, 8, 9, 8, 10, 9, 12])),
                    ChartSeries("Cash", values: data([3, 2, 4, 3, 2, 4, 3, 5, 4, 3, 5, 4])),
                ],
                area: .solid,
                stacked: true,
                format: Self.thousands,
                title: "Net worth"
            )
        case .sparkline:
            VStack(spacing: theme.spacing.sm) {
                sparkRow("Steps", [6.2, 8.1, 7.4, 9.8, 5.3, 11.6, 10.2, 9.4, 12.1], format: Self.thousands, area: .gradient)
                sparkRow("Sleep", [7.1, 6.4, 6.9, 7.8, 6.2, 8.3, 7.6, 7.0, 6.6], format: .unit("h"), area: nil)
                sparkRow("Weight", [71.2, 71.0, 70.8, 70.9, 70.4, 70.1, 70.3, 69.8, 69.6], format: .unit("kg"), area: .hatched)
            }
        case .donut:
            MisotoDonutChart(
                [
                    ChartDatum("Rent", data([1850, 620, 410, 280, 190])[0]),
                    ChartDatum("Food", data([1850, 620, 410, 280, 190])[1]),
                    ChartDatum("Transport", data([1850, 620, 410, 280, 190])[2]),
                    ChartDatum("Health", data([1850, 620, 410, 280, 190])[3]),
                    ChartDatum("Other", data([1850, 620, 410, 280, 190])[4]),
                ],
                centerLabel: "This month",
                title: "Spending by category"
            )
        case .pie:
            MisotoDonutChart(
                [
                    ChartDatum("Walk", data([52, 28, 20])[0]),
                    ChartDatum("Run", data([52, 28, 20])[1]),
                    ChartDatum("Ride", data([52, 28, 20])[2]),
                ],
                ringRatio: 0,
                format: .unit("km"),
                diameter: 150,
                title: "Distance by activity"
            )
        case .gauge:
            HStack(alignment: .bottom, spacing: theme.spacing.md) {
                MisotoGauge(value: alternate ? 0.31 : 0.72, label: "Goal", diameter: 120, title: "Daily goal")
                MisotoGauge(
                    value: alternate ? 88 : 61,
                    in: 40...120,
                    shape: .semicircle,
                    label: "bpm",
                    format: .number,
                    diameter: 140,
                    title: "Heart rate"
                )
            }
        case .radialBars:
            MisotoRadialBarChart(
                [
                    ChartDatum("Move", data([82, 64, 45])[0]),
                    ChartDatum("Exercise", data([82, 64, 45])[1]),
                    ChartDatum("Stand", data([82, 64, 45])[2]),
                ],
                maximum: 100,
                centerLabel: "Today",
                format: ChartValueFormat { "\(Int($0.rounded()))%" },
                title: "Activity rings"
            )
        case .radar:
            MisotoRadarChart(
                axes: ["Sleep", "Steps", "Focus", "Mood", "Diet", "Calm"],
                series: [
                    ChartSeries("This week", values: data([7, 9, 6, 8, 5, 7])),
                    ChartSeries("Last week", values: data([6, 5, 8, 6, 7, 4])),
                ],
                maximum: 10,
                title: "Weekly balance"
            )
        case .heatCalendar:
            MisotoHeatGrid(
                days: Self.heatDays(alternate: alternate),
                startingOn: Self.sampleStart,
                calendar: Self.sampleCalendar,
                format: .unit("km"),
                title: "Distance by day"
            )
        case .heatMatrix:
            MisotoHeatGrid(
                rows: ["Mon", "Wed", "Fri", "Sun"],
                columns: ["6", "9", "12", "15", "18", "21"],
                values: Self.heatMatrix(alternate: alternate),
                title: "Activity by hour"
            )
        case .proportionStrip:
            MisotoProportionStrip(
                [
                    ChartDatum("Deep", data([94, 212, 131, 38])[0]),
                    ChartDatum("Core", data([94, 212, 131, 38])[1]),
                    ChartDatum("REM", data([94, 212, 131, 38])[2]),
                    ChartDatum("Awake", data([94, 212, 131, 38])[3]),
                ],
                format: .unit("min"),
                title: "Sleep stages"
            )
        case .range:
            MisotoRangeChart(
                zip(Self.week, zip(data([11, 12, 9, 13, 14, 12, 10]), data([19, 22, 17, 24, 26, 21, 18]))).map { day, ends in
                    ChartRange(day, low: ends.0, high: ends.1, marker: (ends.0 + ends.1) / 2 + 1)
                },
                format: ChartValueFormat { "\(Int($0.rounded()))°" },
                title: "Temperature range"
            )
        case .combo:
            MisotoComboChart(
                categories: Array(Self.months.prefix(8)),
                bars: [ChartSeries("Spending", values: data([31, 38, 29, 35, 44, 33, 40, 37]))],
                lines: [ChartSeries("Budget", values: data([36, 36, 36, 38, 38, 38, 40, 40]))],
                fill: .gradient,
                interpolation: .stepped,
                title: "Spending against budget"
            )
        case .barHighlighted:
            MisotoBarChart(
                categories: ["2019", "2020", "2021", "2022", "2023", "2024", "2025", "2026"],
                series: [ChartSeries("Flights", values: data([12, 2, 4, 9, 14, 22, 17, 11]))],
                showsValues: true,
                highlighted: alternate ? 0 : 7,
                height: 130,
                title: "Flights by year"
            )
        case .lineTrend:
            let plays = data([212, 188, 240, 265, 231, 298, 274, 310, 286, 342, 318, 141])
            MisotoLineChart(
                categories: Self.months,
                series: [ChartSeries("Plays", values: plays)],
                interpolation: .soft,
                showsExtremes: true,
                reference: .average(of: Array(plays.dropLast())),
                lastIsProvisional: true,
                height: 140,
                title: "Plays by month"
            )
        case .share:
            let plays = data([18, 42, 31, 12, 0, 26, 64, 58, 22, 9, 35, 47])
            let all: [Double] = [410, 520, 380, 455, 0, 610, 720, 540, 495, 380, 430, 505]
            MisotoShareChart(
                zip(Self.months, zip(plays, all)).map { ChartShare($0, count: $1.0, of: $1.1) },
                countTitle: "Plays",
                shareTitle: "Share of all listening",
                format: .unit("plays"),
                title: "An artist by month"
            )
        case .hourColumns:
            MisotoHourColumns(
                data([0, 0, 0, 0, 0, 0, 1, 3, 9, 4, 2, 2, 6, 5, 1, 0, 2, 4, 11, 7, 3, 1, 0, 0]),
                format: .unit("visits"),
                title: "Visits by hour"
            )
        case .hourDial:
            MisotoHourDial(
                Self.heartRate(alternate: alternate),
                centerValue: alternate ? "66" : "62",
                centerLabel: "bpm average",
                night: ChartHourSpan(from: 23, to: 7),
                nightLabel: "Asleep 23:00–07:00",
                format: .unit("bpm"),
                diameter: 220,
                title: "Heart rate through the day"
            )
        case .deviation:
            MisotoDeviationChart(
                categories: Self.months,
                values: data([6.1, 6.4, 7.0, 7.9, 8.6, 8.1, 7.4, 7.6, 8.3, 7.2, 6.3, 5.8]),
                format: Self.thousands,
                title: "Steps by month against the year's mean"
            )
        case .rangeBand:
            MisotoRangeBand(
                Self.restingHeartRate(alternate: alternate),
                format: .unit("bpm"),
                title: "Resting heart rate"
            )
        case .dumbbell:
            MisotoDumbbellChart(
                zip(["Sleep", "Deep sleep", "Time in bed", "Awake"], zip(data([6.4, 1.1, 7.6, 0.9]), data([7.2, 1.2, 7.9, 0.5]))).map {
                    ChartPair($0, from: $1.0, to: $1.1)
                },
                from: "Last month",
                to: "This month",
                format: .unit("h"),
                title: "Sleep, last month and this"
            )
        case .dotStrip:
            MisotoDotStrip(
                Self.flightTimes(alternate: alternate),
                highlighted: 4,
                format: ChartValueFormat { "\(Int($0) / 60) h \(Int($0) % 60) min" },
                title: "Flight times on this route"
            )
        case .spanDay:
            MisotoSpanChart(
                rows: Self.dayLanes(alternate: alternate),
                axis: .day,
                mark: 14.5,
                markLabel: "Now",
                total: .unit("h"),
                title: "Time at home by day"
            )
        case .spanDates:
            let axis = ChartSpanAxis.dates(from: Self.yearStart, through: Self.day(364), calendar: Self.sampleCalendar)
            MisotoSpanChart(
                rows: Self.trips(on: axis, alternate: alternate),
                axis: axis,
                mark: 332,
                markLabel: "Today",
                total: .unit("days"),
                title: "Trips this year"
            )
        case .heatYear:
            MisotoHeatGrid(
                days: Self.yearOfDays(count: 365, alternate: alternate),
                startingOn: Self.yearStart,
                calendar: Self.sampleCalendar,
                today: Self.day(332),
                format: .unit("km"),
                title: "Distance by day"
            )
        case .heatYears:
            MisotoHeatGrid(
                days: Self.yearOfDays(count: 1064, alternate: alternate),
                startingOn: Self.day(-731),
                calendar: Self.sampleCalendar,
                today: Self.day(332),
                format: .unit("plays"),
                title: "Plays by day"
            )
        case .edgeEmpty:
            VStack(alignment: .leading, spacing: theme.spacing.md) {
                MisotoBarChart(categories: [], series: [], height: 80, title: "Empty bars")
                MisotoRangeBand([ChartReading(gap: "Mon"), ChartReading(gap: "Tue")], height: 80, title: "Unmeasured band")
                MisotoSpanChart(rows: [], axis: .day, title: "Empty lanes")
                MisotoDotStrip([], title: "Empty strip")
            }
        case .edgeSinglePoint:
            VStack(alignment: .leading, spacing: theme.spacing.md) {
                MisotoLineChart([ChartDatum("Nov", 42)], height: 80, title: "One point")
                MisotoBarChart([ChartDatum("Nov", 42)], showsValues: true, height: 80, title: "One bar")
                MisotoRangeBand([ChartReading("Nov 29", low: 52, average: 58, high: 67)], format: .unit("bpm"), height: 80, title: "One reading")
                MisotoDotStrip([ChartDatum("QF 21", 545)], title: "One dot")
                MisotoSparkline([42], title: "One value")
            }
        case .edgeRanges:
            VStack(alignment: .leading, spacing: theme.spacing.md) {
                MisotoBarChart(
                    categories: Array(Self.week.prefix(5)),
                    series: [ChartSeries("Dose", values: data([0.002, 0.0035, 0.0012, 0.004, 0.0028]))],
                    showsValues: true,
                    height: 100,
                    title: "Tiny values"
                )
                MisotoLineChart(
                    categories: Array(Self.months.prefix(6)),
                    series: [ChartSeries("Views", values: data([1_240_000, 3_800_000, 2_950_000, 7_400_000, 12_600_000, 9_100_000]))],
                    area: .gradient,
                    showsExtremes: true,
                    format: .compact,
                    height: 110,
                    title: "Huge values"
                )
                MisotoLineChart(
                    categories: Array(Self.week.prefix(5)),
                    series: [ChartSeries("Weight", values: data([70.02, 70.04, 70.01, 70.05, 70.03]))],
                    includesZero: false,
                    format: .unit("kg", maximumFractionDigits: 2),
                    height: 100,
                    title: "A narrow range far from zero"
                )
            }
        case .edgeLongNames:
            VStack(alignment: .leading, spacing: theme.spacing.md) {
                MisotoBarChart(
                    categories: ["Groceries and household", "Transport and fuel", "Health insurance premiums", "Dining"],
                    series: [ChartSeries("Spend", values: data([620, 410, 280, 190]))],
                    showsValues: true,
                    height: 110,
                    title: "Long names on a column axis"
                )
                MisotoRangeChart(
                    [
                        ChartRange("Kingsford Smith International", low: 11, high: 24),
                        ChartRange("Haneda", low: 4, high: 13),
                        ChartRange("Melbourne Tullamarine Terminal 2", low: 8, high: 19),
                    ],
                    format: ChartValueFormat { "\(Int($0.rounded()))°" },
                    title: "Long names beside tracks"
                )
                MisotoSpanChart(
                    rows: [
                        ChartSpanRow("Shinjuku Gyoen National Garden", spans: [ChartSpan("09:10–11:40", start: 9.2, end: 11.7)]),
                        ChartSpanRow("Home", spans: [ChartSpan("00:00–08:30", start: 0, end: 8.5), ChartSpan("19:00–24:00", start: 19, end: 24)]),
                    ],
                    axis: .day,
                    total: .unit("h"),
                    title: "Long names beside lanes"
                )
            }
        case .accentRole:
            // One palette with an accent: every chart's emphasised mark takes it, and nothing else does.
            VStack(alignment: .leading, spacing: theme.spacing.md) {
                MisotoBarChart(
                    categories: ["2019", "2020", "2021", "2022", "2023", "2024", "2025", "2026"],
                    series: [ChartSeries("Flights", values: data([12, 2, 4, 9, 14, 22, 17, 11]))],
                    showsValues: true,
                    highlighted: alternate ? 2 : 5,
                    height: 100,
                    title: "Flights by year"
                )
                MisotoDotStrip(
                    Self.flightTimes(alternate: alternate),
                    highlighted: 4,
                    format: ChartValueFormat { "\(Int($0) / 60) h \(Int($0) % 60) min" },
                    title: "Flight times on this route"
                )
                MisotoShareChart(
                    Self.shares(alternate: alternate),
                    countTitle: "Plays",
                    shareTitle: "Share of all listening",
                    columns: .quiet,
                    format: .unit("plays"),
                    height: 110,
                    title: "An artist by month"
                )
                MisotoSpanChart(
                    rows: Array(Self.dayLanes(alternate: alternate).prefix(3)),
                    axis: .day,
                    mark: 14.5,
                    markLabel: "Now",
                    total: .unit("h"),
                    title: "Time at home by day"
                )
                MisotoHeatGrid(
                    days: Array(Self.heatDays(alternate: alternate).prefix(35)),
                    startingOn: Self.sampleStart,
                    calendar: Self.sampleCalendar,
                    today: Self.sampleStart.addingTimeInterval(30 * 86_400),
                    centersShortSpan: true,
                    countsFromZero: true,
                    format: .unit("km"),
                    title: "Distance by day"
                )
            }
            .chartPalette(Self.accented(theme))
        case .lineGaps:
            VStack(alignment: .leading, spacing: theme.spacing.md) {
                // Hours nobody measured break the line; one reading alone between two gaps is a point.
                MisotoLineChart(
                    categories: (0..<24).map { $0 < 10 ? "0\($0)" : "\($0)" },
                    series: [ChartSeries("Heart rate", readings: Self.gappedHeartRate(alternate: alternate))],
                    interpolation: .soft,
                    includesZero: false,
                    showsExtremes: true,
                    valueAxis: .hidden,
                    axisCandidates: [0, 6, 12, 18, 23],
                    format: .unit("bpm"),
                    height: 110,
                    title: "Heart rate by hour"
                )
                // A rolling year: the axis hidden, the extremes and the mean its scale, the running month keyed.
                let plays = data([212, 188, 240, 265, 231, 298, 274, 310, 286, 342, 318, 141])
                MisotoLineChart(
                    categories: Self.months,
                    series: [ChartSeries("Plays", values: plays)],
                    interpolation: .soft,
                    area: .gradient,
                    showsExtremes: true,
                    reference: .average(of: Array(plays.dropLast())),
                    lastIsProvisional: true,
                    provisionalLabel: "Dec so far",
                    valueAxis: .hidden,
                    axisCandidates: [0, 3, 6, 9],
                    height: 120,
                    title: "Plays by month"
                )
            }
        case .barEmphasis:
            VStack(alignment: .leading, spacing: theme.spacing.md) {
                // The busiest day in full ink, the weekend a step further back; bare figures on the columns.
                MisotoBarChart(
                    categories: ["M", "T", "W", "T", "F", "S", "S"],
                    series: [ChartSeries("Visits", values: data([12, 18, 9, 22, 15, 6, 4]))],
                    showsValues: true,
                    emphasis: ChartEmphasis(highlighted: [alternate ? 2 : 3], receded: [5, 6]),
                    format: .unit("visits"),
                    valueFormat: .number,
                    calloutLabels: ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"],
                    axisLabels: .packed,
                    maximumBarWidth: 18,
                    height: 100,
                    title: "Visits by weekday"
                )
                MisotoBarChart(
                    categories: (1...12).map(String.init),
                    series: [ChartSeries("Flights", values: data([3, 1, 4, 2, 6, 5, 9, 14, 7, 4, 2, 5]))],
                    showsValues: true,
                    highlighted: alternate ? 4 : 7,
                    format: .unit("flights"),
                    valueFormat: .number,
                    calloutLabels: Self.monthNames,
                    axisLabels: .packed,
                    maximumBarWidth: 14,
                    height: 100,
                    title: "Flights by month"
                )
                MisotoBarChart(
                    [
                        ChartDatum("Tokyo", data([48, 31, 22, 14, 9])[0]),
                        ChartDatum("Melbourne", data([48, 31, 22, 14, 9])[1]),
                        ChartDatum("Shanghai", data([48, 31, 22, 14, 9])[2]),
                        ChartDatum("Kyoto", data([48, 31, 22, 14, 9])[3]),
                        ChartDatum("Hobart", data([48, 31, 22, 14, 9])[4]),
                    ],
                    orientation: .horizontal,
                    emphasis: ChartEmphasis(highlighted: [alternate ? 4 : 0], receded: [alternate ? 0 : 3, alternate ? 1 : 4]),
                    format: .unit("days"),
                    title: "Days by city"
                )
            }
        case .hourDialPeak:
            MisotoHourDial(
                Self.heartRate(alternate: alternate),
                centerValue: alternate ? "66" : "62",
                centerLabel: "bpm average",
                night: ChartHourSpan(from: 23, to: 7),
                nightLabel: "Asleep 23:00–07:00",
                marksPeak: true,
                showsLowest: false,
                format: .unit("bpm"),
                diameter: nil,
                title: "Heart rate through the day"
            )
        case .heatOptions:
            VStack(alignment: .leading, spacing: theme.spacing.md) {
                // Five weeks: centred in the card with larger squares, the legend under it from an empty 0.
                MisotoHeatGrid(
                    days: Array(Self.heatDays(alternate: alternate).prefix(35)),
                    startingOn: Self.sampleStart,
                    calendar: Self.sampleCalendar,
                    today: Self.sampleStart.addingTimeInterval(30 * 86_400),
                    centersShortSpan: true,
                    countsFromZero: true,
                    format: .unit("plays"),
                    title: "Plays this month"
                )
                // A rolling window across New Year: January prints its year, and the selected day reads in the
                // legend's place with no line reserved above the grid.
                MisotoHeatGrid(
                    days: Self.yearOfDays(count: 300, alternate: alternate),
                    startingOn: Self.day(-120),
                    calendar: Self.sampleCalendar,
                    today: Self.day(170),
                    reading: .legend,
                    countsFromZero: true,
                    format: .unit("km"),
                    title: "Distance by day",
                    selection: .constant(150)
                )
                // Three years, opened on a named one.
                MisotoHeatGrid(
                    days: Self.yearOfDays(count: 1064, alternate: alternate),
                    startingOn: Self.day(-731),
                    calendar: Self.sampleCalendar,
                    today: Self.day(332),
                    opening: .year(2025),
                    reading: .legend,
                    format: .unit("plays"),
                    title: "Plays by day"
                )
            }
        case .heatStrip:
            VStack(alignment: .leading, spacing: theme.spacing.md) {
                // Twelve months as one row of cells, each carrying its initial; the callout says the month whole.
                MisotoHeatGrid(
                    rows: [""],
                    columns: Self.monthNames,
                    values: [data([3, 1, 4, 2, 6, 5, 9, 14, 7, 4, 0, 5]).map { Optional($0) }],
                    cellLabels: [Self.monthNames.map { String($0.prefix(1)) }],
                    marksPeak: true,
                    format: .unit("flights"),
                    title: "Flights by month, every year pooled"
                )
                MisotoHeatGrid(
                    rows: ["Mon", "Wed", "Fri", "Sun"],
                    columns: ["6", "9", "12", "15", "18", "21"],
                    values: Self.heatMatrix(alternate: alternate),
                    marksPeak: true,
                    title: "Activity by hour"
                )
            }
        case .dotStripLevels:
            // Titles by release year, shaded by rating: the key names the ramp's ends, the palest dot keeps an
            // edge, and the title the page is about is picked by its own id.
            let shades = Self.ratingShades(theme)
            MisotoDotStrip(
                Self.ratedTitles(shades: shades, alternate: alternate),
                ticks: [ChartTick(1990, "1990"), ChartTick(2000, "2000"), ChartTick(2010, "2010"), ChartTick(2020, "2020")],
                highlightedID: "title-7",
                legend: ChartShadeKey(low: "★", high: "★★★★★", colors: shades),
                outlinesDots: true,
                format: ChartValueFormat { String(Int($0.rounded())) },
                title: "Titles by release year"
            )
        case .shareQuiet:
            MisotoShareChart(
                Self.shares(alternate: alternate),
                countTitle: "Plays",
                shareTitle: "Share of all listening",
                columns: .quiet,
                format: .unit("plays"),
                title: "An artist by month"
            )
        case .rangeBandKey:
            MisotoRangeBand(
                Self.restingHeartRate(alternate: alternate),
                bandName: "Lowest to highest",
                averageName: "Daily average",
                valueAxis: .leading,
                axisCandidates: [0, 7, 13],
                format: .unit("bpm"),
                title: "Resting heart rate"
            )
        case .deviationPacked:
            MisotoDeviationChart(
                categories: (1...12).map(String.init),
                values: data([6.1, 6.4, 7.0, 7.9, 8.6, 8.1, 7.4, 7.6, 8.3, 7.2, 6.3, 5.8]),
                calloutLabels: Self.monthNames,
                axisLabels: .packed,
                format: Self.thousands,
                title: "Steps by month against the year's mean"
            )
        case .quietOptions:
            VStack(alignment: .leading, spacing: theme.spacing.md) {
                // In a row that is itself a button: a shape with no rings, a floor of zero, and no touches.
                VStack(spacing: theme.spacing.sm) {
                    quietSparkRow("Radiohead", [12, 18, 9, 22, 30, 26, 41, 38, 44], figure: "421")
                    quietSparkRow("Nils Frahm", [40, 36, 31, 33, 24, 20, 16, 11, 9], figure: "281")
                    quietSparkRow("Bonobo", [4, 9, 5, 12, 7, 15, 11, 19, 14], figure: "117")
                }
                MisotoRadarChart(
                    axes: ["Wood", "Fire", "Earth", "Metal", "Water"],
                    series: [
                        ChartSeries("Visible", values: data([2, 1, 3, 1, 1])),
                        ChartSeries("Including hidden", values: data([3, 2, 4, 2, 3])),
                    ],
                    maximum: 4,
                    showsLegend: false,
                    diameter: 200,
                    title: "Five elements"
                )
            }
        }
    }

    private func quietSparkRow(_ name: String, _ values: [Double], figure: String) -> some View {
        HStack(spacing: theme.spacing.md) {
            Text(name)
                .font(theme.typography.callout.font)
                .foregroundStyle(theme.colors.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            MisotoSparkline(
                data(values),
                interpolation: .linear,
                showsValue: false,
                showsExtremes: false,
                includesZero: true,
                isInteractive: false,
                title: name
            )
            .frame(width: 64)
            Text(figure)
                .font(theme.typography.callout.font.monospacedDigit())
                .foregroundStyle(theme.colors.secondaryInk)
        }
    }

    private func sparkRow(_ name: String, _ values: [Double], format: ChartValueFormat, area: ChartFill?) -> some View {
        HStack(spacing: theme.spacing.md) {
            Text(name)
                .font(theme.typography.callout.font)
                .foregroundStyle(theme.colors.ink)
                .frame(width: 64, alignment: .leading)
            MisotoSparkline(data(values), area: area, format: format, title: name)
        }
    }

    // MARK: - Fixed sample data

    private static let thousands = ChartValueFormat { "\($0.formatted(.number.precision(.fractionLength(0...1))))k" }

    private static let monthNames = [
        "January", "February", "March", "April", "May", "June",
        "July", "August", "September", "October", "November", "December",
    ]

    /// The theme's own palette with its error hue as the accent: the one emphasised mark of each chart.
    private static func accented(_ theme: Theme) -> ChartPalette {
        var palette = ChartPalette.themed(theme)
        palette.accent = theme.colors.error
        palette.accentText = theme.colors.error
        return palette
    }

    private static func shares(alternate: Bool) -> [ChartShare] {
        let plays: [Double] = [18, 42, 31, 12, 0, 26, 64, 58, 22, 9, 35, 47]
        let all: [Double] = [410, 520, 380, 455, 0, 610, 720, 540, 495, 380, 430, 505]
        return zip(months, zip(alternate ? plays.reversed() : plays, all)).map { ChartShare($0, count: $1.0, of: $1.1) }
    }

    /// A day's heart rate with the hours the watch was off: two runs, and one reading alone between two gaps.
    private static func gappedHeartRate(alternate: Bool) -> [Double?] {
        let day: [Double?] = [52, 50, 49, nil, nil, 50, 55, 63, 71, 74, 70, nil, 72, nil, 66, 69, 78, 96, 112, 84, 70, 64, 58, 54]
        return alternate ? day.map { $0.map { $0 + 4 } } : day
    }

    /// Five steps of the theme's ink, one star first.
    private static func ratingShades(_ theme: Theme) -> [Color] {
        [0.1, 0.28, 0.46, 0.7, 1].map { theme.colors.ink.opacity($0) }
    }

    /// Twenty-four titles by release year, each shaded by its rating and keyed by its own id.
    private static func ratedTitles(shades: [Color], alternate: Bool) -> [ChartDatum] {
        let years: [Double] = [1988, 1994, 1995, 1999, 1999, 2001, 2003, 2004, 2004, 2006, 2007, 2007, 2010, 2011, 2013, 2014, 2014, 2016, 2017, 2019, 2019, 2021, 2022, 2024]
        return years.indices.map { index in
            let stars = (index * 7 + (alternate ? 3 : 1)) % 5
            return ChartDatum("Title \(index + 1)", years[index], color: shades[stars], id: "title-\(index)")
        }
    }

    private static var sampleCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        calendar.locale = Locale(identifier: "en_US")
        calendar.firstWeekday = 2
        return calendar
    }

    /// 1 September 2026, UTC.
    private static let sampleStart = Date(timeIntervalSince1970: 1_788_220_800)

    /// Thirteen weeks of days from a fixed sequence, so every render shades the same cells.
    private static func heatDays(alternate: Bool) -> [Double?] {
        (0..<91).map { index in
            // A fixed scramble with no weekly period, so the grid is not striped.
            let wave = (index * index * (alternate ? 5 : 3) + index * 7) % 17
            return wave < 2 ? nil : wave < 6 ? 0 : Double(wave - 5) / 2
        }
    }

    /// 1 January 2026, UTC, and the days counted from it.
    private static let yearStart = Date(timeIntervalSince1970: 1_767_225_600)

    private static func day(_ offset: Int) -> Date {
        yearStart.addingTimeInterval(Double(offset) * 86_400)
    }

    /// Days from a fixed sequence with a few exceptional ones, so a linear scale would wash the rest out.
    private static func yearOfDays(count: Int, alternate: Bool) -> [Double?] {
        (0..<count).map { index in
            let wave = (index * index * (alternate ? 5 : 3) + index * 11) % 23
            if index % 97 == 40 { return 48 }
            return wave < 7 ? 0 : Double(wave - 6)
        }
    }

    private static func heartRate(alternate: Bool) -> [Double?] {
        let day: [Double?] = [52, 50, 49, 48, 48, 50, 55, 63, 71, 74, 70, 68, 72, 69, 66, nil, 78, 96, 112, 84, 70, 64, 58, 54]
        return alternate ? day.map { $0.map { $0 + 4 } } : day
    }

    private static func restingHeartRate(alternate: Bool) -> [ChartReading] {
        let lows: [Double] = [51, 52, 50, 49, 0, 0, 53, 54, 52, 50, 51, 49, 48, 50]
        let spreads: [Double] = [9, 12, 8, 14, 0, 0, 11, 16, 10, 9, 13, 8, 10, 12]
        return lows.indices.map { index in
            let label = "Nov \(index + 10)"
            guard lows[index] > 0 else { return ChartReading(gap: label) }
            let low = lows[index] + (alternate ? 3 : 0)
            return ChartReading(label, low: low, average: low + spreads[index] * 0.4, high: low + spreads[index])
        }
    }

    /// Minutes in the air for twenty-six flights on one route, bunched with two long outliers.
    private static func flightTimes(alternate: Bool) -> [ChartDatum] {
        let minutes: [Double] = [545, 552, 538, 561, 549, 547, 570, 556, 543, 551, 548, 566, 559, 541, 553, 550, 546, 612, 557, 544, 563, 549, 552, 640, 547, 555]
        return minutes.indices.map { ChartDatum("QF \(21 + $0 % 3)", minutes[$0] + (alternate ? Double($0 % 5) * 3 : 0)) }
    }

    private static func dayLanes(alternate: Bool) -> [ChartSpanRow] {
        let shift = alternate ? 1.0 : 0.0
        return [
            ChartSpanRow("Mon 23", spans: [
                ChartSpan("Home · 00:00–07:40", start: -2, end: 7.67),
                ChartSpan("Commute · 07:40–08:20", start: 7.67, end: 8.33, isQuiet: true),
                ChartSpan("Home · 18:30–24:00", start: 18.5 + shift, end: 26),
            ]),
            ChartSpanRow("Tue 24", spans: [
                ChartSpan("Home · 00:00–08:10", start: 0, end: 8.17),
                ChartSpan("Home · 12:20–12:30", start: 12.33, end: 12.5),
                ChartSpan("Home · 19:45–24:00", start: 19.75 + shift, end: 24),
            ]),
            ChartSpanRow("Wed 25", spans: [ChartSpan("Home · 00:00–24:00", start: 0, end: 24)]),
            ChartSpanRow("Thu 26", spans: [
                ChartSpan("Home · 00:00–06:50", start: 0, end: 6.83),
                ChartSpan("Home · 21:15–24:00", start: 21.25 - shift, end: 24),
            ]),
            ChartSpanRow("Fri 27", spans: []),
        ]
    }

    private static func trips(on axis: ChartSpanAxis, alternate: Bool) -> [ChartSpanRow] {
        func trip(_ label: String, _ from: Int, _ through: Int) -> [ChartSpan] {
            [axis.span(label, from: day(from), through: day(through + (alternate ? 4 : 0)))].compactMap { $0 }
        }
        return [
            ChartSpanRow("Tokyo", spans: trip("Tokyo · 27 Dec – 8 Jan", -5, 7) + trip("Tokyo · 3 – 16 Oct", 275, 288)),
            ChartSpanRow("Hobart", spans: trip("Hobart · 14 – 22 Feb", 44, 52)),
            ChartSpanRow("Shanghai", spans: trip("Shanghai · 2 – 30 May", 121, 149)),
            ChartSpanRow("Kyoto", spans: trip("Kyoto · 20 – 27 Nov", 323, 330)),
        ]
    }

    private static func heatMatrix(alternate: Bool) -> [[Double?]] {
        (0..<4).map { row in
            (0..<6).map { column in
                let value = (row * 5 + column * (alternate ? 4 : 3) + row * column) % 9
                return value == 0 ? nil : Double(value)
            }
        }
    }
}

/// Every sample chart, one card under another: the chart half of the gallery.
public struct MisotoChartShowcase: View {
    public var alternate: Bool

    @Environment(\.misotoTheme) private var theme

    public init(alternate: Bool = false) {
        self.alternate = alternate
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: theme.spacing.md) {
            ForEach(MisotoChartSample.allCases) { sample in
                MisotoChartCard(sample, alternate: alternate)
            }
        }
    }
}
