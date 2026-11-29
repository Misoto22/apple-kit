import CoreGraphics
import Foundation
import MisotoMotion
import SwiftUI
import Testing
@testable import MisotoCharts

struct AxisLabelPlacementTests {
    @Test func everyLabelPrintsWhenThereIsRoom() {
        let placed = AxisLabelPlacement.place(centres: [50, 150, 250], widths: [30, 30, 30], width: 300)
        #expect(placed.map(\.slot) == [0, 1, 2])
        #expect(placed.map(\.x) == [35, 135, 235])
    }

    @Test func theFirstAndLastAlwaysPrintAndTheMiddleIsThinned() {
        let centres = (0..<30).map { (CGFloat($0) + 0.5) * 10 }
        let placed = AxisLabelPlacement.place(centres: centres, widths: Array(repeating: 16, count: 30), width: 300)
        #expect(placed.first?.slot == 0)
        #expect(placed.last?.slot == 29)
        #expect(placed.count < 30)
        for (previous, next) in zip(placed, placed.dropFirst()) {
            #expect(next.x >= previous.x + 16 + AxisLabelPlacement.gap)
        }
    }

    @Test func thinnedLabelsKeepOneEvenStride() {
        // Twelve months where every other label fits: never Jan, Mar, Apr with Feb dropped alone.
        let centres = (0..<12).map { CGFloat($0) * 300 / 11 }
        let placed = AxisLabelPlacement.place(centres: centres, widths: Array(repeating: 24, count: 12), width: 300)
        let slots = placed.map(\.slot)
        #expect(slots.first == 0 && slots.last == 11)
        let strides = Set(zip(slots.dropLast(), slots.dropLast().dropFirst()).map { $1 - $0 })
        #expect(strides.count == 1)
    }

    @Test func endLabelsAreHeldInsideTheWidth() {
        let placed = AxisLabelPlacement.place(centres: [0, 300], widths: [40, 40], width: 300)
        #expect(placed.map(\.x) == [0, 260])
    }

    @Test func aRowTooNarrowForTwoKeepsTheFirst() {
        let placed = AxisLabelPlacement.place(centres: [10, 30], widths: [40, 40], width: 40)
        #expect(placed.map(\.slot) == [0])
        #expect(AxisLabelPlacement.place(centres: [], widths: [], width: 100).isEmpty)
    }
}

struct ChartSelectionRulesTests {
    @Test func aTapSelectsAndASecondTapOrATapOnNothingClears() {
        #expect(ChartSelectionRules.afterTap(2, current: nil) == 2)
        #expect(ChartSelectionRules.afterTap(2, current: 2) == nil)
        #expect(ChartSelectionRules.afterTap(nil, current: 2) == nil)
        #expect(ChartSelectionRules.afterTap(3, current: 2) == 3)
    }

    @Test func aScrubHoldsTheLastMarkOverAGap() {
        #expect(ChartSelectionRules.afterScrub(nil, current: 4) == 4)
        #expect(ChartSelectionRules.afterScrub(5, current: 4) == 5)
    }

    @Test func otherMarksDimOnlyWhileOneIsSelected() {
        #expect(ChartSelectionRules.emphasis(1, selected: nil) == 1)
        #expect(ChartSelectionRules.emphasis(1, selected: 1) == 1)
        #expect(ChartSelectionRules.emphasis(1, selected: 2) == ChartSelectionRules.dimmed)
    }

    @Test func voiceOverStepsFromEitherEndAndStopsAtTheEnds() {
        #expect(ChartSelectionRules.step(nil, count: 5, forward: true) == 0)
        #expect(ChartSelectionRules.step(nil, count: 5, forward: false) == 4)
        #expect(ChartSelectionRules.step(4, count: 5, forward: true) == 4)
        #expect(ChartSelectionRules.step(0, count: 5, forward: false) == 0)
        #expect(ChartSelectionRules.step(2, count: 5, forward: true) == 3)
        #expect(ChartSelectionRules.step(nil, count: 0, forward: true) == nil)
    }

    @Test func aSelectionPastTheDataReadsAsNone() {
        #expect(ChartSelectionRules.valid(3, count: 3) == nil)
        #expect(ChartSelectionRules.valid(2, count: 3) == 2)
        #expect(ChartSelectionRules.valid(nil, count: 3) == nil)
    }

