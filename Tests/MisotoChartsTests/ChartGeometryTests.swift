import CoreGraphics
import SwiftUI
import Testing
@testable import MisotoCharts

struct ChartScaleTests {
    @Test func niceScaleRoundsItsBoundsAndIncludesZero() {
        let scale = ChartScale.nice([3, 47, 91])
        #expect(scale.lower == 0)
        #expect(scale.upper == 100)
        #expect(scale.ticks == [0, 50, 100])
    }

    @Test func niceScaleHoldsNegativeValuesAndKeepsZeroOnATick() {
        let scale = ChartScale.nice([-12, 30])
        #expect(scale.lower <= -12)
        #expect(scale.upper >= 30)
        #expect(scale.ticks.contains(0))
    }

    @Test func scaleWithoutZeroHugsTheData() {
        let scale = ChartScale.nice([58, 84], includesZero: false)
        #expect(scale.lower == 50)
        #expect(scale.upper == 90)
        #expect(scale.ticks == [50, 60, 70, 80, 90])
    }

    @Test func emptyAndFlatSeriesStillGetAScaleWithWidth() {
        #expect(ChartScale.nice([]).upper > ChartScale.nice([]).lower)
        #expect(ChartScale.nice([0, 0]).upper == 1)
        let flat = ChartScale.nice([42, 42], includesZero: false)
        #expect(flat.lower < 42 && flat.upper > 42)
    }

    @Test func ticksPrintWithoutBinaryDust() {
        let scale = ChartScale.nice([0.1, 0.3], includesZero: true)
        #expect(scale.ticks == [0, 0.1, 0.2, 0.3])
    }

    @Test func niceStepIsOneTwoOrFiveTimesAPowerOfTen() {
        #expect(ChartScale.niceStep(0.7) == 1)
        #expect(ChartScale.niceStep(1.2) == 2)
        #expect(ChartScale.niceStep(23) == 50)
        #expect(abs(ChartScale.niceStep(0.03) - 0.05) < 1e-12)
        #expect(ChartScale.niceStep(0) == 1)
    }

    @Test func fractionAndPositionRunFromTheBaselineUp() {
        let scale = ChartScale(lower: 0, upper: 100, ticks: [])
        let rect = CGRect(x: 10, y: 20, width: 200, height: 100)
        #expect(scale.fraction(25) == 0.25)
        #expect(scale.y(0, in: rect) == 120)
        #expect(scale.y(100, in: rect) == 20)
        #expect(scale.x(50, in: rect) == 110)
    }

    @Test func bandSlotsCentreEachMarkInItsBand() {
        #expect(ChartSlots.bands.centre(0, count: 4, width: 200) == 25)
        #expect(ChartSlots.bands.centre(3, count: 4, width: 200) == 175)
        #expect(ChartSlots.bands.index(at: 60, count: 4, width: 200, clamped: false) == 1)
        #expect(ChartSlots.bands.index(at: 200, count: 4, width: 200, clamped: false) == 3)
    }

    @Test func edgeSlotsRunFromEdgeToEdgeAndTakeTheNearestPoint() {
        #expect(ChartSlots.edges.centre(0, count: 5, width: 200) == 0)
        #expect(ChartSlots.edges.centre(4, count: 5, width: 200) == 200)
        #expect(ChartSlots.edges.centre(0, count: 1, width: 200) == 100)
        #expect(ChartSlots.edges.index(at: 70, count: 5, width: 200, clamped: false) == 1)
        #expect(ChartSlots.edges.index(at: 80, count: 5, width: 200, clamped: false) == 2)
    }

    @Test func aTapOutsideThePlotIsNoMarkButAScrubClamps() {
        #expect(ChartSlots.bands.index(at: -5, count: 4, width: 200, clamped: false) == nil)
        #expect(ChartSlots.bands.index(at: -5, count: 4, width: 200, clamped: true) == 0)
        #expect(ChartSlots.bands.index(at: 260, count: 4, width: 200, clamped: true) == 3)
        #expect(ChartSlots.bands.index(at: 10, count: 0, width: 200, clamped: true) == nil)
    }
}

struct BarLayoutTests {
    private let rect = CGRect(x: 0, y: 0, width: 300, height: 100)

