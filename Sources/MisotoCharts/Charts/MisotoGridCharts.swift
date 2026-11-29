import MisotoMotion
import MisotoTheme
import SwiftUI

/// How a heat grid's cells are arranged.
public enum ChartHeatLayout: Sendable, Hashable {
    /// Consecutive days as columns of weeks, a row per weekday: a contribution calendar.
    case calendar
    /// Named rows over named columns: hours by weekday, categories by month.
    case matrix
}

/// Intensity over a grid of cells, each shaded on a stepped scale printed beneath: a year of days, a week of
/// hours.
///
/// A calendar fits a year at a phone's width: fifty-three week columns across a card are 5 pt squares, so the
/// span is cut into bands of whole months (January to June over July to December), each square large enough to
/// tap. More than a year pages by calendar year, opening on the latest, with one shade scale across every page
/// so two years compare. Today is ringed, and the days after it are outlines.
///
/// The cells arrive column by column and leave the same way. A tap or a scrub names one cell and its value on
/// the line above.
public struct MisotoHeatGrid: View {
    private struct Cell {
        let column: Int
        let row: Int
        let label: String
        let value: Double?
        /// What the cell carries inside it, when the matrix prints its names there.
        var text: String?
    }

    public let layout: ChartHeatLayout
    private let cells: [Cell]
    private let columns: Int
    private let rows: Int
    private let rowLabels: [String]
    /// The columns that carry a label above them, and the label.
    private let columnLabels: [(column: Int, text: String)]
    private let color: Color?
    private let format: ChartValueFormat
    private let title: String?
    private let scale: ChartHeatScale
    /// The calendar's days, when the grid is one.
    private let days: DayHeatCalendar?
    /// Today as a day of the calendar; nil when no day is marked.
    private let today: Int?
    private let external: Binding<Int?>?
    private let opening: ChartHeatPage
    private let readingPlacement: ChartHeatReading
    private let centresShortSpan: Bool
    private let countsFromZero: Bool
    /// Whether the matrix prints its names inside its cells, and rings its highest cell.
    private let labelsInside: Bool
    private let marksPeak: Bool

    @ChartSelectionState private var selected: Int?
    @Environment(\.misotoTheme) private var theme
    @Environment(\.chartPalette) private var palette
    @ReduceMotion private var reduceMotion