    @Test func theCalloutCentresOnItsMarkAndStaysInsideTheSpan() {
        #expect(ChartSelectionRules.calloutOrigin(textWidth: 40, anchor: 0.5, span: 0...200) == 80)
        #expect(ChartSelectionRules.calloutOrigin(textWidth: 40, anchor: 0, span: 0...200) == 0)
        #expect(ChartSelectionRules.calloutOrigin(textWidth: 40, anchor: 1, span: 0...200) == 160)
        #expect(ChartSelectionRules.calloutOrigin(textWidth: 300, anchor: 0.5, span: 0...200) == 0)
    }

    @Test func aScrubIsMoreAcrossThanDown() {
        #expect(ChartScrub.isAcross(translation: CGPoint(x: 10, y: 3), velocity: .zero))
        #expect(!ChartScrub.isAcross(translation: CGPoint(x: 3, y: 10), velocity: .zero))
        #expect(ChartScrub.isAcross(translation: .zero, velocity: CGPoint(x: 200, y: 20)))
        #expect(!ChartScrub.isAcross(translation: .zero, velocity: .zero))
    }
}

struct ChartMotionTests {
    @Test func marksStartOneAfterAnotherAndAllFinishWithTheChart() {
        #expect(ChartStagger.local(0, index: 0, count: 5) == 0)
        #expect(ChartStagger.local(1, index: 0, count: 5) == 1)
        #expect(ChartStagger.local(1, index: 4, count: 5) == 1)
        // The last mark has not started while the first is under way.
        #expect(ChartStagger.local(0.3, index: 0, count: 5) > 0)
        #expect(ChartStagger.local(0.3, index: 4, count: 5) == 0)
        #expect(ChartStagger.local(0.5, index: 1, count: 5) > ChartStagger.local(0.5, index: 3, count: 5))
        #expect(ChartStagger.local(0.5, index: 0, count: 1) == 0.5)
        #expect(ChartStagger.local(2, index: 0, count: 3) == 1)
    }

    @Test func valuesInterpolateAndMeetAVectorOfAnotherLengthAsZero() {
        var from = AnimatableValues([10, 20])
        let to = AnimatableValues([20, 40, 8])
        var delta = to - from
        #expect(delta.values == [10, 20, 8])
        delta.scale(by: 0.5)
        from = from + delta
        #expect(from.values == [15, 30, 4])
        #expect(AnimatableValues.zero.values.isEmpty)
        #expect(AnimatableValues([3, 4]).magnitudeSquared == 25)
    }

    @Test func drawIsTheEmphasizedCurveOverTheDrawDuration() {
        #expect(Motion.drawDuration == 0.6)
        #expect(Motion.draw == Motion.emphasizedCurve.animation(duration: Motion.drawDuration))
        #expect(Motion.unless(true, Motion.draw) == nil)
    }
}

struct HeatGridLayoutTests {
    @Test func cellsFillTheWidthUpToTheirCap() {
        let narrow = HeatGridLayout(columns: 13, rows: 7, width: 257, gap: 3)
        #expect(abs(narrow.cell - 17) < 0.001)
        #expect(abs(narrow.size.width - 257) < 0.001)
        #expect(abs(narrow.size.height - (7 * 17 + 6 * 3)) < 0.001)
        let wide = HeatGridLayout(columns: 4, rows: 2, width: 800, gap: 3)
        #expect(wide.cell == wide.maximumCell)
    }

    @Test func aPointFindsItsCellAndAGapBelongsToTheCellBeforeIt() {
        let layout = HeatGridLayout(columns: 4, rows: 2, width: 97, gap: 3, maximumCell: 100)
        #expect(layout.cell == 22)
        #expect(layout.rect(column: 1, row: 1) == CGRect(x: 25, y: 25, width: 22, height: 22))
        let hit = layout.cell(at: CGPoint(x: 30, y: 30), clamped: false)
        #expect(hit?.column == 1 && hit?.row == 1)
        let inGap = layout.cell(at: CGPoint(x: 23, y: 5), clamped: false)
        #expect(inGap?.column == 0)
        #expect(layout.cell(at: CGPoint(x: -4, y: 5), clamped: false) == nil)
        #expect(layout.cell(at: CGPoint(x: 400, y: 5), clamped: true)?.column == 3)
    }

