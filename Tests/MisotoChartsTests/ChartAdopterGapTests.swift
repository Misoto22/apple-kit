import CoreGraphics
import Foundation
import MisotoTesting
import MisotoTheme
import SwiftUI
import Testing
@testable import MisotoCharts

// The rules behind the options the first adopter needed (Decision 0009). Geometry and choice are pure and tested
// here; the looks are in the snapshot samples.

struct ChartSelectionFeedbackTests {
    @Test func aTapTicksByDefaultAndIsSilentWhenTheAppSaysSo() {
        #expect(ChartSelectionFeedback.selection.sensory == .selection)
        #expect(ChartSelectionFeedback.none.sensory == nil)
        #expect(EnvironmentValues().chartSelectionFeedback == .selection)
        var silent = EnvironmentValues()
        silent.chartSelectionFeedback = .none
        #expect(silent.chartSelectionFeedback.sensory == nil)
    }
}

struct ChartPaletteAccentTests {
    @Test @MainActor func withoutAnAccentEveryMarkKeepsTheInkItHad() {
        let ink = ChartInk(theme: .system, palette: ChartPalette(series: [.red]))
        #expect(ChartPalette(series: [.red]).accent == nil)
        #expect(ChartPalette.themed(.system).accent == nil)
        #expect(ink.accent(.green) == .green)
        #expect(ink.accentText(.blue) == .blue)
    }

    @Test @MainActor func anAccentColoursTheMarkAndItsFigureUnlessTheTextHasItsOwn() {
        let plain = ChartInk(theme: .system, palette: ChartPalette(series: [.red], accent: .orange))
        #expect(plain.accent(.green) == .orange)
        #expect(plain.accentText(.blue) == .orange)
        let tuned = ChartInk(theme: .system, palette: ChartPalette(series: [.red], accent: .orange, accentText: .brown))
        #expect(tuned.accent(.green) == .orange)
        #expect(tuned.accentText(.blue) == .brown)
    }
}

struct ChartGapTests {
    @Test func aSeriesOfReadingsKeepsItsGapsAndKnowsWhichAreMeasured() {
        let series = ChartSeries("Heart rate", readings: [52, nil, 49, nil])
        #expect(series.values.count == 4)
        #expect(series.values[0] == 52)
        #expect(series.values[1].isNaN)
        #expect(series.measured == [true, false, true, false])
        #expect(ChartSeries("Steps", values: [1, 2]).measured == [true, true])
    }

    @Test func aGapTakesNoPartInTheScaleAndBreaksTheLineIntoRuns() {
        let series = ChartSeries("Heart rate", readings: [52, nil, nil, 70, 68, nil, 61])
        let scale = ChartScale.nice(series.values, includesZero: false)
        #expect(scale.lower <= 52 && scale.upper >= 70 && scale.lower > 0)
        #expect(RangeBandLayout.runs(series.measured) == [0..<1, 3..<5, 6..<7])
    }

    @Test func theCalloutSaysAGapIsNoReading() {
        let english = Locale(identifier: "en")
        let series = [ChartSeries("Heart rate", readings: [52, nil])]
        let noReading = MisotoChartStrings.noReading(english)
        #expect(calloutLine(category: "03", series: series, index: 0, format: .number, locale: english) == "03 · 52")
        #expect(calloutLine(category: "04", series: series, index: 1, format: .number, locale: english) == "04 · \(noReading)")
        let two = series + [ChartSeries("Steps", values: [9, 8])]
        #expect(calloutLine(category: "04", series: two, index: 1, format: .number, locale: english) == "04 · Heart rate \(noReading) · Steps 8")
    }
}

struct ChartEmphasisTests {
    @Test func nothingEmphasisedIsWholeInk() {
        let none = ChartEmphasis()
        #expect(none.isEmpty)
        #expect((0..<4).allSatisfy { none.tone($0) == 1 })
    }

    @Test func aHighlightedSetKeepsItsInkAndTheRestStandAStepBack() {
        let emphasis = ChartEmphasis(highlighted: [1, 3])
        #expect(emphasis.tone(1) == 1)
        #expect(emphasis.tone(3) == 1)
        #expect(emphasis.tone(0) == ChartMetrics.secondTone)
    }

