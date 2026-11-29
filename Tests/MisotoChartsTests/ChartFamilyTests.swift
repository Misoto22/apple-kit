import CoreGraphics
import Foundation
import SwiftUI
import Testing
@testable import MisotoCharts

/// When a chart's marks arrive: once when it first comes on screen, again for another series, never on the way
/// back from a scroll, and at once under Reduce Motion.
struct ChartEntranceRulesTests {
    @Test func marksWaitUntilTheChartHasBeenOnScreen() {
        #expect(ChartEntranceRules.progress(shown: true, entered: false, rewound: false, instant: false) == 0)
        #expect(ChartEntranceRules.progress(shown: true, entered: true, rewound: false, instant: false) == 1)
    }

    @Test func underReduceMotionTheMarksAreSimplyThere() {
        #expect(ChartEntranceRules.progress(shown: true, entered: false, rewound: false, instant: true) == 1)
        #expect(ChartEntranceRules.progress(shown: true, entered: true, rewound: true, instant: true) == 1)
        #expect(!ChartEntranceRules.replays(entered: true, shown: true, instant: true))
    }

    @Test func aCollapsedChartHasNoMarksWhateverElseIsTrue() {
        #expect(ChartEntranceRules.progress(shown: false, entered: true, rewound: false, instant: false) == 0)
        #expect(ChartEntranceRules.progress(shown: false, entered: true, rewound: false, instant: true) == 0)
    }

    @Test func anotherSeriesEmptiesThePlotAndReplaysOnlyAnArrivedChart() {
        #expect(ChartEntranceRules.progress(shown: true, entered: true, rewound: true, instant: false) == 0)
        #expect(ChartEntranceRules.replays(entered: true, shown: true, instant: false))
        // Not on screen yet: it arrives with the new series when it is, once.
        #expect(!ChartEntranceRules.replays(entered: false, shown: true, instant: false))
        // Collapsed: there is nothing to replay.
        #expect(!ChartEntranceRules.replays(entered: true, shown: false, instant: false))
    }

    /// New data usually brings a new scale. What travels is a mark's place on its scale, so a bar glides from
    /// where it stood to where it will stand instead of being drawn against an axis it never had.
    @Test @MainActor func aChangeOfDataTravelsByPlaceOnTheScaleNotByValue() {
        let old = ChartScale(lower: 0, upper: 10, ticks: [])
        let new = ChartScale(lower: 0, upper: 2, ticks: [])
        // 10 on a scale of 10 stood at the top; 2 on a scale of 2 will stand at the top: it does not move.
        #expect(AnimatedValues<EmptyView>.place(10, on: old) == AnimatedValues<EmptyView>.place(2, on: new))
        // Halfway there, a bar leaving the top for the middle is three quarters up, on whichever scale.
        let from = AnimatedValues<EmptyView>.place(10, on: old)
        let to = AnimatedValues<EmptyView>.place(1, on: new)
        #expect(AnimatedValues<EmptyView>.value(at: (from + to) / 2, on: new) == 1.5)
        // A scale that does not start at zero, and no scale at all.
        let fitted = ChartScale(lower: 40, upper: 80, ticks: [])
        #expect(AnimatedValues<EmptyView>.value(at: AnimatedValues<EmptyView>.place(58, on: fitted), on: fitted) == 58)
        #expect(AnimatedValues<EmptyView>.place(7, on: nil) == 7)
        #expect(AnimatedValues<EmptyView>.value(at: 7, on: nil) == 7)
        #expect(AnimatedValues<EmptyView>.place(.nan, on: old) == 0)
    }

    @Test func theSweepCoversNothingThenASectorThenEverything() {
        let rect = CGRect(x: 0, y: 0, width: 100, height: 100)
        #expect(ChartEntranceSweep(progress: 0).path(in: rect).isEmpty)
        #expect(ChartEntranceSweep(progress: 1).path(in: rect).boundingRect == rect)
        let quarter = ChartEntranceSweep(progress: 0.25).path(in: rect)
        // From twelve o'clock clockwise: the top-right quadrant, not the top-left.
        #expect(quarter.contains(CGPoint(x: 75, y: 25)))
        #expect(!quarter.contains(CGPoint(x: 25, y: 25)))
    }
}

