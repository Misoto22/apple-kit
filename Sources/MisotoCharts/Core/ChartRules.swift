import CoreGraphics
import Foundation

/// Which axis labels a chart prints at its width, and where. The first and the last always print, so every axis
/// keeps its labelled extremes; between them the labels are thinned to one even stride.
enum AxisLabelPlacement {
    /// The least distance between two labels' centres.
    static let minimumSpacing: CGFloat = 28
    /// The least clear space between two labels' edges.
    static let gap: CGFloat = 6

    struct Placed: Equatable {
        let slot: Int
        /// The label's leading edge.
        let x: CGFloat
    }

    /// The labels to print, left to right, from labels centred at `centres` and `widths` wide, held inside
    /// `0...width` rather than cut at the edge.
    static func place(
        centres: [CGFloat],
        widths: [CGFloat],
        width: CGFloat,
        minimumSpacing: CGFloat = minimumSpacing,
        gap: CGFloat = gap
    ) -> [Placed] {
        guard !centres.isEmpty, centres.count == widths.count, width > 0 else { return [] }
        func origin(_ slot: Int) -> CGFloat {
            min(max(centres[slot] - widths[slot] / 2, 0), max(width - widths[slot], 0))
        }
        let last = centres.count - 1
        let first = Placed(slot: 0, x: origin(0))
        guard last > 0 else { return [first] }
        func clears(_ before: Placed, _ slot: Int) -> Bool {
            origin(slot) >= before.x + widths[before.slot] + gap && centres[slot] - centres[before.slot] >= minimumSpacing
        }
        // The smallest stride at which every label taken clears the one before it: an even rhythm, never a
        // label dropped here and there.
        for stride in 1...last {
            var kept = [first]
            var fits = true
            var slot = stride
            while slot < last {
                guard clears(kept[kept.count - 1], slot) else {
                    fits = false
                    break
                }
                kept.append(Placed(slot: slot, x: origin(slot)))
                slot += stride
            }
            guard fits else { continue }
            // The last label always prints; a label it would run into gives way to it.
            while kept.count > 1, !clears(kept[kept.count - 1], last) { kept.removeLast() }
            guard clears(kept[kept.count - 1], last) else { return [first] }
            return kept + [Placed(slot: last, x: origin(last))]
        }
        return [first]
    }
}

extension AxisLabelPlacement {
    /// The widest a label may print before it is cut: its own share of the row, so four long names are each cut
    /// and all four still print, and never less than `minimum` (a short word at the reader's text size), so
    /// twelve months are left alone.
    static func longestLabel(width: CGFloat, count: Int, minimum: CGFloat = 56) -> CGFloat {
        max(width / CGFloat(max(count, 1)) - gap, minimum)
    }

    /// `label`, or its start and an ellipsis when it measures wider than `limit`.
    static func truncated(_ label: String, to limit: CGFloat, measure: (String) -> CGFloat) -> String {
        guard measure(label) > limit else { return label }
        var kept = Array(label)
        while kept.count > 1 {
            kept.removeLast()
            let candidate = String(kept).trimmingCharacters(in: .whitespaces) + "…"
            if measure(candidate) <= limit { return candidate }
        }
        return String(kept) + "…"
    }
}

/// How a finger on a chart is read. A tap names only the mark it lands on, so a tap on empty ground can clear; a
/// scrub always takes the nearest mark, so the reading never blinks out while the finger moves.
enum ChartPointer: Sendable {
    case tap
    case scrub
}

/// The rules every chart shares once a mark is selected. Pure, so they are tested without a view.
enum ChartSelectionRules {
    /// The share of its own ink an unselected mark keeps while another mark is selected.
    static let dimmed: Double = 0.35

    /// A tap selects what it lands on; a tap on nothing, or on the mark already selected, clears.
    static func afterTap(_ hit: Int?, current: Int?) -> Int? {
        guard let hit, hit != current else { return nil }
        return hit
    }

    /// A scrub moves to the mark under the finger and holds the last one over a gap.
    static func afterScrub(_ hit: Int?, current: Int?) -> Int? {
        hit ?? current
    }

    static func after(_ pointer: ChartPointer, hit: Int?, current: Int?) -> Int? {
        switch pointer {
        case .tap: afterTap(hit, current: current)
        case .scrub: afterScrub(hit, current: current)
        }
    }

    /// The multiplier for a mark's ink: whole while nothing, or this mark, is selected; `dimmed` while another is.
    static func emphasis(_ index: Int, selected: Int?) -> Double {
        guard let selected, selected != index else { return 1 }
        return dimmed
    }

    /// VoiceOver's swipe up or down: the next or previous of `count` marks, starting from either end when nothing
    /// is selected yet, and stopping at the ends rather than wrapping.
    static func step(_ current: Int?, count: Int, forward: Bool) -> Int? {
        guard count > 0 else { return nil }
        guard let current else { return forward ? 0 : count - 1 }
        return min(max(current + (forward ? 1 : -1), 0), count - 1)
    }

    /// A selection that no longer names one of `count` marks, because the data under it changed, reads as none.
    static func valid(_ index: Int?, count: Int) -> Int? {
        guard let index, (0..<count).contains(index) else { return nil }
        return index
    }

    /// Where a callout `textWidth` wide starts so its centre sits over `anchor` of `span`, held inside the span.
    static func calloutOrigin(textWidth: CGFloat, anchor: CGFloat, span: ClosedRange<CGFloat>) -> CGFloat {
        let centre = span.lowerBound + anchor * (span.upperBound - span.lowerBound)
        return min(max(centre - textWidth / 2, span.lowerBound), max(span.upperBound - textWidth, span.lowerBound))
    }
}