    @Test func aRecededSetStandsAStepFurtherBackThanTheRest() {
        let weekend = ChartEmphasis(receded: [5, 6])
        #expect(weekend.tone(0) == 1)
        #expect(weekend.tone(5) == ChartMetrics.secondTone)
        let both = ChartEmphasis(highlighted: [3], receded: [5, 6])
        #expect(both.tone(3) == 1)
        #expect(both.tone(0) == ChartMetrics.secondTone)
        #expect(both.tone(6) == ChartMetrics.thirdTone)
        #expect(both.tone(6) < both.tone(0))
    }

    @Test func aColumnIsNeverWiderThanItsCap() {
        #expect(BarLayout.barWidth(band: 100, groups: 1) == BarLayout.maximumBarWidth)
        #expect(BarLayout.barWidth(band: 100, groups: 1, maximum: 14) == 14)
        // A band too narrow for the cap is unaffected by it.
        #expect(BarLayout.barWidth(band: 10, groups: 1, maximum: 14) == BarLayout.barWidth(band: 10, groups: 1))
        let rect = CGRect(x: 0, y: 0, width: 700, height: 100)
        let scale = ChartScale.nice([3, 5])
        let capped = BarLayout.vertical(values: [[3, 5]], arrangement: .grouped, scale: scale, in: rect, maximumBarWidth: 18)
        #expect(capped.allSatisfy { $0.rect.width == 18 })
        // Still centred in its band.
        #expect(capped[0].rect.midX == 175)
    }
}

struct ChartAxisDensityTests {
    private let centres: [CGFloat] = (0..<12).map { (CGFloat($0) + 0.5) * 22.5 }
    private let widths = [CGFloat](repeating: 12, count: 12)

    @Test func spacedLabelsThinTwelveMonthsToAnEvenStride() {
        let placed = AxisLabelPlacement.place(centres: centres, widths: widths, width: 270)
        #expect(placed.count < 12)
        #expect(placed.first?.slot == 0 && placed.last?.slot == 11)
    }

    @Test func packedLabelsPrintEveryOneThatPhysicallyFits() {
        let placed = AxisLabelPlacement.place(centres: centres, widths: widths, width: 270, minimumSpacing: 0, gap: AxisLabelPlacement.gap / 2)
        #expect(placed.map(\.slot) == Array(0..<12))
        // Labels too wide to stand side by side are still thinned, packed or not.
        let wide = [CGFloat](repeating: 30, count: 12)
        let thinned = AxisLabelPlacement.place(centres: centres, widths: wide, width: 270, minimumSpacing: 0, gap: AxisLabelPlacement.gap / 2)
        #expect(thinned.count < 12)
        #expect(thinned.first?.slot == 0 && thinned.last?.slot == 11)
    }
}

struct HourDialPeakTests {
    @Test func theExtremesAreTheHighestAndLowestMeasuredHours() {
        let day: [Double?] = [52, nil, 48, 112, 70]
        let extremes = MisotoHourDial.extremes(day)
        #expect(extremes?.high == 3)
        #expect(extremes?.low == 2)
    }

    @Test func aFlatOrUnmeasuredDayHasNoPeak() {
        #expect(MisotoHourDial.extremes([60, 60, 60]) == nil)
        #expect(MisotoHourDial.extremes([nil, nil]) == nil)
        #expect(MisotoHourDial.extremes([]) == nil)
    }

    @Test func thePeakAndTheHighestAloneAreNamedWithTheirArguments() {
        let english = Locale(identifier: "en")
        #expect(MisotoChartStrings.peak("18:00", locale: english).contains("18:00"))
        let highest = MisotoChartStrings.highest("14:00", value: "112 bpm", locale: english)
        #expect(highest.contains("14:00") && highest.contains("112 bpm"))
        #expect(!highest.contains("%"))
    }
}