    @Test func calendarDaysRunDownTheWeekThenAcross() {
        #expect(HeatGridLayout.calendarCell(0, offset: 2) == (0, 2))
        #expect(HeatGridLayout.calendarCell(4, offset: 2) == (0, 6))
        #expect(HeatGridLayout.calendarCell(5, offset: 2) == (1, 0))
        #expect(HeatGridLayout.calendarColumns(count: 91, offset: 0) == 13)
        #expect(HeatGridLayout.calendarColumns(count: 91, offset: 1) == 14)
        #expect(HeatGridLayout.calendarColumns(count: 0, offset: 3) == 0)
    }

    @Test func aSmallReadingStillTakesTheFirstShade() {
        #expect(HeatGridLayout.level(nil, maximum: 10) == 0)
        #expect(HeatGridLayout.level(0, maximum: 10) == 0)
        #expect(HeatGridLayout.level(0.1, maximum: 10) == 1)
        #expect(HeatGridLayout.level(5, maximum: 10) == 2)
        #expect(HeatGridLayout.level(10, maximum: 10) == 4)
        #expect(HeatGridLayout.level(40, maximum: 10) == 4)
        #expect(HeatGridLayout.level(3, maximum: 0) == 0)
    }
}

struct StripAndRangeLayoutTests {
    @Test func segmentsShareTheWidthLeftAfterTheirGaps() {
        let segments = StripLayout.segments([1, 0, 3], width: 102, gap: 2)
        #expect(segments[0] == 0...25)
        #expect(segments[1] == nil)
        #expect(segments[2] == 27...102)
        #expect(StripLayout.segments([0, 0], width: 100, gap: 2) == [nil, nil])
    }

    @Test func aFingerFindsItsSegmentAndAGapBelongsToTheOneBefore() {
        let segments = StripLayout.segments([1, 0, 3], width: 102, gap: 2)
        #expect(StripLayout.index(at: 10, segments: segments, clamped: false) == 0)
        #expect(StripLayout.index(at: 26, segments: segments, clamped: false) == 0)
        #expect(StripLayout.index(at: 60, segments: segments, clamped: false) == 2)
        #expect(StripLayout.index(at: -3, segments: segments, clamped: false) == nil)
        #expect(StripLayout.index(at: -3, segments: segments, clamped: true) == 0)
        #expect(StripLayout.index(at: 500, segments: segments, clamped: true) == 2)
        #expect(StripLayout.index(at: 5, segments: [nil], clamped: true) == nil)
    }

    @Test func aRangeLandsOnTheSharedScaleAndKeepsAMinimumWidth() {
        let scale = ChartScale(lower: 0, upper: 100, ticks: [])
        #expect(RangeLayout.x(25, scale: scale, width: 200) == 50)
        #expect(RangeLayout.x(-10, scale: scale, width: 200) == 0)
        #expect(RangeLayout.x(400, scale: scale, width: 200) == 200)
        #expect(RangeLayout.span(low: 25, high: 75, scale: scale, width: 200, minimum: 8) == 50...150)
        #expect(RangeLayout.span(low: 50, high: 50, scale: scale, width: 200, minimum: 8) == 96...104)
        #expect(RangeLayout.span(low: 100, high: 100, scale: scale, width: 200, minimum: 8) == 192...200)
    }

    @Test func aRangeOrdersItsEnds() {
        let range = ChartRange("Mon", low: 19, high: 11)
        #expect(range.low == 11 && range.high == 19)
    }
}

struct ChartDescriptionTests {
    private let format = ChartValueFormat { "\(Int($0)) steps" }

    @Test func theSummaryNamesTheExtremesByCategory() {
        let description = ChartDescription(title: "Steps", categories: ["Jan", "Feb", "Mar"], values: [310, nil, 1204], format: format)
        let summary = description.summary ?? ""
        #expect(summary.contains("Mar") && summary.contains("1204 steps"))
        #expect(summary.contains("Jan") && summary.contains("310 steps"))
    }

    @Test func aFlatOrEmptySeriesHasNoExtremesToSpeak() {
        #expect(ChartDescription(title: nil, categories: ["A", "B"], values: [5, 5], format: format).summary == nil)
        #expect(ChartDescription(title: nil, categories: [], values: [], format: format).summary == nil)
    }

    @Test func theValueRangeAlwaysHasWidthAndReachesBelowZeroForNegatives() {
        #expect(ChartDescription(title: nil, categories: ["A"], values: [0], format: format).valueRange == 0...1)
        #expect(ChartDescription(title: nil, categories: ["A", "B"], values: [-4, 8], format: format).valueRange == -4...8)
        #expect(ChartDescription(title: nil, categories: ["A"], values: [.nan], format: format).valueRange == 0...1)
    }