    @Test func groupedBarsSitSideBySideInsideTheirBand() {
        let scale = ChartScale(lower: 0, upper: 100, ticks: [])
        let marks = BarLayout.vertical(values: [[50, 100, 0], [25, 75, 10]], arrangement: .grouped, scale: scale, in: rect)
        #expect(marks.count == 6)
        let first = marks.filter { $0.category == 0 }
        #expect(first[0].rect.maxX < first[1].rect.minX)
        #expect(first[0].rect.minX >= 0 && first[1].rect.maxX <= 100)
        // The pair is centred on its band.
        #expect(abs((first[0].rect.minX + first[1].rect.maxX) / 2 - 50) < 0.001)
        #expect(first[0].rect.height == 50)
        #expect(first[0].rect.maxY == 100)
        #expect(first[1].rect.height == 25)
    }

    @Test func aBarIsNeverWiderThanTheCap() {
        let scale = ChartScale(lower: 0, upper: 10, ticks: [])
        let marks = BarLayout.vertical(values: [[5]], arrangement: .grouped, scale: scale, in: rect)
        #expect(marks[0].rect.width == BarLayout.maximumBarWidth)
        #expect(abs(marks[0].rect.midX - 150) < 0.001)
    }

    @Test func negativeBarsHangBelowTheZeroLine() {
        let scale = ChartScale(lower: -50, upper: 50, ticks: [])
        let marks = BarLayout.vertical(values: [[25, -25]], arrangement: .grouped, scale: scale, in: rect)
        #expect(marks[0].rect.maxY == 50)
        #expect(marks[0].rect.minY == 25)
        #expect(marks[1].rect.minY == 50)
        #expect(marks[1].rect.maxY == 75)
    }

    @Test func stackedBarsStandOnOneAnotherAndOnlyTheTopIsOuter() {
        let scale = ChartScale(lower: 0, upper: 100, ticks: [])
        let marks = BarLayout.vertical(values: [[30], [20], [0]], arrangement: .stacked, scale: scale, in: rect)
        #expect(marks[0].rect.maxY == 100)
        #expect(marks[0].rect.minY == 70)
        #expect(marks[1].rect.maxY == 70)
        #expect(marks[1].rect.minY == 50)
        #expect(marks.map(\.isOuter) == [false, true, false])
        #expect(BarLayout.stackTotals([[30, 5], [20, 5], [0, 1]]) == [50, 11])
    }

    @Test func percentBarsFillThePlotWhateverTheirTotal() {
        let marks = BarLayout.vertical(values: [[1, 30], [3, 10]], arrangement: .percent, scale: .unit, in: rect)
        let first = marks.filter { $0.category == 0 }
        #expect(first[0].rect.height == 25)
        #expect(first[1].rect.height == 75)
        #expect(first[1].rect.minY == 0)
        #expect(BarLayout.shares([[0], [0]]) == [[0], [0]])
    }

    @Test func raggedSeriesReadMissingValuesAsNothing() {
        let scale = ChartScale(lower: 0, upper: 10, ticks: [])
        let marks = BarLayout.vertical(values: [[5, 5], [5]], arrangement: .grouped, scale: scale, in: rect)
        #expect(marks.count == 4)
        #expect(marks.last?.rect.height == 0)
    }

    @Test func aBarGrowsAwayFromItsBaseline() {
        let up = BarLayout.grown(CGRect(x: 0, y: 20, width: 10, height: 80), fromY: 100, progress: 0.5)
        #expect(up == CGRect(x: 0, y: 60, width: 10, height: 40))
        let down = BarLayout.grown(CGRect(x: 0, y: 100, width: 10, height: 40), fromY: 100, progress: 0.5)
        #expect(down == CGRect(x: 0, y: 100, width: 10, height: 20))
        #expect(BarLayout.grown(up, fromY: 100, progress: 0).height == 0)
    }
}

struct ChartPathTests {
    @Test func pointsFollowTheScaleAndTheSlots() {
        let scale = ChartScale(lower: 0, upper: 10, ticks: [])
        let rect = CGRect(x: 0, y: 0, width: 100, height: 50)
        let points = ChartPath.points([0, 10, 5], scale: scale, slots: .edges, in: rect)
        #expect(points == [CGPoint(x: 0, y: 50), CGPoint(x: 50, y: 0), CGPoint(x: 100, y: 25)])
    }