/// The round numbers a labelled scale ends on, and the two scales of the share chart.
struct ChartTicksTests {
    @Test func aCeilingIsARoundNumberAtOrAboveTheValue() {
        #expect(ChartTicks.ceiling(61) == 80)
        #expect(ChartTicks.ceiling(387) == 400)
        #expect(ChartTicks.ceiling(1_000) == 1_000)
        #expect(ChartTicks.ceiling(1_001) == 1_200)
        #expect(abs(ChartTicks.ceiling(0.124) - 0.16) < 1e-9)
        #expect(ChartTicks.ceiling(0) == 1)
        #expect(ChartTicks.ceiling(.nan) == 1)
    }

    /// A chart of plays cannot rule its middle at 1.5.
    @Test func aScaleOfCountsHasAWholeHalfway() {
        #expect(ChartTicks.ceiling(1, integral: true) == 2)
        #expect(ChartTicks.ceiling(3, integral: true) == 4)
        #expect(ChartTicks.ceiling(9, integral: true) == 10)
        #expect(ChartTicks.ceiling(0, integral: true) == 2)
        for top in 1...200 {
            let ceiling = ChartTicks.ceiling(Double(top), integral: true)
            #expect(ceiling >= Double(top))
            #expect((ceiling / 2).rounded() == ceiling / 2, "\(top) → \(ceiling)")
        }
    }

    @Test func aShareIsThePartOfTheWholeAndNothingOfNothing() {
        #expect(ShareScale.share(count: 31, whole: 620) == 0.05)
        #expect(ShareScale.share(count: 0, whole: 620) == 0)
        #expect(ShareScale.share(count: 12, whole: 0) == nil)
        // More than the whole is bad data, not 140%.
        #expect(ShareScale.share(count: 14, whole: 10) == 1)
        #expect(ChartShare("Mar", count: 31, of: 620).share == 0.05)
    }

    @Test func bothScalesEndOnRoundNumbersRuledAtTheSameHeights() {
        let scale = ShareScale(counts: [12, 61, 48], shares: [0.029, 0.068, nil])
        #expect(scale.countCeiling == 80)
        #expect(scale.counts.ticks == [0, 40, 80])
        #expect(abs(scale.shareCeiling - 0.08) < 1e-9)
        #expect(scale.shares.ticks.count == scale.counts.ticks.count)
        // The same height is half of each scale: one gridline carries a number at both ends.
        #expect(scale.counts.fraction(40) == 0.5)
        #expect(abs(scale.shares.fraction(0.04) - 0.5) < 1e-9)
    }

    @Test func aShareScaleNeverPassesTheWhole() {
        let scale = ShareScale(counts: [9, 10], shares: [0.9, 1])
        #expect(scale.shareCeiling == 1)
        #expect(scale.countCeiling == 10)
        // Fractional counts (hours) need no whole halfway.
        #expect(ShareScale(counts: [2.5], shares: [0.5]).countCeiling == 3)
    }

    @Test func aDayClosesAtMidnightAndNamesEachHoursWindow() {
        #expect(HourAxis.ticks == [0, 6, 12, 18, 24])
        #expect(HourAxis.label(6) == "06")
        #expect(HourAxis.label(24) == "24")
        #expect(HourAxis.window(9) == "09:00–10:00")
        #expect(HourAxis.window(23) == "23:00–24:00")
    }
}

/// How a value prints on a tick: enough digits to tell two ticks apart, and few enough to fit the gutter.
struct ChartValueFormatTests {
    @Test func aSmallValueKeepsTheDigitsThatTellItFromZero() {
        #expect(ChartValueFormat.fractionDigits(0.004) == 4)
        #expect(ChartValueFormat.fractionDigits(0.25) == 2)
        #expect(ChartValueFormat.fractionDigits(12.5) == 1)
        #expect(ChartValueFormat.fractionDigits(0) == 1)
        #expect(ChartValueFormat.number(0.004) != ChartValueFormat.number(0))
    }

    @Test func aLargeValueIsCompactOnAnAxisAndWholeInACallout() {
        let tick = ChartValueFormat.number.axis(12_000_000)
        let reading = ChartValueFormat.number(12_000_000)
        #expect(tick.count < reading.count)
        #expect(ChartValueFormat.number.axis(950) == ChartValueFormat.number(950))
    }

    @Test func ticksThatWouldPrintAlikeGetTheDecimalsTheirSpacingNeeds() {
        let ticks = [70.01, 70.02, 70.03, 70.04, 70.05]
        let labels = ChartValueFormat.unit("kg").axis.labels(for: ticks)
        #expect(Set(labels).count == ticks.count)
        #expect(labels.allSatisfy { $0.hasSuffix(" kg") })
        // Ticks that already differ are left as the format prints them.
        #expect(ChartValueFormat.unit("kg").axis.labels(for: [0, 20, 40]) == ["0 kg", "20 kg", "40 kg"])
        // A caller's own format is theirs: it is not second-guessed.
        let own = ChartValueFormat { _ in "x" }
        #expect(own.axis.labels(for: [1, 2]) == ["x", "x"])
    }