    /// A calendar: `values` are consecutive days from `start`, nil for a day with no reading.
    ///
    /// - Parameters:
    ///   - calendar: Decides the first day of the week (the top row), the month names and the day labels.
    ///   - today: The day ringed as today. Days after it have not happened: they are drawn as outlines, take no
    ///     part in the scale and cannot be selected.
    ///   - scale: How the shade is cut into steps. The default cuts at the quartiles of the values present, so
    ///     one exceptional day does not wash the rest of the year out.
    ///   - opening: The page a span of more than a year opens on: the latest year, the busiest, or one named.
    ///   - reading: Where the selected day and its value are printed: on a line reserved above the grid, or
    ///     in the legend's place under it with no line reserved.
    ///   - centersShortSpan: Centres a span too short to fill its container instead of leaving it against the
    ///     leading edge, with its legend under it, and lets a span of eight weeks or fewer take squares up to
    ///     24 pt: a month is five columns, and at 18 pt it is a stamp in a card.
    ///   - countsFromZero: The values are counts, whose scale starts at nothing (plays, purchases): the legend
    ///     leads with the empty shade and prints 0 at its low end, and `.busiest` weighs a year by its total.
    ///     Off (a rate, whose days are measured or not), the legend runs from the least reading and `.busiest`
    ///     weighs a year by its measured days.
    ///   - title: What VoiceOver calls the chart. It is spoken, not drawn.
    ///   - selection: The selected day, counted from `start`.
    public init(
        days values: [Double?],
        startingOn start: Date,
        calendar: Calendar = .current,
        today: Date? = nil,
        scale: ChartHeatScale = .quantile,
        opening: ChartHeatPage = .latest,
        reading: ChartHeatReading = .above,
        centersShortSpan: Bool = false,
        countsFromZero: Bool = false,
        color: Color? = nil,
        format: ChartValueFormat = .number,
        title: String? = nil,
        selection: Binding<Int?>? = nil
    ) {
        let first = calendar.startOfDay(for: start)
        let offset = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        let dayFormat = Date.FormatStyle(date: .abbreviated, time: .omitted, locale: calendar.locale ?? .current, calendar: calendar)
        var cells: [Cell] = []
        var months: [(column: Int, text: String)] = []
        for index in values.indices {
            guard let date = calendar.date(byAdding: .day, value: index, to: first) else { continue }
            let place = HeatGridLayout.calendarCell(index, offset: offset)
            cells.append(Cell(column: place.column, row: place.row, label: date.formatted(dayFormat), value: values[index]))
            // A month is named over the column its first day falls in.
            if calendar.component(.day, from: date) == 1 || index == 0 {
                let name = calendar.shortMonthSymbols[calendar.component(.month, from: date) - 1]
                if months.last?.column != place.column { months.append((place.column, name)) }
            }
        }
        let symbols = calendar.veryShortWeekdaySymbols
        self.layout = .calendar
        self.cells = cells
        self.columns = HeatGridLayout.calendarColumns(count: values.count, offset: offset)
        self.rows = 7
        // Every other weekday is named; seven names beside seven small cells would crowd them.
        self.rowLabels = (0..<7).map { $0 % 2 == 0 ? symbols[($0 + calendar.firstWeekday - 1) % 7] : "" }
        self.columnLabels = months
        self.color = color
        self.format = format
        self.title = title
        self.scale = scale
        self.days = DayHeatCalendar(start: first, count: values.count, calendar: calendar)
        self.today = today.flatMap { calendar.dateComponents([.day], from: first, to: calendar.startOfDay(for: $0)).day }
        self.opening = opening
        self.readingPlacement = reading
        self.centresShortSpan = centersShortSpan
        self.countsFromZero = countsFromZero
        self.labelsInside = false
        self.marksPeak = false
        self.external = selection
        self._selected = ChartSelectionState(selection)
    }

    /// A matrix: `values[row][column]`, nil for a cell with no reading.
    ///
    /// - Parameters:
    ///   - rows: The row names beside the grid. A matrix whose rows are all unnamed (`[""]`: one strip of
    ///     twelve months) has no gutter for them.
    ///   - cellLabels: What each cell carries inside it, `cellLabels[row][column]`: the month's initial in a
    ///     strip of twelve months. With it the column names are not printed above the grid: they stay the
    ///     cells' names in the callout and to VoiceOver ("August"), and the cell says the short form ("A").
    ///   - marksPeak: Rings the cell with the highest value in the palette's accent.
    public init(
        rows: [String],
        columns: [String],
        values: [[Double?]],
        cellLabels: [[String]]? = nil,
        marksPeak: Bool = false,
        scale: ChartHeatScale = .linear,
        color: Color? = nil,
        format: ChartValueFormat = .number,
        title: String? = nil,
        selection: Binding<Int?>? = nil
    ) {
        var cells: [Cell] = []
        for row in rows.indices {
            for column in columns.indices {
                let value = values.indices.contains(row) && values[row].indices.contains(column) ? values[row][column] : nil
                let text = cellLabels.flatMap { $0.indices.contains(row) && $0[row].indices.contains(column) ? $0[row][column] : nil }
                // An unnamed row adds nothing to its cells' names.
                let label = [rows[row], columns[column]].filter { !$0.isEmpty }.joined(separator: " ")
                cells.append(Cell(column: column, row: row, label: label, value: value, text: text))
            }
        }
        self.layout = .matrix
        self.cells = cells
        self.columns = columns.count
        self.rows = rows.count
        self.rowLabels = rows
        self.columnLabels = columns.indices.map { ($0, columns[$0]) }
        self.color = color
        self.format = format
        self.title = title
        self.scale = scale
        self.days = nil
        self.today = nil
        self.opening = .latest
        self.readingPlacement = .above
        self.centresShortSpan = false
        self.countsFromZero = false
        self.labelsInside = cellLabels != nil
        self.marksPeak = marksPeak
        self.external = selection
        self._selected = ChartSelectionState(selection)
    }