    @Test func aSmoothLineNeverLeavesTheRangeOfItsPoints() {
        let points = [CGPoint(x: 0, y: 50), CGPoint(x: 10, y: 50), CGPoint(x: 20, y: 0), CGPoint(x: 30, y: 0), CGPoint(x: 40, y: 30)]
        let box = ChartPath.line(points, interpolation: .smooth).boundingRect
        #expect(box.minY >= -0.001)
        #expect(box.maxY <= 50.001)
        // A flat stretch and a turning point both have a level tangent.
        let tangents = ChartPath.monotoneTangents(points)
        #expect(tangents[0] == 0 && tangents[1] == 0 && tangents[2] == 0 && tangents[3] == 0)
    }

    @Test func curvatureRunsFromAStraightLineToTheFullCurveAndNeverOvershoots() {
        let points = [CGPoint(x: 0, y: 40), CGPoint(x: 10, y: 0), CGPoint(x: 20, y: 30), CGPoint(x: 30, y: 10)]
        let straight = ChartPath.line(points, interpolation: .linear).strokedPath(.init(lineWidth: 1))
        let flat = ChartPath.line(points, interpolation: .curved(0)).strokedPath(.init(lineWidth: 1))
        #expect(flat.boundingRect == straight.boundingRect)
        // Halfway along the first segment a straight line passes through (5, 20); the curves bow away from it,
        // the fuller the further.
        #expect(flat.contains(CGPoint(x: 5, y: 20)))
        #expect(!ChartPath.line(points, interpolation: .smooth).strokedPath(.init(lineWidth: 1)).contains(CGPoint(x: 5, y: 20)))
        for bend in [0.25, 0.5, 1.0, 4.0] {
            let box = ChartPath.line(points, interpolation: .curved(bend)).boundingRect
            #expect(box.minY >= -0.001 && box.maxY <= 40.001)
        }
        #expect(ChartInterpolation.smooth == .curved(1))
        #expect(ChartInterpolation.soft == .curved(0.5))
    }

    @Test func aSteppedLineChangesValueHalfwayBetweenTwoPoints() {
        let path = ChartPath.line([CGPoint(x: 0, y: 10), CGPoint(x: 20, y: 30)], interpolation: .stepped)
        let stroked = path.strokedPath(.init(lineWidth: 2))
        #expect(stroked.contains(CGPoint(x: 5, y: 10)))
        #expect(stroked.contains(CGPoint(x: 10, y: 20)))
        #expect(stroked.contains(CGPoint(x: 15, y: 30)))
        #expect(!stroked.contains(CGPoint(x: 5, y: 20)))
    }

    @Test func anAreaClosesOnItsBaselineAndABandOnItsLowerLine() {
        let top = [CGPoint(x: 0, y: 10), CGPoint(x: 20, y: 10)]
        let area = ChartPath.area(top, baseline: 40, interpolation: .linear)
        #expect(area.boundingRect == CGRect(x: 0, y: 10, width: 20, height: 30))
        let band = ChartPath.band(top: top, bottom: [CGPoint(x: 0, y: 20), CGPoint(x: 20, y: 25)], interpolation: .linear)
        #expect(band.contains(CGPoint(x: 10, y: 15)))
        #expect(!band.contains(CGPoint(x: 10, y: 30)))
        #expect(ChartPath.line([], interpolation: .smooth).isEmpty)
    }
}

struct PolarMathTests {
    private let centre = CGPoint(x: 100, y: 100)

    @Test func slicesShareTheSweepByValueFromTwelveOClock() {
        let slices = PolarMath.slices([1, 1, 2])
        #expect(slices.count == 3)
        #expect(abs(slices[0].lowerBound - PolarMath.top) < 1e-9)
        #expect(abs((slices[0].upperBound - slices[0].lowerBound) - .pi / 2) < 1e-9)
        #expect(abs((slices[2].upperBound - slices[2].lowerBound) - .pi) < 1e-9)
        #expect(abs(slices[2].upperBound - (PolarMath.top + 2 * .pi)) < 1e-9)
    }