    @Test func aLongAxisNameIsCutWithAnEllipsisAndAShortOneIsLeftAlone() {
        let measure: (String) -> CGFloat = { CGFloat($0.count) * 6 }
        #expect(AxisLabelPlacement.truncated("Dining", to: 60, measure: measure) == "Dining")
        let cut = AxisLabelPlacement.truncated("Groceries and household", to: 60, measure: measure)
        #expect(cut.hasSuffix("…"))
        #expect(measure(cut) <= 60)
        #expect(cut.hasPrefix("Groceries"))
        // Four long names each get their share of the row; twelve months keep at least a short word's room.
        #expect(AxisLabelPlacement.longestLabel(width: 300, count: 4) == 69)
        #expect(AxisLabelPlacement.longestLabel(width: 300, count: 12) == 56)
    }

    @Test func aReferenceCanBeTheMeanOfASeries() {
        #expect(ChartReference.average(of: [1, 2, 6])?.value == 3)
        #expect(ChartReference.average(of: [.nan, 4])?.value == 4)
        #expect(ChartReference.average(of: []) == nil)
    }
}

/// How the dots of the strip avoid each other without leaving their place on the axis.
struct DotStackTests {
    @Test func dotsThatClearEachOtherStayOnTheAxis() {
        let placed = DotStack.place([0, 20, 40], diameter: 9)
        #expect(placed.map(\.row) == [0, 0, 0])
        #expect(placed.map(\.x) == [0, 20, 40])
    }

    @Test func equalValuesStackOneRowEach() {
        let placed = DotStack.place([50, 50, 50, 50], diameter: 9)
        #expect(placed.map(\.row) == [0, 1, 2, 3])
        #expect(DotStack.rows(placed) == 4)
    }

    @Test func aDotIsLiftedOnlyAsFarAsItNeeds() {
        // 0 and 6 collide; 12 clears 0 in the bottom row and sits back down.
        let placed = DotStack.place([0, 6, 12], diameter: 9, gap: 1.5)
        #expect(placed.map(\.row) == [0, 1, 0])
    }

    @Test func thePlacementIsReturnedInInputOrderWhateverTheValuesOrder() {
        let placed = DotStack.place([40, 0, 41, 1], diameter: 9)
        #expect(placed.map(\.index) == [0, 1, 2, 3])
        #expect(placed.map(\.x) == [40, 0, 41, 1])
        #expect(placed.map(\.row) == [0, 0, 1, 1])
    }

    /// The property the stacking exists for: no two dots overlap, and no dot has moved along the axis.
    @Test func noTwoDotsInARowOverlap() {
        var state: UInt64 = 42
        let xs: [CGFloat] = (0..<300).map { _ in
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return CGFloat(state >> 40).truncatingRemainder(dividingBy: 320)
        }
        for diameter in DotStack.diameters {
            let placed = DotStack.place(xs, diameter: diameter)
            #expect(placed.map(\.x) == xs)
            for row in 0..<DotStack.rows(placed) {
                let inRow = placed.filter { $0.row == row }.map(\.x).sorted()
                for (left, right) in zip(inRow, inRow.dropFirst()) {
                    #expect(right - left >= diameter + DotStack.gap)
                }
            }
        }
    }

    @Test func theDotsShrinkUntilThePilesFitAndThenThePilesAreSqueezed() {
        let few = DotStack.fit([10, 60, 110], height: 72)
        #expect(few.diameter == DotStack.diameters.first)
        let pile = DotStack.fit([CGFloat](repeating: 100, count: 12), height: 72)
        #expect(pile.diameter < 9)
        #expect(CGFloat(DotStack.rows(pile.placed)) * (pile.diameter + DotStack.gap) <= 72)
        // More than any size can hold: the smallest dot, its rows squeezed to end inside the plot.
        let tower = DotStack.fit([CGFloat](repeating: 100, count: 80), height: 72)
        #expect(tower.diameter == DotStack.diameters.last)
        #expect(DotStack.rows(tower.placed) == 80)
        let pitch = DotStack.pitch(diameter: tower.diameter, rows: 80, height: 72)
        #expect(tower.diameter + pitch * 79 <= 72 + 1e-6)
        #expect(DotStack.pitch(diameter: 9, rows: 3, height: 72) == 9 + DotStack.gap)
        #expect(DotStack.fit([], height: 72).placed.isEmpty)
    }