    private var current: Int? { ChartSelectionRules.valid(selected, count: cells.count) }
    private var levels: HeatLevels { HeatLevels(cells.compactMap(\.value), kind: scale) }

    private func reading(_ index: Int) -> String {
        ChartCallout.line(cells[index].label, cells[index].value.map { format($0) } ?? "–")
    }

    private func grid(width: CGFloat) -> HeatGridLayout {
        HeatGridLayout(columns: columns, rows: rows, width: width, gap: ChartMetrics.cellGap)
    }

    public var body: some View {
        if let days {
            DayHeatBoard(
                plan: days,
                labels: cells.map(\.label),
                values: cells.map(\.value),
                today: today,
                scale: scale,
                weekdays: (0..<7).map { rowLabels.indices.contains($0) ? rowLabels[$0] : "" },
                color: color,
                format: format,
                title: title,
                opening: opening,
                readingPlacement: readingPlacement,
                centresShortSpan: centresShortSpan,
                countsFromZero: countsFromZero,
                selection: external
            )
            // The whole board is laid out by the width: its gutters and headers are measured at the size its
            // labels are drawn at.
            .dynamicTypeSize(...ChartMetrics.geometryTextCeiling)
        } else {
            matrix
        }
    }

    private var matrix: some View {
        let ink = ChartInk(theme: theme, palette: palette)
        let tint = ink.series(0, explicit: color)
        let live = cells.map { $0.value ?? 0 }
        let levels = levels
        let anchor: CGFloat = current.map { (CGFloat(cells[$0].column) + 0.5) / CGFloat(max(columns, 1)) } ?? 0.5
        return VStack(alignment: .leading, spacing: theme.spacing.xs) {
            ChartCallout(text: current.map(reading), anchor: anchor)
            VStack(alignment: .leading, spacing: theme.spacing.xs) {
                if !labelsInside {
                    HStack(spacing: theme.spacing.xs) {
                        // The same column the row names take, so the column names start where the cells do.
                        if namesRows { HeatRowLabels(labels: rowLabels, rows: rows).frame(height: 0).hidden() }
                        HeatColumnLabels(labels: columnLabels, columns: columns)
                            .frame(maxWidth: widestGrid)
                    }
                }
                HStack(spacing: theme.spacing.xs) {
                    if namesRows { HeatRowLabels(labels: rowLabels, rows: rows) }
                    HeatGridSizing(columns: columns, rows: rows) {
                    ChartEntrance { progress in
                        AnimatedValues([live]) { values in
                            Canvas { context, size in
                                draw(context, size: size, values: values.first ?? [], levels: levels, tint: tint, ink: ink, progress: progress)
                            }
                        }
                        .chartDataAnimation([live], reduceMotion: reduceMotion)
                    }
                    .overlay {
                        GeometryReader { proxy in
                            Color.clear.chartPointer { point, pointer in
                                let place = grid(width: proxy.size.width).cell(at: point, clamped: pointer == .scrub)
                                let hit = place.flatMap { place in
                                    cells.firstIndex { $0.column == place.column && $0.row == place.row }
                                }
                                _selected.set(ChartSelectionRules.after(pointer, hit: hit, current: current), by: pointer)
                            }
                        }
                    }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .dynamicTypeSize(...ChartMetrics.geometryTextCeiling)
            HeatScale(low: 0, high: levels.peak, tint: tint, format: format)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .chartSelectionHaptic(_selected.taps)
        .chartAccessibility(
            ChartDescription(title: title, categories: cells.map(\.label), values: cells.map(\.value), format: format),
            reading: current.map(reading),
            count: cells.count,
            selection: { current },
            select: { selected = $0 }
        )
    }

    /// Whether any row has a name to print beside it.
    private var namesRows: Bool { rowLabels.contains { !$0.isEmpty } }

    /// The cell with the highest value, when the cells differ and it is to be ringed.
    private var peak: Int? {
        guard marksPeak else { return nil }
        let measured = cells.indices.compactMap { index in cells[index].value.flatMap { $0.isFinite ? (index: index, value: $0) : nil } }
        guard let high = measured.max(by: { $0.value < $1.value }), high.value > 0,
              measured.count == 1 || high.value > (measured.map(\.value).min() ?? 0)
        else { return nil }
        return high.index
    }

    /// The grid at its largest cell: past this width the cells stop growing.
    private var widestGrid: CGFloat {
        let layout = HeatGridLayout(columns: columns, rows: rows, width: .infinity, gap: ChartMetrics.cellGap)
        return CGFloat(columns) * (layout.maximumCell + ChartMetrics.cellGap) - ChartMetrics.cellGap
    }

    private func draw(
        _ context: GraphicsContext,
        size: CGSize,
        values: [Double],
        levels: HeatLevels,
        tint: Color,
        ink: ChartInk,
        progress: CGFloat
    ) {
        let layout = grid(width: size.width)
        let radius = min(theme.radii.small / 2, layout.cell / 4)
        let peak = peak
        for (index, cell) in cells.enumerated() {
            defer {
                if let text = cell.text, !text.isEmpty {
                    // The name inside its cell: on the two darkest shades it turns to the colour that reads
                    // on the tint.
                    let level = cell.value == nil || !values.indices.contains(index) ? 0 : levels.level(values[index])
                    let rect = layout.rect(column: cell.column, row: cell.row)
                    context.label(
                        text,
                        at: CGPoint(x: rect.midX, y: rect.midY),
                        anchor: .center,
                        font: ink.labelFont,
                        color: level >= 3 && progress >= 1 ? theme.colors.onAccent : ink.label
                    )
                }
            }
            let rect = layout.rect(column: cell.column, row: cell.row)
            let path = Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
            // The other cells keep their shade while one is selected: the shade is the data, and a grid of
            // faded cells could no longer be read against its scale. The selected cell is ringed instead.
            let emphasis = 1.0
            context.fill(path, with: .color(ink.track))
            guard cell.value != nil, values.indices.contains(index) else { continue }
            let level = levels.level(values[index])
            let local = ChartStagger.local(Double(progress), index: cell.column, count: columns)
            let shade = Double(level) / Double(ChartMetrics.heatLevels)
            if level > 0, local > 0 {
                context.fill(path, with: .color(tint.opacity(shade * local * emphasis)))
            }
            if index == peak {
                // The highest cell is the grid's one emphasised mark: ringed just inside its edge, so the
                // finger's ring on the edge still shows when it lands here.
                context.stroke(
                    Path(roundedRect: rect.insetBy(dx: 1, dy: 1), cornerRadius: max(radius - 1, 0), style: .continuous),
                    with: .color(ink.accent(ink.value).opacity(local)),
                    lineWidth: ChartMetrics.lineWidth * 0.75
                )
            }
            if index == current {
                context.stroke(path, with: .color(ink.value), lineWidth: ChartMetrics.lineWidth * 0.75)
            }
        }
    }
}

/// Sizes a heat grid to its cells: as wide as it is offered up to its largest cell, and exactly as tall as its
/// rows at that width, so no row is cut and no space is left under the last.
private struct HeatGridSizing: Layout {
    let columns: Int
    let rows: Int

    private func grid(_ width: CGFloat?) -> HeatGridLayout {
        let widest = HeatGridLayout(columns: columns, rows: rows, width: .infinity, gap: ChartMetrics.cellGap)
        let limit = CGFloat(columns) * (widest.maximumCell + ChartMetrics.cellGap) - ChartMetrics.cellGap
        return HeatGridLayout(columns: columns, rows: rows, width: min(width ?? limit, limit), gap: ChartMetrics.cellGap)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        grid(proposal.width).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            subview.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        }
    }
}

/// The names beside a heat grid's rows, each centred on its row. The column is as wide as its widest name.
private struct HeatRowLabels: View {
    let labels: [String]
    let rows: Int

    @Environment(\.misotoTheme) private var theme

    var body: some View {
        let font = theme.typography.caption.font
        ZStack {
            ForEach(labels.indices, id: \.self) { Text(verbatim: labels[$0]).font(font).hidden() }
        }
        .frame(maxHeight: .infinity)
        .overlay {
            GeometryReader { proxy in
                // The rows share the grid's height, which this column is laid beside.
                let pitch = proxy.size.height / CGFloat(max(rows, 1))
                ForEach(labels.indices, id: \.self) { index in
                    Text(verbatim: labels[index])
                        .font(font)
                        .foregroundStyle(theme.colors.secondaryInk)
                        .fixedSize()
                        .frame(width: proxy.size.width, alignment: .trailing)
                        .position(x: proxy.size.width / 2, y: (CGFloat(index) + 0.5) * pitch)
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// The names over a heat grid's columns: each starts at its column and is dropped when it would run into the
/// one before it.
private struct HeatColumnLabels: View {
    let labels: [(column: Int, text: String)]
    let columns: Int

    @Environment(\.misotoTheme) private var theme
    @ScaledMetric(relativeTo: .caption) private var height: CGFloat = 16

    var body: some View {
        let font = theme.typography.caption.font
        let color = theme.colors.secondaryInk
        Canvas { context, size in
            let layout = HeatGridLayout(columns: columns, rows: 1, width: size.width, gap: ChartMetrics.cellGap)
            var cursor: CGFloat = -.infinity
            for label in labels {
                let text = context.resolve(Text(verbatim: label.text).font(font).foregroundStyle(color))
                let width = text.measure(in: size).width
                let rect = layout.rect(column: label.column, row: 0)
                // A name narrower than its cell sits centred on it; a wider one starts with its column.
                let x = width <= rect.width ? rect.midX - width / 2 : min(rect.minX, max(size.width - width, 0))
                guard x >= cursor else { continue }
                context.draw(text, at: CGPoint(x: x, y: size.height / 2), anchor: .leading)
                cursor = x + width + AxisLabelPlacement.gap
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// The grid's shades from none to the most, between the values they stand for: the shade has a number.
struct HeatScale: View {
    let low: Double
    let high: Double
    let tint: Color
    let format: ChartValueFormat
    /// Whether the empty shade leads the ramp: it does when the low end printed is nothing, and does not when
    /// the low end is the least value above nothing, whose shade is the first step.
    var includesEmpty = true
    /// The low end as printed, when it is not `format(low)`: a bare "0" beside a high end that carries the unit.
    var lowText: String?

    @Environment(\.misotoTheme) private var theme
    @ScaledMetric(relativeTo: .caption) private var swatch: CGFloat = 10

    var body: some View {
        HStack(spacing: theme.spacing.xs) {
            Text(verbatim: lowText ?? format(low))
            ForEach((includesEmpty ? 0 : 1)...ChartMetrics.heatLevels, id: \.self) { level in
                RoundedRectangle(cornerRadius: theme.radii.small / 4, style: .continuous)
                    .fill(theme.colors.skeleton)
                    .overlay(
                        RoundedRectangle(cornerRadius: theme.radii.small / 4, style: .continuous)
                            .fill(tint.opacity(Double(level) / Double(ChartMetrics.heatLevels)))
                    )
                    .frame(width: swatch, height: swatch)
            }
            Text(verbatim: format(high))
        }
        .font(theme.typography.caption.font.monospacedDigit())
        .foregroundStyle(theme.colors.secondaryInk)
        .lineLimit(1)
        .accessibilityHidden(true)
    }
}

/// Shares of a whole as one thin strip of segments, each named with its value and share beneath: the quiet
/// counterpart to a donut, for a row in a list or the top of a card.
///
/// The segments grow from the leading edge. A tap or a scrub names one on the line above.
public struct MisotoProportionStrip: View {
    private let data: [ChartDatum]
    private let showsLegend: Bool
    private let format: ChartValueFormat
    private let title: String?

    @ChartSelectionState private var selected: Int?
    @Environment(\.misotoTheme) private var theme
    @Environment(\.chartPalette) private var palette
    @ReduceMotion private var reduceMotion

    /// Between two segments.
    private static let gap: CGFloat = 2

    public init(
        _ data: [ChartDatum],
        showsLegend: Bool = true,
        format: ChartValueFormat = .number,
        title: String? = nil,
        selection: Binding<Int?>? = nil
    ) {
        self.data = data
        self.showsLegend = showsLegend
        self.format = format
        self.title = title
        self._selected = ChartSelectionState(selection)
    }

    private var values: [Double] { data.map { $0.value.isFinite ? max($0.value, 0) : 0 } }
    private var total: Double { values.reduce(0, +) }
    private var current: Int? { ChartSelectionRules.valid(selected, count: data.count) }

    private func share(_ index: Int) -> String {
        ChartValueFormat.percent(total > 0 ? values[index] / total : 0)
    }

    private func reading(_ index: Int) -> String {
        "\(ChartCallout.line(data[index].label, format(values[index]))) · \(share(index))"
    }

    public var body: some View {
        let ink = ChartInk(theme: theme, palette: palette)
        let colors = data.indices.map { ink.series($0, explicit: data[$0].color) }
        let height = ChartMetrics.trackHeight
        VStack(alignment: .leading, spacing: theme.spacing.sm) {
            GeometryReader { proxy in
                let segments = StripLayout.segments(values, width: proxy.size.width, gap: Self.gap)
                let anchor: CGFloat = current.flatMap { segments[$0] }.map { ($0.lowerBound + $0.upperBound) / 2 / max(proxy.size.width, 1) } ?? 0.5
                VStack(alignment: .leading, spacing: theme.spacing.xs) {
                    ChartCallout(text: current.map(reading), anchor: anchor)
                    ChartEntrance { progress in
                        AnimatedValues([values]) { live in
                            Canvas { context, size in
                                context.fill(
                                    Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: size.height / 2),
                                    with: .color(ink.track)
                                )
                                // The strip is revealed from its leading edge, so each segment arrives whole.
                                var revealed = context
                                revealed.clip(to: Path(CGRect(x: 0, y: 0, width: size.width * progress, height: size.height)))
                                let drawn = StripLayout.segments(live.first ?? [], width: size.width, gap: Self.gap)
                                for (index, range) in drawn.enumerated() {
                                    guard let range, range.upperBound > range.lowerBound else { continue }
                                    let rect = CGRect(x: range.lowerBound, y: 0, width: range.upperBound - range.lowerBound, height: size.height)
                                    revealed.fill(
                                        Path(roundedRect: rect, cornerRadius: min(size.height / 2, rect.width / 2)),
                                        with: .color(colors[index % colors.count].opacity(ChartSelectionRules.emphasis(index, selected: current)))
                                    )
                                }
                            }
                        }
                        .chartDataAnimation([values], reduceMotion: reduceMotion)
                    }
                    .frame(height: height)
                    // The strip is thin; the finger gets the callout's line as well.
                    .padding(.vertical, theme.spacing.sm)
                    .chartPointer { point, pointer in
                        let hit = StripLayout.index(at: point.x, segments: segments, clamped: pointer == .scrub)
                        _selected.set(ChartSelectionRules.after(pointer, hit: hit, current: current), by: pointer)
                    }
                    .padding(.vertical, -theme.spacing.sm)
                }
            }
            .frame(height: stripBlock)
            if showsLegend {
                ChartLegend(
                    items: data.indices.map {
                        .init(id: $0, name: data[$0].label, color: colors[$0], value: "\(format(values[$0])) · \(share($0))")
                    },
                    selected: current
                )
            }
        }
        .chartSelectionHaptic(_selected.taps)
        .chartAccessibility(
            ChartDescription(title: title, categories: data.map(\.label), values: values, format: format),
            reading: current.map(reading),
            count: data.count,
            selection: { current },
            select: { selected = $0 }
        )
    }

    @ScaledMetric(relativeTo: .caption) private var calloutLine: CGFloat = 16

    /// The callout's line, the space under it and the strip.
    private var stripBlock: CGFloat { calloutLine + theme.spacing.xs + ChartMetrics.trackHeight }
}

/// Rows of low-to-high ranges on one shared scale, each printing its two ends: a week of temperatures, the
/// spread of a price. With one row it is a dumbbell: two readings and the distance between them.
///
/// Each range draws from its low end to its high one. A tap names one row; the scale's ends are printed under
/// the tracks.
public struct MisotoRangeChart: View {
    private let ranges: [ChartRange]
    private let color: Color?
    private let format: ChartValueFormat
    private let title: String?

    @ChartSelectionState private var selected: Int?
    @Environment(\.misotoTheme) private var theme
    @Environment(\.chartPalette) private var palette
    @ReduceMotion private var reduceMotion

    /// - Parameters:
    ///   - title: What VoiceOver calls the chart. It is spoken, not drawn.
    public init(
        _ ranges: [ChartRange],
        color: Color? = nil,
        format: ChartValueFormat = .number,
        title: String? = nil,
        selection: Binding<Int?>? = nil
    ) {
        self.ranges = ranges
        self.color = color
        self.format = format
        self.title = title
        self._selected = ChartSelectionState(selection)
    }

    private var current: Int? { ChartSelectionRules.valid(selected, count: ranges.count) }

    private var scale: ChartScale {
        .nice(ranges.flatMap { [$0.low, $0.high] + ($0.marker.map { [$0] } ?? []) }, includesZero: false)
    }

    private func figure(_ range: ChartRange) -> String {
        "\(format(range.low)) – \(format(range.high))"
    }

    public var body: some View {
        let ink = ChartInk(theme: theme, palette: palette)
        let tint = ink.series(0, explicit: color)
        let scale = scale
        let live = [ranges.map(\.low), ranges.map(\.high), ranges.map { $0.marker ?? $0.low }]
        let dot = ChartMetrics.trackHeight
        ChartEntrance { progress in
            AnimatedValues(live, scale: scale) { values in
                VStack(alignment: .leading, spacing: theme.spacing.sm) {
                    ForEach(ranges.indices, id: \.self) { index in
                        ChartTrackRow(
                            label: ranges[index].label,
                            labels: ranges.map(\.label),
                            figure: figure(ranges[index]),
                            figures: ranges.map(figure),
                            labelFont: theme.typography.caption.font,
                            figureFont: ink.valueFont
                        ) {
                            Canvas { context, size in
                                let local = CGFloat(ChartStagger.local(Double(progress), index: index, count: ranges.count))
                                // The ends are round: the track stops a radius short of each edge to hold them.
                                let width = size.width - dot
                                let y = size.height / 2
                                var track = Path()
                                track.move(to: CGPoint(x: dot / 2, y: y))
                                track.addLine(to: CGPoint(x: dot / 2 + width, y: y))
                                context.stroke(track, with: .color(ink.grid), style: StrokeStyle(lineWidth: ink.hairline * 2, lineCap: .round))
                                guard local > 0, values.count == 3, values[0].indices.contains(index) else { return }
                                let span = RangeLayout.span(low: values[0][index], high: values[1][index], scale: scale, width: width, minimum: 0)
                                let from = dot / 2 + span.lowerBound
                                let to = from + (span.upperBound - span.lowerBound) * local
                                var bar = Path()
                                bar.move(to: CGPoint(x: from, y: y))
                                bar.addLine(to: CGPoint(x: to, y: y))
                                context.stroke(bar, with: .color(tint), style: StrokeStyle(lineWidth: dot, lineCap: .round))
                                if ranges[index].marker != nil {
                                    let x = dot / 2 + RangeLayout.x(values[2][index], scale: scale, width: width)
                                    var layer = context
                                    layer.opacity = Double(local)
                                    layer.ring(at: CGPoint(x: x, y: y), radius: dot / 2 + 1, color: ink.accent(ink.value))
                                }
                            }
                            .frame(height: dot + 6)
                            .frame(maxWidth: .infinity)
                        }
                        .opacity(ChartSelectionRules.emphasis(index, selected: current))
                        .contentShape(Rectangle())
                        .onTapGesture { _selected.set(ChartSelectionRules.afterTap(index, current: current), by: .tap) }
                    }
                    // The scale's ends under the tracks' ends.
                    ChartTrackRow(
                        label: "",
                        labels: ranges.map(\.label),
                        figure: "",
                        figures: ranges.map(figure),
                        labelFont: theme.typography.caption.font,
                        figureFont: ink.valueFont
                    ) {
                        HStack {
                            Text(verbatim: format.axis(scale.lower))
                            Spacer()
                            Text(verbatim: format.axis(scale.upper))
                        }
                        .font(ink.labelFont)
                        .foregroundStyle(theme.colors.secondaryInk)
                        .lineLimit(1)
                    }
                }
            }
            .chartDataAnimation(live, reduceMotion: reduceMotion)
        }
        .chartSelectionHaptic(_selected.taps)
        .chartAccessibility(
            ChartDescription(
                title: title,
                categories: ranges.map(\.label),
                series: [
                    .init(name: "", values: ranges.map(\.high)),
                    .init(name: "", values: ranges.map(\.low)),
                ],
                format: format
            ),
            reading: current.map { ChartCallout.line(ranges[$0].label, figure(ranges[$0])) },
            count: ranges.count,
            selection: { current },
            select: { selected = $0 }
        )
    }
}

/// One row of a chart of tracks: its name, its track and its printed figure. Side by side, the names and the
/// figures each keep one column's width so the tracks line up; at an accessibility text size the name and the
/// figure take a line of their own above the track, which would otherwise be squeezed to nothing between them.
struct ChartTrackRow<Track: View>: View {
    let label: String
    let labels: [String]
    let figure: String
    let figures: [String]
    let labelFont: Font
    let figureFont: Font
    @ViewBuilder let track: () -> Track

    @Environment(\.misotoTheme) private var theme
    @Environment(\.dynamicTypeSize) private var textSize
    @ScaledMetric(relativeTo: .caption) private var labelColumn: CGFloat = 96

    var body: some View {
        if textSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: theme.spacing.xs) {
                HStack(alignment: .firstTextBaseline, spacing: theme.spacing.sm) {
                    Text(verbatim: label)
                        .font(labelFont)
                        .foregroundStyle(theme.colors.secondaryInk)
                        .lineLimit(1)
                    Spacer(minLength: theme.spacing.sm)
                    Text(verbatim: figure)
                        .font(figureFont)
                        .foregroundStyle(theme.colors.ink)
                        .lineLimit(1)
                        .layoutPriority(1)
                }
                track()
            }
        } else {
            HStack(spacing: theme.spacing.sm) {
                ColumnText(label, among: labels, alignment: .leading, limit: labelColumn)
                    .font(labelFont)
                    .foregroundStyle(theme.colors.secondaryInk)
                track()
                ColumnText(figure, among: figures, alignment: .trailing)
                    .font(figureFont)
                    .foregroundStyle(theme.colors.ink)
            }
        }
    }
}

/// One line of a column of texts: as wide as the widest of them, so rows of separate stacks line up. With a
/// `limit` the column stops there and a longer name is cut with an ellipsis, so one long category cannot squeeze
/// the tracks beside it to nothing.
struct ColumnText: View {
    let text: String
    let all: [String]
    let alignment: Alignment
    let limit: CGFloat?

    init(_ text: String, among all: [String], alignment: Alignment, limit: CGFloat? = nil) {
        self.text = text
        self.all = all
        self.alignment = alignment
        self.limit = limit
    }

    var body: some View {
        let column = ZStack(alignment: alignment) {
            ForEach(all.indices, id: \.self) { Text(verbatim: all[$0]).lineLimit(1).hidden() }
            Text(verbatim: text).lineLimit(1)
        }
        if let limit {
            // As wide as its widest name, up to the limit: unproposed, the frame takes the lesser of the two.
            column.frame(maxWidth: limit, alignment: alignment).fixedSize()
        } else {
            column.fixedSize()
        }
    }
}