struct DayHeatOptionTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        calendar.locale = Locale(identifier: "en_US")
        calendar.firstWeekday = 2
        return calendar
    }

    private static func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? .distantPast
    }

    private static func plan(_ year: Int, _ month: Int, _ day: Int, count: Int) -> DayHeatCalendar {
        DayHeatCalendar(start: date(year, month, day), count: count, calendar: calendar)
    }

    /// 1 Jul 2024 through 29 Nov 2026: three pages (2024, 2025, 2026).
    private static let span = plan(2024, 7, 1, count: 882)

    @Test func theLatestPageOpensByDefaultAndANamedYearWhenItExists() {
        let pages = DayHeatLayout.pages(Self.span)
        let values = [Double?](repeating: 1, count: 882)
        func opening(_ page: ChartHeatPage) -> Int {
            DayHeatLayout.openingPage(page, pages: pages, calendar: Self.span, values: values, countsDays: false, today: nil)
        }
        #expect(pages.count == 3)
        #expect(opening(.latest) == 2)
        #expect(opening(.year(2024)) == 0)
        #expect(opening(.year(2025)) == 1)
        #expect(opening(.year(2026)) == 2)
        // A year the span does not hold falls back to the latest.
        #expect(opening(.year(1999)) == 2)
    }

    @Test func aSinglePageSpanOpensOnItsOnlyPageWhateverIsAsked() {
        let plan = Self.plan(2026, 1, 1, count: 365)
        let pages = DayHeatLayout.pages(plan)
        let values = [Double?](repeating: 1, count: 365)
        for page in [ChartHeatPage.latest, .busiest, .year(2026), .year(2020)] {
            #expect(DayHeatLayout.openingPage(page, pages: pages, calendar: plan, values: values, countsDays: true, today: nil) == 0)
        }
    }

    @Test func theBusiestPageOfCountsIsTheHighestTotal() {
        let pages = DayHeatLayout.pages(Self.span)
        var values = [Double?](repeating: 0, count: 882)
        for day in pages[1] { values[day] = 3 }
        for day in pages[2] { values[day] = 1 }
        #expect(DayHeatLayout.busiestPage(pages, values: values, countsDays: false, today: nil) == 1)
        // Nothing anywhere: the latest.
        #expect(DayHeatLayout.busiestPage(pages, values: [Double?](repeating: 0, count: 882), countsDays: false, today: nil) == 2)
        #expect(DayHeatLayout.busiestPage(pages, values: [Double?](repeating: nil, count: 882), countsDays: true, today: nil) == 2)
    }

    @Test func theBusiestPageOfARateIsTheMostMeasuredAndALaterYearAsFullWins() {
        let pages = DayHeatLayout.pages(Self.span)
        var values = [Double?](repeating: nil, count: 882)
        // 2025 measured every day; 2026 measured every day so far (today is its 100th day).
        for day in pages[1] { values[day] = 58 }
        let today = pages[2].lowerBound + 99
        for day in pages[2].lowerBound...today { values[day] = 60 }
        #expect(DayHeatLayout.busiestPage(pages, values: values, countsDays: true, today: today) == 2)
        // Worn half the days this year, it does not beat the full year before it.
        for day in stride(from: pages[2].lowerBound, through: today, by: 2) { values[day] = nil }
        #expect(DayHeatLayout.busiestPage(pages, values: values, countsDays: true, today: today) == 1)
        // Days after today weigh nothing.
        var future = [Double?](repeating: nil, count: 882)
        for day in pages[0] { future[day] = 1 }
        for day in pages[2] { future[day] = 100 }
        #expect(DayHeatLayout.busiestPage(pages, values: future, countsDays: false, today: pages[1].lowerBound) == 0)
    }

    @Test func aPageThatCrossesAYearPrintsTheYearOnJanuary() {
        // 1 Dec 2025 through 1 Feb 2026.
        let plan = Self.plan(2025, 12, 1, count: 63)
        #expect(DayHeatLayout.crossesYears(0..<63, calendar: plan))
        let headers = DayHeatLayout.monthHeaders(0..<63, calendar: plan, crossesYears: true)
        #expect(headers.map(\.name) == ["Dec", "2026", "Feb"])
        #expect(headers.map(\.isYear) == [false, true, false])
        #expect(headers.map(\.column) == DayHeatLayout.monthLabels(0..<63, calendar: plan).map(\.column))
        // A page inside one year keeps its month names, January included.
        let year = Self.plan(2026, 1, 1, count: 365)
        #expect(!DayHeatLayout.crossesYears(0..<365, calendar: year))
        let plain = DayHeatLayout.monthHeaders(0..<90, calendar: year, crossesYears: false)
        #expect(plain.map(\.name) == ["Jan", "Feb", "Mar"])
        #expect(plain.allSatisfy { !$0.isYear })
        // The pages of a paged span each hold one year: none crosses.
        for page in DayHeatLayout.pages(Self.span) {
            #expect(!DayHeatLayout.crossesYears(page, calendar: Self.span))
        }
    }

    @Test func aShortSpanIsCentredWithLargerSquaresOnlyWhenAsked() {
        let plain = DayHeatLayout.Metrics(width: 311, weeks: [5], labelWidth: 12, headerHeight: 16)
        #expect(plain.inset == 0)
        #expect(plain.cell == DayHeatLayout.Metrics.maximumCell)
        #expect(plain.gridFrame(band: 0).minX == 16)

        let centred = DayHeatLayout.Metrics(width: 311, weeks: [5], labelWidth: 12, headerHeight: 16, centresShortSpan: true)
        #expect(centred.cell == DayHeatLayout.Metrics.shortMaximumCell)
        #expect(centred.inset > 0)
        let grid = centred.gridFrame(band: 0)
        // The block of gutter and squares stands in the middle of the width, to within the rounding of the inset.
        let leading = grid.minX - 16
        let trailing = 311 - grid.maxX
        #expect(abs(leading - trailing) <= 1)
        // A point on a square still finds its slot.
        let slot = centred.index(at: CGPoint(x: grid.minX + 1, y: grid.minY + 1))
        #expect(slot?.week == 0 && slot?.weekday == 0)
    }

    @Test func aSpanOfMoreThanEightWeeksKeepsTheOrdinarySquareAndAFullWidthOneIsNotInset() {
        let thirteen = DayHeatLayout.Metrics(width: 600, weeks: [13], labelWidth: 12, headerHeight: 16, centresShortSpan: true)
        #expect(thirteen.cell == DayHeatLayout.Metrics.maximumCell)
        #expect(thirteen.inset > 0)
        let year = DayHeatLayout.Metrics(width: 311, weeks: [27, 27], labelWidth: 12, headerHeight: 16, centresShortSpan: true)
        #expect(year.cell < DayHeatLayout.Metrics.maximumCell)
        #expect(year.inset == 0)
        #expect(year == DayHeatLayout.Metrics(width: 311, weeks: [27, 27], labelWidth: 12, headerHeight: 16))
    }
}