    @Test func theMedianIsTheMiddleAndTheMeanTheAverage() {
        #expect(DotStack.median([5, 1, 3]) == 3)
        #expect(DotStack.median([4, 1, 3, 2]) == 2.5)
        #expect(DotStack.median([]) == nil)
        #expect(DotStack.median([.nan, 7]) == 7)
        #expect(DotStack.mean([1, 2, 6]) == 3)
        #expect(DotStack.mean([]) == nil)
    }

    @Test func aTapNeedsToBeNearADotAndAScrubTakesTheNearest() {
        let centres = [CGPoint(x: 10, y: 50), CGPoint(x: 100, y: 50), CGPoint(x: 100, y: 40)]
        #expect(DotStack.nearest(to: CGPoint(x: 102, y: 41), centres: centres, reach: 16) == 2)
        #expect(DotStack.nearest(to: CGPoint(x: 55, y: 50), centres: centres, reach: 16) == nil)
        #expect(DotStack.nearest(to: CGPoint(x: 50, y: 50), centres: centres, reach: nil) == 0)
        #expect(DotStack.nearest(to: .zero, centres: [], reach: nil) == nil)
    }
}

/// The shared axis of the span chart: clipping a span to it, the calendar's positions and ticks, and which bar a
/// finger is on.
struct ChartSpanAxisTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        calendar.locale = Locale(identifier: "en_AU")
        calendar.firstWeekday = 2
        return calendar
    }

    private static func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? .distantPast
    }

    @Test func aSpanIsCutAtTheAxisEdgesNotDroppedOrDrawnPastThem() {
        let day = ChartSpanAxis.day
        #expect(day.clipped(start: 8, end: 17.5) == 8...17.5)
        // A night that began yesterday and one that ends tomorrow.
        #expect(day.clipped(start: -1.5, end: 7) == 0...7)
        #expect(day.clipped(start: 22, end: 31) == 22...24)
        #expect(day.clipped(start: -4, end: 40) == 0...24)
    }

    @Test func aSpanOutsideTheAxisOrWithoutLengthIsNotDrawn() {
        let day = ChartSpanAxis.day
        #expect(day.clipped(start: 25, end: 30) == nil)
        #expect(day.clipped(start: -6, end: 0) == nil)
        #expect(day.clipped(start: 9, end: 9) == nil)
        #expect(day.clipped(start: 12, end: 8) == nil)
        #expect(day.clipped(start: .nan, end: 8) == nil)
    }

    @Test func aDayIsTickedAtItsQuarterPointsAndClosesAtMidnight() {
        let day = ChartSpanAxis.day
        #expect(day.domain == 0...24)
        #expect(day.ticks.map(\.value) == [0, 6, 12, 18, 24])
        #expect(day.ticks.map(\.label) == ["00", "06", "12", "18", "24"])
        #expect(day.fraction(6) == 0.25)
        #expect(day.fraction(30) == 1)
        #expect(day.fraction(-2) == 0)
    }

    @Test func aCalendarAxisCountsDaysFromItsFirstAndCoversItsLastWhole() {
        let axis = ChartSpanAxis.dates(from: Self.date(2026, 1, 1), through: Self.date(2026, 12, 31), calendar: Self.calendar)
        #expect(axis.domain == 0...365)
        #expect(axis.position(Self.date(2026, 1, 1)) == 0)
        #expect(axis.position(Self.date(2026, 3, 1)) == 59)
        #expect(axis.position(Self.date(2025, 12, 27)) == -5)
        // A trip that ends on the 5th runs to the end of the 5th.
        #expect(axis.interval(from: Self.date(2026, 1, 3), through: Self.date(2026, 1, 5)) == 2...5)
        #expect(axis.interval(from: Self.date(2026, 1, 5), through: Self.date(2026, 1, 3)) == nil)
        #expect(ChartSpanAxis.day.position(Self.date(2026, 1, 1)) == nil)
        // A trip begun last year is cut at the first of January.
        let begun = axis.span("Tokyo", from: Self.date(2025, 12, 27), through: Self.date(2026, 1, 8))
        #expect(begun.flatMap { axis.clipped(start: $0.start, end: $0.end) } == 0...8)
    }

    @Test func aShortSpanIsTickedByWeekAYearByMonthAndSeveralYearsByYear() {
        let month = ChartSpanAxis.dates(from: Self.date(2026, 9, 1), through: Self.date(2026, 9, 30), calendar: Self.calendar)
        #expect(month.ticks.map(\.value) == [0, 7, 14, 21, 28])

        let year = ChartSpanAxis.dates(from: Self.date(2026, 1, 1), through: Self.date(2026, 12, 31), calendar: Self.calendar)
        #expect(year.ticks.count == 12)
        #expect(year.ticks.map(\.value).prefix(3) == [0, 31, 59])
        #expect(year.ticks.first?.label == "Jan")

        // A window that crosses a year says which year, once, on January.
        let window = ChartSpanAxis.dates(from: Self.date(2025, 10, 1), through: Self.date(2026, 3, 31), calendar: Self.calendar)
        #expect(window.ticks.map(\.label) == ["Oct", "Nov", "Dec", "2026", "Feb", "Mar"])

        let years = ChartSpanAxis.dates(from: Self.date(2021, 1, 1), through: Self.date(2026, 11, 29), calendar: Self.calendar)
        #expect(years.ticks.map(\.label) == ["2021", "2022", "2023", "2024", "2025", "2026"])
    }

    @Test func aSpanIsNeverThinnerThanAMarkNorPastItsLane() {
        let geometry = SpanRowsGeometry(width: 240, rowHeight: 26, barHeight: 10, rows: 2)
        let day = ChartSpanAxis.day
        // Ten minutes of a day is under a point: still drawn.
        let brief = geometry.bar(row: 0, covering: 12...12.17, on: day)
        #expect(brief.width == SpanRowsGeometry.minimumSpan)
        // The last minutes of the day stay inside the lane.
        let late = geometry.bar(row: 1, covering: 23.99...24, on: day)
        #expect(late.maxX <= 240)
        #expect(late.minY == 34)
        #expect(geometry.bar(row: 0, covering: 6...18, on: day) == CGRect(x: 60, y: 8, width: 120, height: 10))
    }

    @Test func aTapNamesTheBarItIsOnOrNearAndAScrubTheNearest() {
        let geometry = SpanRowsGeometry(width: 240, rowHeight: 26, barHeight: 10, rows: 2)
        let bars: [[CGRect?]] = [
            [CGRect(x: 0, y: 8, width: 60, height: 10), CGRect(x: 180, y: 8, width: 60, height: 10)],
            [nil],
        ]
        #expect(geometry.hit(at: CGPoint(x: 30, y: 13), bars: bars, pointer: .tap).map { [$0.row, $0.span] } == [0, 0])
        // Within the slop of the second bar.
        #expect(geometry.hit(at: CGPoint(x: 172, y: 13), bars: bars, pointer: .tap).map { [$0.row, $0.span] } == [0, 1])
        #expect(geometry.hit(at: CGPoint(x: 120, y: 13), bars: bars, pointer: .tap) == nil)
        #expect(geometry.hit(at: CGPoint(x: 120, y: 60), bars: bars, pointer: .tap) == nil)
        // A scrub takes the nearest bar of its row, and holds over a row with none.
        #expect(geometry.hit(at: CGPoint(x: 130, y: 13), bars: bars, pointer: .scrub).map { [$0.row, $0.span] } == [0, 1])
        #expect(geometry.hit(at: CGPoint(x: 130, y: 40), bars: bars, pointer: .scrub) == nil)
    }
}