/// How a chart's marks arrive one after another inside a single 0-to-1 progress.
enum ChartStagger {
    /// The share of the whole arrival given over to the marks starting one after another.
    static let window: Double = 0.4

    /// The progress of mark `index` of `count` when the chart as a whole stands at `progress`: the first mark
    /// starts at once, the last starts `window` in, and every mark is whole when the chart is.
    static func local(_ progress: Double, index: Int, count: Int) -> Double {
        let progress = min(max(progress, 0), 1)
        guard count > 1 else { return progress }
        let delay = window * Double(min(max(index, 0), count - 1)) / Double(count - 1)
        return min(max((progress - delay) / (1 - window), 0), 1)
    }
}

/// The cells of a heat grid: where each one sits at a width, which cell a finger is on, and which shade a value
/// takes.
struct HeatGridLayout: Equatable, Sendable {
    let columns: Int
    let rows: Int
    /// The width the cells may fill.
    let width: CGFloat
    let gap: CGFloat
    /// The largest a cell is drawn, so a short grid on a wide screen is not a row of slabs.
    var maximumCell: CGFloat = 28

    var cell: CGFloat {
        guard columns > 0 else { return 0 }
        let fitted = (width - gap * CGFloat(columns - 1)) / CGFloat(columns)
        return max(min(fitted, maximumCell), 1)
    }

    var size: CGSize {
        CGSize(
            width: CGFloat(columns) * cell + CGFloat(max(columns - 1, 0)) * gap,
            height: CGFloat(rows) * cell + CGFloat(max(rows - 1, 0)) * gap
        )
    }

    func rect(column: Int, row: Int) -> CGRect {
        CGRect(x: CGFloat(column) * (cell + gap), y: CGFloat(row) * (cell + gap), width: cell, height: cell)
    }

    /// The cell under `point`, a gap counting for the cell before it; nil outside the grid.
    func cell(at point: CGPoint, clamped: Bool) -> (column: Int, row: Int)? {
        guard columns > 0, rows > 0, cell > 0 else { return nil }
        let inside = point.x >= 0 && point.y >= 0 && point.x <= size.width && point.y <= size.height
        guard inside || clamped else { return nil }
        let column = min(max(Int(point.x / (cell + gap)), 0), columns - 1)
        let row = min(max(Int(point.y / (cell + gap)), 0), rows - 1)
        return (column, row)
    }

    /// The column and row of day `index` in a calendar whose first day falls on row `offset` (0...6).
    static func calendarCell(_ index: Int, offset: Int) -> (column: Int, row: Int) {
        let slot = index + offset
        return (slot / 7, slot % 7)
    }

    /// The weeks a calendar of `count` days starting on row `offset` runs over.
    static func calendarColumns(count: Int, offset: Int) -> Int {
        count > 0 ? (count + offset + 6) / 7 : 0
    }

    /// The shade of `value` on a scale of `levels` steps up to `maximum`: 0 is empty, `levels` the strongest.
    /// Any value above nothing takes at least the first shade, so a small reading is not drawn as none.
    static func level(_ value: Double?, maximum: Double, levels: Int = 4) -> Int {
        guard let value, value.isFinite, value > 0, maximum > 0 else { return 0 }
        return min(max(Int((value / maximum * Double(levels)).rounded(.up)), 1), levels)
    }
}

/// Where a range's two ends, and its marker, land on a shared track.
enum RangeLayout {
    /// The x of `value` on a track `width` wide over `scale`, held inside the track.
    static func x(_ value: Double, scale: ChartScale, width: CGFloat) -> CGFloat {
        CGFloat(min(max(scale.fraction(value), 0), 1)) * width
    }

    /// The bar between a range's ends, never thinner than `minimum` so a range of no width is still a mark.
    static func span(low: Double, high: Double, scale: ChartScale, width: CGFloat, minimum: CGFloat) -> ClosedRange<CGFloat> {
        let from = x(low, scale: scale, width: width)
        let to = x(high, scale: scale, width: width)
        guard to - from < minimum else { return from...to }
        let middle = (from + to) / 2
        let start = min(max(middle - minimum / 2, 0), max(width - minimum, 0))
        return start...(start + minimum)
    }
}

/// The segments of a proportion strip at one width.
enum StripLayout {
    /// The x extent of each segment across `width`, with `gap` between neighbours. Segments of nothing take no
    /// width and no gap.
    static func segments(_ values: [Double], width: CGFloat, gap: CGFloat) -> [ClosedRange<CGFloat>?] {
        let clean = values.map { $0.isFinite ? max($0, 0) : 0 }
        let total = clean.reduce(0, +)
        let drawn = clean.filter { $0 > 0 }.count
        guard total > 0, width > 0 else { return clean.map { _ in nil } }
        let room = max(width - gap * CGFloat(max(drawn - 1, 0)), 0)
        var x: CGFloat = 0
        return clean.map { value in
            guard value > 0 else { return nil }
            let end = x + CGFloat(value / total) * room
            defer { x = end + gap }
            return x...end
        }
    }

    /// The segment under `x`; a gap belongs to the segment before it.
    static func index(at x: CGFloat, segments: [ClosedRange<CGFloat>?], clamped: Bool) -> Int? {
        let drawn = segments.enumerated().compactMap { index, range in range.map { (index, $0) } }
        guard let first = drawn.first, let last = drawn.last else { return nil }
        if x < first.1.lowerBound { return clamped ? first.0 : nil }
        if x > last.1.upperBound { return clamped ? last.0 : nil }
        return drawn.last { $0.1.lowerBound <= x }?.0
    }
}