struct ChartMarkOptionTests {
    @Test func aDotIsHighlightedByItsPlaceOrByItsOwnId() {
        let dots = [ChartDatum("QF 21", 545, id: "a"), ChartDatum("QF 22", 552, id: "b"), ChartDatum("QF 23", 538)]
        #expect(MisotoDotStrip.highlightedIndex(dots, index: nil, id: "b") == 1)
        #expect(MisotoDotStrip.highlightedIndex(dots, index: 2, id: "b") == 2)
        #expect(MisotoDotStrip.highlightedIndex(dots, index: nil, id: "missing") == nil)
        #expect(MisotoDotStrip.highlightedIndex(dots, index: nil, id: nil) == nil)
        #expect(ChartDatum("QF 21", 545).id == nil)
    }

    @Test func aSparklineStandsOnItsOwnFloorOrOnZero() {
        let fitted = MisotoSparkline.bounds([12, 18, 9], includesZero: false)
        #expect(fitted.low == 9 && fitted.high == 18)
        let zero = MisotoSparkline.bounds([12, 18, 9], includesZero: true)
        #expect(zero.low == 0 && zero.high == 18)
        // Below zero the floor stays the series' own; a flat series still has a height to draw in.
        #expect(MisotoSparkline.bounds([-4, 6], includesZero: true).low == -4)
        let flat = MisotoSparkline.bounds([5, 5], includesZero: false)
        #expect(flat.high > flat.low)
    }
}