/// The day heat grid's arithmetic: week columns, the bands a year is cut into at a phone's width, the pages of a
/// longer span, which square a finger is on, and how a value becomes a shade.
struct DayHeatLayoutTests {
    private static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        calendar.locale = Locale(identifier: "en_AU")
        calendar.firstWeekday = 2
        return calendar
    }

    private static func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? .distantPast
    }

    private static func plan(_ year: Int, _ month: Int, _ day: Int, count: Int) -> DayHeatCalendar {
        DayHeatCalendar(start: date(year, month, day), count: count, calendar: calendar)
    }

    @Test func aCalendarKnowsItsLeadingWeekdayItsMonthsAndItsYears() {
        // 1 Jan 2026 is a Thursday: row 3 of a Monday-first week.
        let year = Self.plan(2026, 1, 1, count: 365)
        #expect(year.lead == 3)
        #expect(year.monthStarts.count == 12)
        #expect(year.monthStarts.prefix(3) == [0, 31, 59])
        #expect(year.monthNames.first == "Jan")
        #expect(year.yearStarts == [0])
        #expect(year.weekday(0) == 3)
        #expect(year.weekday(4) == 0)
        // A window opening mid-month: its first piece is the rest of that month.
        let window = Self.plan(2025, 12, 20, count: 30)
        #expect(window.monthStarts == [0, 12])
        #expect(window.yearStarts == [0, 12])
        #expect(window.yearNames == ["2025", "2026"])
        // A Sunday-first calendar puts the same Thursday on row 4.
        var sunday = Self.calendar
        sunday.firstWeekday = 1
        #expect(DayHeatCalendar(start: Self.date(2026, 1, 1), count: 7, calendar: sunday).lead == 4)
    }

    @Test func everyDayOfAYearTakesExactlyOneSlotInItsOwnWeekdayRow() {
        for (year, count) in [(2024, 366), (2025, 365), (2026, 365)] {
            let plan = Self.plan(year, 1, 1, count: count)
            let band = 0..<count
            var seen: Set<[Int]> = []
            for day in band {
                let slot = DayHeatLayout.slot(day, in: band, calendar: plan)
                #expect(slot.weekday == plan.weekday(day))
                #expect(seen.insert([slot.week, slot.weekday]).inserted)
                #expect(DayHeatLayout.day(week: slot.week, weekday: slot.weekday, in: band, calendar: plan) == day)
            }
            #expect((seen.map { $0[0] }.max() ?? -1) + 1 == DayHeatLayout.weekCount(band, calendar: plan))
        }
    }

    @Test func aSlotOutsideTheSpanIsNoDay() {
        // 1 Jan 2026 is a Thursday: Monday to Wednesday of the first week are before the span.
        let plan = Self.plan(2026, 1, 1, count: 6)
        #expect(DayHeatLayout.day(week: 0, weekday: 0, in: 0..<6, calendar: plan) == nil)
        #expect(DayHeatLayout.day(week: 0, weekday: 3, in: 0..<6, calendar: plan) == 0)
        #expect(DayHeatLayout.day(week: 1, weekday: 1, in: 0..<6, calendar: plan) == 5)
        #expect(DayHeatLayout.day(week: 1, weekday: 2, in: 0..<6, calendar: plan) == nil)
        #expect(DayHeatLayout.weekCount(0..<6, calendar: plan) == 2)
    }

    @Test func aWindowAcrossNewYearCountsItsWeeksThroughTheBoundary() {
        // 1 Dec 2025 is a Monday: nine whole weeks to 1 Feb 2026.
        let plan = Self.plan(2025, 12, 1, count: 63)
        #expect(DayHeatLayout.weekCount(0..<63, calendar: plan) == 9)
        let months = DayHeatLayout.monthLabels(0..<63, calendar: plan)
        #expect(months.map(\.name) == ["Dec", "Jan", "Feb"])
        #expect(months.map(\.column) == [0, 4, 8])
    }

    @Test func aYearOrLessIsOnePageAndALongerSpanPagesByCalendarYear() {
        #expect(DayHeatLayout.pages(Self.plan(2026, 1, 1, count: 365)) == [0..<365])
        // A rolling year across December is still one page.
        #expect(DayHeatLayout.pages(Self.plan(2025, 11, 30, count: 365)).count == 1)
        #expect(DayHeatLayout.pages(Self.plan(2026, 1, 1, count: 0)).isEmpty)
        // 1 Jul 2024 through 29 Nov 2026: three pages, the first and the last cut to the span.
        let plan = Self.plan(2024, 7, 1, count: 882)
        let pages = DayHeatLayout.pages(plan)
        #expect(pages == [0..<184, 184..<549, 549..<882])
        #expect(plan.yearNames == ["2024", "2025", "2026"])
    }

    @Test func aYearAtAPhonesWidthIsTwoBandsOfSixWholeMonths() {
        let plan = Self.plan(2026, 1, 1, count: 365)
        let limit = DayHeatLayout.Metrics.maxWeeks(width: 311, labelWidth: 12)
        #expect(limit < 53)
        let bands = DayHeatLayout.bands(0..<365, calendar: plan, maxWeeks: limit)
        #expect(bands == [0..<181, 181..<365])
        #expect(bands.allSatisfy { DayHeatLayout.weekCount($0, calendar: plan) <= limit })
        // Wide enough for the year in one row: one band.
        #expect(DayHeatLayout.bands(0..<365, calendar: plan, maxWeeks: 53).count == 1)
        // Too narrow even for one month's weeks: a month a band, never a month cut in two.
        #expect(DayHeatLayout.bands(0..<365, calendar: plan, maxWeeks: 3).count == 12)
        #expect(DayHeatLayout.bands(0..<0, calendar: plan, maxWeeks: 26).isEmpty)
    }

    @Test func everyBandSharesOneSquareSizeAndAPointFindsItsSlot() {
        let metrics = DayHeatLayout.Metrics(width: 311, weeks: [27, 27], labelWidth: 12, headerHeight: 16)
        #expect(metrics.cell >= DayHeatLayout.Metrics.minimumCell)
        #expect(metrics.gridFrame(band: 0).maxX <= 311)
        #expect(metrics.gridFrame(band: 1).minY == metrics.bandHeight + DayHeatLayout.Metrics.bandSpacing + 16)
        let square = metrics.frame(band: 1, week: 4, weekday: 2)
        let hit = metrics.index(at: CGPoint(x: square.midX, y: square.midY))
        #expect(hit.map { [$0.band, $0.week, $0.weekday] } == [1, 4, 2])
        // A tap in a band's header is no square; a scrub there takes the nearest band's.
        let header = CGPoint(x: square.midX, y: metrics.bandY(1) + 2)
        #expect(metrics.index(at: header) == nil)
        #expect(metrics.index(at: header, nearest: true).map(\.week) == 4)
        // A short span does not blow its squares up into tiles.
        #expect(DayHeatLayout.Metrics(width: 800, weeks: [5], labelWidth: 12, headerHeight: 16).cell == DayHeatLayout.Metrics.maximumCell)
    }

    @Test func nothingAndZeroAreLevelNought() {
        let scale = HeatLevels([1, 2, 3, 4, 5, 6, 7, 8], kind: .quantile)
        #expect(scale.level(nil) == 0)
        #expect(scale.level(0) == 0)
        #expect(scale.level(-3) == 0)
        #expect(scale.level(.nan) == 0)
        #expect(HeatLevels([Double](), kind: .quantile).level(4) == 0)
    }

    @Test func quartilesOfTheValuesPresentCutTheLevels() {
        let scale = HeatLevels([1, 2, 3, 4, 5, 6, 7, 8], kind: .quantile)
        #expect(scale.floors == [1, 3, 5, 7])
        #expect([1, 2, 3, 4, 5, 6, 7, 8].map { scale.level($0) } == [1, 1, 2, 2, 3, 3, 4, 4])
        #expect(scale.peak == 8)
        #expect(scale.least == 1)
    }

    /// The case quarters of the peak get wrong: one enormous day must not wash every ordinary day down to the
    /// palest level.
    @Test func anOutlierDoesNotFlattenTheOrdinaryDays() {
        let ordinary: [Double] = [4_000, 5_000, 6_000, 7_000, 8_000, 9_000, 10_000, 11_000]
        let quantile = HeatLevels(ordinary + [60_000], kind: .quantile)
        #expect(Set(ordinary.map { quantile.level($0) }).count >= 3)
        #expect(quantile.level(60_000) == 4)
        let linear = HeatLevels(ordinary + [60_000], kind: .linear)
        #expect(Set(ordinary.map { linear.level($0) }) == [1])
    }

    @Test func aFewDistinctValuesAlwaysReachTheDarkestLevel() {
        #expect(HeatLevels([1, 1, 1], kind: .quantile).level(1) == 4)
        let two = HeatLevels([1, 2, 1, 2], kind: .quantile)
        let levels: [Int] = [two.level(1), two.level(2)]
        #expect(levels == [2, 4])
        let three = HeatLevels([1, 2, 3], kind: .quantile)
        #expect([1, 2, 3].map { three.level($0) } == [2, 3, 4])
    }

    @Test func linearLevelsAreQuartersOfThePeakRoundedUp() {
        let scale = HeatLevels([1, 8], kind: .linear)
        #expect([1, 2, 3, 4, 5, 6, 7, 8].map { scale.level($0) } == [1, 1, 2, 2, 3, 3, 4, 4])
    }
}