    @Test func nothingToShareGivesNoSlicesAndBadValuesTakeNoAngle() {
        #expect(PolarMath.slices([0, 0]).isEmpty)
        #expect(PolarMath.slices([]).isEmpty)
        let slices = PolarMath.slices([-5, .nan, 4])
        #expect(slices[0].lowerBound == slices[0].upperBound)
        #expect(slices[1].lowerBound == slices[1].upperBound)
    }

    @Test func aPointFindsItsSliceByAngleAndRing() {
        let slices = PolarMath.slices([1, 1, 1, 1])
        // Just right of twelve o'clock, on the ring: the first quarter.
        #expect(PolarMath.slice(at: CGPoint(x: 110, y: 20), centre: centre, inner: 50, outer: 90, slices: slices) == 0)
        // Just left of six o'clock, going clockwise: the third quarter.
        #expect(PolarMath.slice(at: CGPoint(x: 90, y: 170), centre: centre, inner: 50, outer: 90, slices: slices) == 2)
        // In the hole and outside the ring: nothing.
        #expect(PolarMath.slice(at: CGPoint(x: 105, y: 95), centre: centre, inner: 50, outer: 90, slices: slices) == nil)
        #expect(PolarMath.slice(at: CGPoint(x: 100, y: 0), centre: centre, inner: 50, outer: 90, slices: slices) == nil)
    }

    @Test func aSectorKeepsClearOfItsNeighboursAndVanishesWhenTooThin() {
        let quarter = PolarMath.top...(PolarMath.top + .pi / 2)
        let path = PolarMath.sector(centre: centre, inner: 40, outer: 80, angles: quarter, inset: 4)
        let box = path.boundingRect
        #expect(box.minX >= 100 && box.maxY <= 100)
        #expect(box.maxX <= 176.001)
        let thin = PolarMath.top...(PolarMath.top + 0.01)
        #expect(PolarMath.sector(centre: centre, inner: 40, outer: 80, angles: thin, inset: 4).isEmpty)
    }

    @Test func radarVerticesStandOnTheirSpokesAtTheirShare() {
        let points = PolarMath.polygon([1, 0.5, 0, 2], centre: centre, radius: 50)
        #expect(abs(points[0].x - 100) < 1e-9 && abs(points[0].y - 50) < 1e-9)
        #expect(abs(points[1].x - 125) < 1e-9 && abs(points[1].y - 100) < 1e-9)
        #expect(abs(points[2].x - 100) < 1e-9 && abs(points[2].y - 100) < 1e-9)
        // A share past the outer ring is held on it.
        #expect(abs(points[3].x - 50) < 1e-9)
    }

    @Test func aPointFindsTheNearestSpoke() {
        #expect(PolarMath.spokeIndex(at: CGPoint(x: 101, y: 10), centre: centre, count: 6) == 0)
        #expect(PolarMath.spokeIndex(at: CGPoint(x: 99, y: 10), centre: centre, count: 6) == 0)
        #expect(PolarMath.spokeIndex(at: CGPoint(x: 100, y: 190), centre: centre, count: 6) == 3)
        #expect(PolarMath.spokeIndex(at: centre, centre: centre, count: 6) == nil)
    }

    @Test func concentricRingsFillFromTheOutsideInAndAPointFindsItsRing() {
        let thickness = PolarMath.ringThickness(count: 3, outer: 90, hole: 0.4, gap: 3)
        #expect(thickness == 16)
        #expect(PolarMath.ringRadius(0, outer: 90, thickness: 16, gap: 3) == 82)
        #expect(PolarMath.ringRadius(2, outer: 90, thickness: 16, gap: 3) == 44)
        func ring(_ distance: CGFloat) -> Int? {
            PolarMath.ringIndex(at: CGPoint(x: 100 + distance, y: 100), centre: centre, outer: 90, thickness: 16, gap: 3, count: 3)
        }
        #expect(ring(85) == 0)
        #expect(ring(60) == 1)
        #expect(ring(40) == 2)
        #expect(ring(20) == nil)
        #expect(ring(95) == nil)
    }

    @Test @MainActor func aGaugeFillsByItsShareOfTheRange() {
        #expect(MisotoGauge.fraction(80, in: 40...120) == 0.5)
        #expect(MisotoGauge.fraction(10, in: 40...120) == 0)
        #expect(MisotoGauge.fraction(500, in: 40...120) == 1)
        #expect(MisotoGauge.fraction(.nan, in: 0...1) == 0)
    }
}