struct ChartLocaleTests {
    /// Whether the bundle carries compiled tables. Xcode compiles the catalog into `.lproj` tables; a plain
    /// `swift build` copies it uncompiled, and every lookup then answers in the catalog's source language.
    private var hasTables: Bool {
        MisotoChartStrings.resourceBundle.url(forResource: "ja", withExtension: "lproj") != nil
    }

    @Test func aLocaleMapsToTheCatalogsLanguage() {
        guard hasTables else {
            #expect(MisotoChartStrings.language(for: Locale(identifier: "ja")) == nil)
            return
        }
        #expect(MisotoChartStrings.language(for: Locale(identifier: "ja_JP")) == "ja")
        #expect(MisotoChartStrings.language(for: Locale(identifier: "fr_CA")) == "fr")
        #expect(MisotoChartStrings.language(for: Locale(identifier: "zh_CN")) == "zh-Hans")
        #expect(MisotoChartStrings.language(for: Locale(identifier: "zh-Hant_TW")) == "zh-Hant")
        #expect(MisotoChartStrings.language(for: Locale(identifier: "en_AU")) == "en")
        // A language the kit does not carry reads in its development language.
        #expect(MisotoChartStrings.language(for: Locale(identifier: "de_DE")) == "en")
    }

    @Test func kitStringsResolveInTheLocaleTheyAreHandedNotTheProcesss() {
        let english = Locale(identifier: "en")
        #expect(MisotoChartStrings.average(english) == "Average")
        #expect(MisotoChartStrings.median(english) == "Median")
        #expect(MisotoChartStrings.today(english) == "Today")
        #expect(MisotoChartStrings.noReading(english) == "No reading")
        #expect(MisotoChartStrings.noData(english) == "No data")
        let japanese = Locale(identifier: "ja")
        let simplified = Locale(identifier: "zh-Hans")
        if hasTables {
            #expect(MisotoChartStrings.average(japanese) == "平均")
            #expect(MisotoChartStrings.median(japanese) == "中央値")
            #expect(MisotoChartStrings.today(japanese) == "今日")
            #expect(MisotoChartStrings.noReading(japanese) == "記録なし")
            #expect(MisotoChartStrings.noData(simplified) == "暂无数据")
            #expect(MisotoChartStrings.today(Locale(identifier: "fr")) == "Aujourd’hui")
            #expect(MisotoChartStrings.chart(Locale(identifier: "ko")) == "차트")
            // The same call, two locales, two answers: nothing is read from the process's localization.
            #expect(MisotoChartStrings.previous(japanese) != MisotoChartStrings.previous(english))
            #expect(MisotoChartStrings.next(simplified) != MisotoChartStrings.next(Locale(identifier: "zh-Hant")))
        } else {
            #expect(MisotoChartStrings.average(japanese) == "Average")
        }
    }