/// The dial, the dumbbell, the band and the deviation columns: where their marks go.
struct ChartMarkLayoutTests {
    @Test func midnightIsAtTheTopAndTheHoursRunClockwise() {
        let centre = CGPoint(x: 100, y: 100)
        #expect(HourDialLayout.boundary(0, count: 24) == PolarMath.top)
        // Just right of twelve o'clock is the first hour; just left of it is the last.
        #expect(HourDialLayout.hour(at: CGPoint(x: 105, y: 20), centre: centre, count: 24) == 0)
        #expect(HourDialLayout.hour(at: CGPoint(x: 95, y: 20), centre: centre, count: 24) == 23)
        // Three o'clock on the face is 06:00.
        #expect(HourDialLayout.hour(at: CGPoint(x: 180, y: 101), centre: centre, count: 24) == 6)
        #expect(HourDialLayout.hour(at: CGPoint(x: 100, y: 180), centre: centre, count: 24) == 12)
        #expect(HourDialLayout.hour(at: centre, centre: centre, count: 24) == nil)
    }

    @Test func aSpokeRunsFromAStubAtTheDaysFloorToTheWholeReachAtItsPeak() {
        #expect(HourDialLayout.length(48, floor: 48, ceiling: 112, reach: 35) == HourDialLayout.stub)
        #expect(HourDialLayout.length(112, floor: 48, ceiling: 112, reach: 35) == 35)
        #expect(HourDialLayout.length(80, floor: 48, ceiling: 112, reach: 35) == HourDialLayout.stub + 16)
        // An hour nothing was measured in, and a flat day, draw the stub: an absence, never a zero.
        #expect(HourDialLayout.length(nil, floor: 48, ceiling: 112, reach: 35) == HourDialLayout.stub)
        #expect(HourDialLayout.length(60, floor: 60, ceiling: 60, reach: 35) == HourDialLayout.stub)
    }