    @Test func positionsOnTheNumberedAxisAreNamedByCategory() {
        #expect(ChartDescription.category(at: 1.2, in: ["Jan", "Feb"]) == "Feb")
        #expect(ChartDescription.category(at: 7, in: ["Jan", "Feb"]) == "")
        #expect(ChartDescription.category(at: .nan, in: ["Jan", "Feb"]) == "")
    }

    @Test func theDescriptorCarriesEverySeriesAndKeepsGapsSilent() {
        let description = ChartDescription(
            title: "Money",
            categories: ["Jan", "Feb"],
            series: [.init(name: "In", values: [4, nil]), .init(name: "Out", values: [3, 2], isContinuous: true)],
            format: format
        )
        let descriptor = description.makeChartDescriptor()
        #expect(descriptor.title == "Money")
        #expect(descriptor.series.count == 2)
        #expect(descriptor.series[0].dataPoints.count == 2)
        #expect(descriptor.series[0].dataPoints[1].yValue == nil)
        #expect(descriptor.series[1].isContinuous)
        #expect(descriptor.series[0].dataPoints[0].label == "Jan")
    }

    @Test func calloutLinesReadOneSeriesPlainlyAndSeveralByName() {
        let one = [ChartSeries("Steps", values: [1204])]
        #expect(calloutLine(category: "Mar", series: one, index: 0, format: format) == "Mar · 1204 steps")
        let two = [ChartSeries("In", values: [4]), ChartSeries("Out", values: [3])]
        #expect(calloutLine(category: "Mar", series: two, index: 0, format: format) == "Mar · In 4 steps · Out 3 steps")
    }

    @Test func formatsPrintNothingForWhatIsNotANumber() {
        #expect(ChartValueFormat.number(.nan) == "")
        #expect(ChartValueFormat.percent(0.42).contains("42"))
        #expect(ChartValueFormat.unit("bpm")(72) == "72 bpm")
    }
}

struct ChartLocalizationTests {
    private let requiredLanguages: Set<String> = ["en", "fr", "ja", "ko", "zh-Hans", "zh-Hant"]

    @Test func stringCatalogCoversAllSixLanguagesForEveryKey() throws {
        let catalogURL = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/MisotoCharts/Resources/Localizable.xcstrings")
        let json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: catalogURL)) as? [String: Any])
        let strings = try #require(json["strings"] as? [String: Any])
        #expect(Set(strings.keys) == [
            "chart", "chart_average", "chart_category", "chart_extremes", "chart_highest", "chart_median", "chart_next",
            "chart_no_data", "chart_no_reading", "chart_peak", "chart_previous", "chart_today", "chart_value",
        ])
        for (key, entryAny) in strings {
            let entry = try #require(entryAny as? [String: Any], "Missing entry for \(key)")
            let localizations = try #require(entry["localizations"] as? [String: Any], "Missing localizations for \(key)")
            for language in requiredLanguages {
                let unit = try #require((localizations[language] as? [String: Any])?["stringUnit"] as? [String: Any], "Missing \(language) for \(key)")
                let value = try #require(unit["value"] as? String)
                #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty \(language) value for \(key)")
            }
        }
    }

    @Test func stringsResolveAndTheExtremesTakeTheirFourArguments() {
        #expect(!MisotoChartStrings.chart.isEmpty)
        #expect(!MisotoChartStrings.category.isEmpty)
        #expect(!MisotoChartStrings.value.isEmpty)
        let words = [
            MisotoChartStrings.noData, MisotoChartStrings.noReading, MisotoChartStrings.average, MisotoChartStrings.median,
            MisotoChartStrings.today, MisotoChartStrings.previous, MisotoChartStrings.next,
        ]
        #expect(words.allSatisfy { !$0.isEmpty })
        #expect(Set(words).count == words.count)
        let line = MisotoChartStrings.extremes(highest: "Mar", highestValue: "9", lowest: "Jan", lowestValue: "1")
        for part in ["Mar", "9", "Jan", "1"] {
            #expect(line.contains(part))
        }
    }

    @Test @MainActor func theDefaultPaletteCyclesPastItsLastColour() {
        let palette = ChartPalette(series: [.red, .blue])
        #expect(palette.color(0) == .red)
        #expect(palette.color(3) == .blue)
        #expect(ChartPalette(series: []).color(2) == .primary)
        #expect(ChartPalette.themed(.system).series.count == 6)
    }
}