    @Test func theExtremesTakeTheirArgumentsInEveryLanguage() {
        for identifier in ["en", "fr", "ja", "ko", "zh-Hans", "zh-Hant"] {
            let locale = Locale(identifier: identifier)
            let line = MisotoChartStrings.extremes(highest: "Mar", highestValue: "9", lowest: "Jan", lowestValue: "1", locale: locale)
            for part in ["Mar", "9", "Jan", "1"] { #expect(line.contains(part), "\(identifier): \(line)") }
            #expect(!line.contains("%"), "\(identifier): \(line)")
            let highest = MisotoChartStrings.highest("Mar", value: "9", locale: locale)
            #expect(highest.contains("Mar") && highest.contains("9") && !highest.contains("%"), "\(identifier): \(highest)")
            let peak = MisotoChartStrings.peak("18:00", locale: locale)
            #expect(peak.contains("18:00") && !peak.contains("%"), "\(identifier): \(peak)")
        }
        if hasTables {
            let japanese = MisotoChartStrings.extremes(highest: "3月", highestValue: "9", lowest: "1月", lowestValue: "1", locale: Locale(identifier: "ja"))
            #expect(japanese == "最高は3月、9。最低は1月、1。")
        }
    }

    @Test func theAverageReferenceIsNamedInTheLocaleItIsDrawnIn() throws {
        let reference = try #require(ChartReference.average(of: [2, 4]))
        #expect(reference.value == 3)
        #expect(reference.name(Locale(identifier: "en")) == "Average")
        #expect(reference.name(Locale(identifier: "ja")) == (hasTables ? "平均" : "Average"))
        // A caller's own label is the caller's: it is never re-read.
        #expect(ChartReference("Goal", 10).name(Locale(identifier: "ja")) == "Goal")
    }

    @Test func aDescriptorSpeaksInItsLocale() {
        var description = ChartDescription(title: nil, categories: ["Jan", "Mar"], values: [1, 9], format: .number)
        description.locale = Locale(identifier: "en")
        #expect(description.summary == "Highest Mar, 9. Lowest Jan, 1.")
        #expect(description.makeChartDescriptor().series.first?.name == "Value")
        description.locale = Locale(identifier: "ja")
        if hasTables {
            #expect(description.summary == "最高はMar、9。最低はJan、1。")
            #expect(description.makeChartDescriptor().series.first?.name == "値")
            #expect(description.makeChartDescriptor().xAxis.title == "カテゴリ")
        } else {
            #expect(description.summary == "Highest Mar, 9. Lowest Jan, 1.")
        }
    }

    /// The end of the chain: a chart drawn under another `\.locale` draws other words, in the same process.
    @MainActor
    @Test func aChartRedrawsItsWordsWhenTheEnvironmentLocaleChanges() throws {
        func render(_ identifier: String) throws -> Data {
            let view = MisotoBarChart(categories: [], series: [], height: 80)
                .frame(width: 240)
                .misotoTheme(.system)
                .chartEntranceDisabled()
                .environment(\.locale, Locale(identifier: identifier))
                .environment(\.colorScheme, .light)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 1
            let image = try #require(renderer.cgImage)
            return try #require(image.dataProvider?.data as Data?)
        }
        let english = try render("en")
        #expect(try render("en") == english)
        // "No data" against "データなし": with tables the two renders differ; without them both are English.
        #expect((try render("ja") != english) == hasTables)
    }
}

@MainActor
struct ChartOptionSmokeTests {
    private func renders(_ view: some View) -> Bool {
        let renderer = ImageRenderer(
            content: view.frame(width: 320).misotoTheme(.system).chartEntranceDisabled().chartSelectionFeedback(.none)
        )
        renderer.scale = 1
        return renderer.cgImage != nil
    }