    @Test func twoReadingsThatDifferAreNeverDrawnAsOneDot() {
        let scale = ChartScale(lower: 0, upper: 100, ticks: [])
        let apart = DumbbellLayout.positions(from: 20, to: 80, scale: scale)
        #expect(apart.from == 0.2 && apart.to == 0.8)
        let close = DumbbellLayout.positions(from: 50, to: 51, scale: scale)
        #expect(abs((close.to - close.from) - DumbbellLayout.minimumSeparation) < 1e-9)
        #expect(close.from < close.to)
        // The order survives the push, and it stays on the track at either end.
        let falling = DumbbellLayout.positions(from: 100, to: 99, scale: scale)
        #expect(falling.from > falling.to)
        #expect(falling.from <= 1 && falling.to >= 0)
        // Two equal readings stay on top of each other: that is the answer.
        let equal = DumbbellLayout.positions(from: 40, to: 40, scale: scale)
        #expect(equal.from == equal.to)
    }

    @Test func aGapBreaksTheBandIntoRuns() {
        #expect(RangeBandLayout.runs([true, true, false, true, false, false, true, true, true]) == [0..<2, 3..<4, 6..<9])
        #expect(RangeBandLayout.runs([false, false]).isEmpty)
        #expect(RangeBandLayout.runs([]).isEmpty)
        #expect(RangeBandLayout.runs([true]) == [0..<1])
    }