    @Test func everyNewOptionBuildsAndRenders() {
        let months = ["Jan", "Feb", "Mar", "Apr"]
        #expect(renders(MisotoLineChart(
            categories: months,
            series: [ChartSeries("A", readings: [1, nil, 3, 2])],
            showsExtremes: true,
            lastIsProvisional: true,
            provisionalLabel: "Apr so far",
            valueAxis: .hidden,
            axisCandidates: [0, 3]
        )))
        // Every reading a gap, and a selection on a gap, draw without a mark rather than trap.
        #expect(renders(MisotoLineChart(
            categories: months,
            series: [ChartSeries("A", readings: [nil, nil, nil, nil])],
            area: .gradient,
            showsExtremes: true,
            lastIsProvisional: true,
            selection: .constant(1)
        )))
        #expect(renders(MisotoBarChart(
            categories: months,
            series: [ChartSeries("A", values: [1, 2, 3, 4])],
            showsValues: true,
            highlighted: 3,
            emphasis: ChartEmphasis(highlighted: [9], receded: [0, 12]),
            valueFormat: .number,
            calloutLabels: ["January"],
            axisLabels: .packed,
            maximumBarWidth: 0,
            selection: .constant(2)
        )))
        #expect(renders(MisotoBarChart(
            [ChartDatum("A", 1), ChartDatum("B", 2)],
            orientation: .horizontal,
            emphasis: ChartEmphasis(highlighted: [1], receded: [0])
        )))
        #expect(renders(MisotoHourDial([1, nil, 3], marksPeak: true, showsLowest: false, diameter: nil)))
        #expect(renders(MisotoHourDial([], marksPeak: true, diameter: nil)))
        #expect(renders(MisotoHeatGrid(
            days: [1, nil, 0, 4],
            startingOn: Date(timeIntervalSince1970: 1_767_225_600),
            opening: .busiest,
            reading: .legend,
            centersShortSpan: true,
            countsFromZero: true,
            selection: .constant(3)
        )))
        #expect(renders(MisotoHeatGrid(days: [], startingOn: .now, opening: .year(2020), reading: .legend, centersShortSpan: true)))
        #expect(renders(MisotoHeatGrid(rows: [""], columns: ["January", "February"], values: [[1, 2]], cellLabels: [["J"]], marksPeak: true)))
        #expect(renders(MisotoHeatGrid(rows: ["A"], columns: ["x"], values: [[nil]], marksPeak: true)))
        #expect(renders(MisotoDotStrip(
            [ChartDatum("A", 1, color: .red, id: "a"), ChartDatum("B", 2, id: "b")],
            highlightedID: "b",
            legend: ChartShadeKey(low: "1", high: "5", colors: [.red, .blue]),
            outlinesDots: true
        )))
        #expect(renders(MisotoShareChart([ChartShare("Jan", count: 2, of: 10)], countTitle: "Plays", shareTitle: "Share", columns: .quiet)))
        #expect(renders(MisotoShareChart([ChartShare("Jan", count: 2, of: 10)], countTitle: "Plays", shareTitle: "Share", columns: .color(.red))))
        #expect(renders(MisotoRangeBand(
            [ChartReading("Mon", low: 1, average: 2, high: 3), ChartReading(gap: "Tue"), ChartReading("Wed", low: 2, average: 3, high: 4)],
            bandName: "Range",
            averageName: "Average",
            valueAxis: .leading,
            axisCandidates: [0, 2, 9]
        )))
        #expect(renders(MisotoDeviationChart(categories: months, values: [1, 2, 3, 4], calloutLabels: ["January"], axisLabels: .packed)))
        #expect(renders(MisotoDeviationChart(categories: months, deviations: [0.1, -0.1, 0, 0.2], calloutLabels: months, axisLabels: .packed)))
        #expect(renders(MisotoSparkline([1, 3, 2], showsExtremes: false, includesZero: true, isInteractive: false)))
        #expect(renders(MisotoRadarChart(
            axes: ["A", "B", "C"],
            series: [ChartSeries("x", values: [1, 2, 3]), ChartSeries("y", values: [3, 2, 1])],
            showsLegend: false
        )))
    }

    @Test func anAccentedPaletteDrawsEveryEmphasisedMark() {
        let palette = ChartPalette(series: [.blue, .gray], accent: .red, accentText: .orange)
        #expect(renders(MisotoBarChart([ChartDatum("A", 1), ChartDatum("B", 2)], showsValues: true, highlighted: 1).chartPalette(palette)))
        #expect(renders(MisotoHourColumns([0, 2, 5, 1]).chartPalette(palette)))
        #expect(renders(MisotoDeviationChart(categories: ["A", "B"], values: [1, 3]).chartPalette(palette)))
        #expect(renders(MisotoDotStrip([ChartDatum("A", 1), ChartDatum("B", 2)], highlighted: 0).chartPalette(palette)))
        #expect(renders(MisotoShareChart(
            [ChartShare("Jan", count: 2, of: 10), ChartShare("Feb", count: 6, of: 10)],
            countTitle: "Plays",
            shareTitle: "Share"
        ).chartPalette(palette)))
        #expect(renders(MisotoSpanChart(rows: [ChartSpanRow("Mon", spans: [ChartSpan("a", start: 1, end: 4)])], axis: .day, mark: 12, markLabel: "Now").chartPalette(palette)))
        #expect(renders(MisotoHeatGrid(days: [1, 2, 3], startingOn: Date(timeIntervalSince1970: 1_767_225_600), today: Date(timeIntervalSince1970: 1_767_312_000)).chartPalette(palette)))
        #expect(renders(MisotoHourDial([1, 5, 3], marksPeak: true).chartPalette(palette)))
        #expect(renders(MisotoRangeChart([ChartRange("A", low: 1, high: 3, marker: 2)]).chartPalette(palette)))
    }
}