    @Test func theExtremesAreTheHighestHighAndTheLowestLowOfTheMeasuredBuckets() {
        let extremes = RangeBandLayout.extremes(lows: [51, nil, 48, 52], highs: [60, nil, 59, 70])
        #expect(extremes?.high == 3)
        #expect(extremes?.low == 2)
        #expect(RangeBandLayout.extremes(lows: [51, nil], highs: [60, nil]) == nil)
    }

    @Test func aReadingKeepsItsEndsInOrderAndAGapIsNotMeasured() {
        let swapped = ChartReading("Mon", low: 64, average: 58, high: 52)
        #expect(swapped.low == 52 && swapped.high == 64 && swapped.isMeasured)
        #expect(!ChartReading(gap: "Tue").isMeasured)
        #expect(!ChartReading("Wed", low: .nan, average: 1, high: 2).isMeasured)
    }

    @Test func deviationsAreSharesOfTheMean() {
        let mean = MisotoDeviationChart.mean([8, 10, 12])
        #expect(mean == 10)
        let deviations = MisotoDeviationChart.deviations([8, 10, 12], mean: mean)
        #expect(deviations.map { ($0 * 100).rounded() / 100 } == [-0.2, 0, 0.2])
        // A mean of nothing has no shares to measure in.
        #expect(MisotoDeviationChart.deviations([0, 0], mean: 0) == [0, 0])
        #expect(MisotoDeviationChart.deviations([.nan, 10], mean: 10) == [0, 0])
    }

    @MainActor @Test func everyNewChartBuildsFromEmptyData() {
        _ = MisotoSpanChart(rows: [], axis: .day).body
        _ = MisotoDotStrip([]).body
        _ = MisotoRangeBand([]).body
        _ = MisotoShareChart([], countTitle: "", shareTitle: "").body
        _ = MisotoHourColumns([]).body
        _ = MisotoHourDial([]).body
        _ = MisotoDeviationChart(categories: [], values: []).body
        _ = MisotoDumbbellChart([], from: "", to: "").body
        _ = MisotoHeatGrid(days: [], startingOn: .distantPast).body
    }
}
