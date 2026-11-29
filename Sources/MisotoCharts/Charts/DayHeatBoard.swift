import MisotoLayout
import MisotoMotion
import MisotoTheme
import SwiftUI

/// The calendar form of ``MisotoHeatGrid``: a span of days as bands of whole months, paged by year when it runs
/// longer than one, with today ringed and the shade's two ends printed beneath.
struct DayHeatBoard: View {
    let plan: DayHeatCalendar
    /// Each day's name for the callout and VoiceOver, and its value; nil is a day with no reading.
    let labels: [String]
    let values: [Double?]
    let today: Int?
    let scale: ChartHeatScale
    /// The seven weekday initials, top row first; an empty one is a row left unnamed.
    let weekdays: [String]
    let color: Color?
    let format: ChartValueFormat
    let title: String?
    /// The page the grid opens on.
    var opening: ChartHeatPage = .latest
    /// Where the selected day's reading is printed.
    var readingPlacement: ChartHeatReading = .above
    /// Centres a span narrower than the container and lets a span of eight weeks or fewer take larger squares.
    var centresShortSpan = false
    /// The values are counts, whose scale starts at nothing: the legend leads with the empty shade and a 0.
    var countsFromZero = false

    @ChartSelectionState private var selected: Int?
    /// The page shown; nil is the opening one.
    @State private var page: Int?
    @Environment(\.misotoTheme) private var theme
    @Environment(\.chartPalette) private var palette
    @Environment(\.locale) private var locale
    @ReduceMotion private var reduceMotion
    @ScaledMetric(relativeTo: .caption) private var labelWidth: CGFloat = 12
    @ScaledMetric(relativeTo: .caption) private var headerHeight: CGFloat = 16
    @ScaledMetric(relativeTo: .caption) private var swatch: CGFloat = 10

    init(
        plan: DayHeatCalendar,
        labels: [String],
        values: [Double?],
        today: Int?,
        scale: ChartHeatScale,
        weekdays: [String],
        color: Color?,
        format: ChartValueFormat,
        title: String?,
        opening: ChartHeatPage = .latest,
        readingPlacement: ChartHeatReading = .above,
        centresShortSpan: Bool = false,
        countsFromZero: Bool = false,
        selection: Binding<Int?>?
    ) {
        self.opening = opening
        self.readingPlacement = readingPlacement
        self.centresShortSpan = centresShortSpan
        self.countsFromZero = countsFromZero
        self.plan = plan
        self.labels = labels
        self.values = values
        self.today = today
        self.scale = scale
        self.weekdays = weekdays
        self.color = color
        self.format = format
        self.title = title
        self._selected = ChartSelectionState(selection)
    }

    private var pages: [Range<Int>] { DayHeatLayout.pages(plan) }
    private var pageIndex: Int {
        let pages = pages
        let opened = page ?? DayHeatLayout.openingPage(
            opening,
            pages: pages,
            calendar: plan,
            values: values,
            countsDays: !countsFromZero,
            today: today
        )
        return min(max(opened, 0), max(pages.count - 1, 0))
    }

    private func isFuture(_ day: Int) -> Bool {
        today.map { day > $0 } ?? false
    }

    /// One scale over the whole span, so a page's shades mean what the next page's do.
    private var levels: HeatLevels {
        HeatLevels(values.indices.compactMap { isFuture($0) ? nil : values[$0] }, kind: scale)
    }

    /// The days a finger or VoiceOver can land on: the page's, up to today.
    private func reachable(_ range: Range<Int>) -> Range<Int> {
        guard let today else { return range }
        return range.lowerBound..<max(min(range.upperBound, today + 1), range.lowerBound)
    }

    private var current: Int? {
        guard let selected, pages.indices.contains(pageIndex), reachable(pages[pageIndex]).contains(selected) else { return nil }
        return selected
    }

    private func reading(_ day: Int) -> String {
        ChartCallout.line(
            labels.indices.contains(day) ? labels[day] : "",
            values.indices.contains(day)
                ? values[day].map { format($0) } ?? MisotoChartStrings.noReading(locale)
                : MisotoChartStrings.noReading(locale)
        )
    }

    /// The page's bands and where their squares go at `width`.
    private func board(_ range: Range<Int>, width: CGFloat) -> (bands: [Range<Int>], metrics: DayHeatLayout.Metrics) {
        DayHeatLayout.board(
            range,
            calendar: plan,
            width: width,
            labelWidth: labelWidth,
            headerHeight: headerHeight,
            centresShortSpan: centresShortSpan
        )
    }

    private func frame(of day: Int, on board: (bands: [Range<Int>], metrics: DayHeatLayout.Metrics)) -> CGRect? {
        guard let band = board.bands.firstIndex(where: { $0.contains(day) }) else { return nil }
        let slot = DayHeatLayout.slot(day, in: board.bands[band], calendar: plan)
        return board.metrics.frame(band: band, week: slot.week, weekday: slot.weekday)
    }

    var body: some View {
        let ink = ChartInk(theme: theme, palette: palette)
        let tint = ink.series(0, explicit: color)
        let levels = levels
        let range = pages.indices.contains(pageIndex) ? pages[pageIndex] : 0..<0
        let reachable = reachable(range)
        let live = [values.map { $0 ?? 0 }]
        VStack(alignment: .leading, spacing: theme.spacing.xs) {
            if range.isEmpty {
                ChartEmptyLabel().frame(height: headerHeight * 4)
            } else {
                DayHeatSizing(
                    plan: plan,
                    range: range,
                    labelWidth: labelWidth,
                    headerHeight: headerHeight,
                    callout: readingPlacement == .above ? headerHeight + theme.spacing.xs : 0,
                    centresShortSpan: centresShortSpan
                ) {
                    GeometryReader { proxy in
                        let board = board(range, width: proxy.size.width)
                        let anchor = current.flatMap { frame(of: $0, on: board) }.map { $0.midX / max(proxy.size.width, 1) } ?? 0.5
                        VStack(alignment: .leading, spacing: theme.spacing.xs) {
                            if readingPlacement == .above {
                                ChartCallout(text: current.map(reading), anchor: anchor)
                                    .frame(height: headerHeight)
                                    .frame(maxWidth: .infinity)
                            }
                            ChartEntrance { progress in
                                AnimatedValues(live) { animated in
                                    Canvas { context, _ in
                                        draw(context, range: range, board: board, values: animated.first ?? [], levels: levels, tint: tint, ink: ink, progress: progress)
                                    }
                                }
                                .chartDataAnimation(live, reduceMotion: reduceMotion)
                            }
                            .frame(height: board.metrics.height)
                            // Another year arrives as a chart does: its squares are not the last year's moved.
                            .id(pageIndex)
                            .chartPointer { point, pointer in
                                let hit = board.metrics.index(at: point, nearest: pointer == .scrub).flatMap { slot -> Int? in
                                    guard board.bands.indices.contains(slot.band) else { return nil }
                                    let day = DayHeatLayout.day(week: slot.week, weekday: slot.weekday, in: board.bands[slot.band], calendar: plan)
                                    return day.flatMap { reachable.contains($0) ? $0 : nil }
                                }
                                _selected.set(ChartSelectionRules.after(pointer, hit: hit, current: current), by: pointer)
                            }
                        }
                    }
                }
                .dynamicTypeSize(...ChartMetrics.geometryTextCeiling)
                .chartAccessibility(
                    ChartDescription(
                        title: title,
                        categories: reachable.map { labels.indices.contains($0) ? labels[$0] : "" },
                        values: reachable.map { values.indices.contains($0) ? values[$0] : nil },
                        format: format
                    ),
                    reading: current.map(reading),
                    count: reachable.count,
                    selection: { current.map { $0 - reachable.lowerBound } },
                    select: { selected = $0.map { $0 + reachable.lowerBound } }
                )
            }
            if centresShortSpan, pages.count <= 1, !range.isEmpty {
                // Under a block that sits in the middle of its card, the legend sits in the middle too.
                DayHeatFooterPlacement(plan: plan, range: range, labelWidth: labelWidth, headerHeight: headerHeight) {
                    footer(levels: levels, tint: tint, range: range, ink: ink)
                }
            } else {
                footer(levels: levels, tint: tint, range: range, ink: ink)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .chartSelectionHaptic(_selected.taps)
    }

    // MARK: - Footer

    /// The legend's scale: from the least value above nothing, or, for counts, from the empty shade and a 0.
    private func scale(levels: HeatLevels, tint: Color) -> some View {
        HeatScale(
            low: countsFromZero ? 0 : levels.least,
            high: levels.peak,
            tint: tint,
            format: format,
            includesEmpty: countsFromZero,
            // Without a unit: the dark end beside it carries that.
            lowText: countsFromZero ? Double(0).formatted(.number.locale(locale)) : nil
        )
        .fixedSize()
    }

    /// The pager when there is more than one year, the today key when today is on the page, and the scale.
    @ViewBuilder
    private func footer(levels: HeatLevels, tint: Color, range: Range<Int>, ink: ChartInk) -> some View {
        let scale = scale(levels: levels, tint: tint)
        if readingPlacement == .legend {
            // The selected day's reading takes the legend's place, and the legend keeps its room, so nothing
            // under the grid moves when a day is picked. The pager stays: a year can still be turned.
            let legend = HStack(alignment: .center, spacing: theme.spacing.md) {
                todayKey(range: range, ink: ink)
                Spacer(minLength: 0)
                scale
            }
            .opacity(current == nil ? 1 : 0)
            .overlay(alignment: .trailing) {
                if let current {
                    Text(verbatim: reading(current))
                        .font(theme.typography.caption.font.monospacedDigit().weight(.medium))
                        .foregroundStyle(theme.colors.ink)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                        .transaction { $0.animation = nil }
                        .accessibilityHidden(true)
                }
            }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: theme.spacing.md) {
                    if pages.count > 1 { pager }
                    legend
                }
                VStack(alignment: .leading, spacing: theme.spacing.xs) {
                    if pages.count > 1 { pager }
                    legend
                }
            }
        } else {
            // One row when it fits; with a pager and a long unit the scale takes a row of its own rather than be cut.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center, spacing: theme.spacing.md) {
                    keys(range: range, ink: ink)
                    Spacer(minLength: 0)
                    scale
                }
                VStack(alignment: .leading, spacing: theme.spacing.xs) {
                    HStack(alignment: .center, spacing: theme.spacing.md) {
                        keys(range: range, ink: ink)
                        Spacer(minLength: 0)
                    }
                    scale.frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
        }
    }

    @ViewBuilder
    private func keys(range: Range<Int>, ink: ChartInk) -> some View {
        if pages.count > 1 {
            pager
        }
        todayKey(range: range, ink: ink)
    }

    @ViewBuilder
    private func todayKey(range: Range<Int>, ink: ChartInk) -> some View {
        if let today, range.contains(today) {
            HStack(spacing: theme.spacing.xs) {
                RoundedRectangle(cornerRadius: theme.radii.small / 4, style: .continuous)
                    .strokeBorder(ink.accent(theme.colors.ink), lineWidth: ChartMetrics.lineWidth * 0.75)
                    .frame(width: swatch, height: swatch)
                Text(verbatim: MisotoChartStrings.today(locale))
                    .font(theme.typography.caption.font)
                    .foregroundStyle(theme.colors.secondaryInk)
                    .lineLimit(1)
            }
            .fixedSize()
            .accessibilityHidden(true)
        }
    }

    private var pager: some View {
        let years = plan.yearNames
        return HStack(spacing: theme.spacing.xs) {
            step(MisotoChartStrings.previous(locale), symbol: "chevron.left", to: pageIndex - 1)
            Text(verbatim: years.indices.contains(pageIndex) ? years[pageIndex] : "")
                .font(theme.typography.caption.font.monospacedDigit().weight(.medium))
                .foregroundStyle(theme.colors.ink)
                .lineLimit(1)
                .transaction { $0.animation = nil }
            step(MisotoChartStrings.next(locale), symbol: "chevron.right", to: pageIndex + 1)
        }
    }

    private func step(_ name: String, symbol: String, to target: Int) -> some View {
        let enabled = pages.indices.contains(target)
        return Button {
            selected = nil
            page = target
        } label: {
            Image(systemName: symbol)
                .font(theme.typography.caption.font.weight(.semibold))
                .foregroundStyle(enabled ? theme.colors.ink : theme.colors.tertiaryInk)
                .frame(width: swatch * 2, height: swatch * 2)
                .hitShapeOutset()
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(name)
    }

    // MARK: - Drawing

    private func draw(
        _ context: GraphicsContext,
        range: Range<Int>,
        board: (bands: [Range<Int>], metrics: DayHeatLayout.Metrics),
        values: [Double],
        levels: HeatLevels,
        tint: Color,
        ink: ChartInk,
        progress: CGFloat
    ) {
        let metrics = board.metrics
        let radius = min(theme.radii.small / 2, metrics.cell / 4)
        let font = ink.labelFont
        let crossesYears = DayHeatLayout.crossesYears(range, calendar: plan)
        for (band, days) in board.bands.enumerated() {
            let grid = metrics.gridFrame(band: band)
            // The month names over the columns their first days fall in; one that would run into the name
            // before it is dropped. On a page that crosses a year, January prints the year instead.
            var cursor: CGFloat = -.infinity
            for label in DayHeatLayout.monthHeaders(days, calendar: plan, crossesYears: crossesYears) {
                let x = metrics.frame(band: band, week: label.column, weekday: 0).minX
                guard x >= cursor else { continue }
                context.label(
                    label.name,
                    at: CGPoint(x: x, y: metrics.bandY(band) + metrics.headerHeight / 2),
                    anchor: .leading,
                    font: label.isYear ? ink.valueFont : font,
                    color: label.isYear ? ink.value : ink.label
                )
                cursor = x + context.measure(label.name, font: label.isYear ? ink.valueFont : font).width + AxisLabelPlacement.gap
            }
            for (row, name) in weekdays.enumerated() where !name.isEmpty {
                let cell = metrics.frame(band: band, week: 0, weekday: row)
                context.label(name, at: CGPoint(x: grid.minX - DayHeatLayout.Metrics.labelGap, y: cell.midY), anchor: .trailing, font: font, color: ink.label)
            }
            let weeks = DayHeatLayout.weekCount(days, calendar: plan)
            for day in days {
                let slot = DayHeatLayout.slot(day, in: days, calendar: plan)
                let rect = metrics.frame(band: band, week: slot.week, weekday: slot.weekday)
                let path = Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
                if isFuture(day) {
                    // A day that has not happened: an outline, never an empty square that reads as a zero.
                    context.stroke(Path(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), cornerRadius: radius, style: .continuous), with: .color(ink.grid), lineWidth: ink.hairline)
                    continue
                }
                context.fill(path, with: .color(ink.track))
                if isMeasured(day), values.indices.contains(day) {
                    let level = levels.level(values[day])
                    let local = ChartStagger.local(Double(progress), index: slot.week, count: weeks)
                    if level > 0, local > 0 {
                        context.fill(path, with: .color(tint.opacity(Double(level) / Double(HeatLevels.levels) * local)))
                    }
                }
                if day == today {
                    context.stroke(Path(roundedRect: rect.insetBy(dx: 0.75, dy: 0.75), cornerRadius: radius, style: .continuous), with: .color(ink.accent(ink.value)), lineWidth: ChartMetrics.lineWidth * 0.75)
                }
            }
        }
        // The other cells keep their shade while one is selected: the shade is the data. The selected one is
        // ringed, outside its square so today's own ring still shows.
        if let current, let rect = frame(of: current, on: board) {
            context.stroke(
                Path(roundedRect: rect.insetBy(dx: -1.5, dy: -1.5), cornerRadius: radius + 1.5, style: .continuous),
                with: .color(ink.value),
                lineWidth: ChartMetrics.lineWidth * 0.75
            )
        }
    }

    /// Whether `day` has a reading.
    private func isMeasured(_ day: Int) -> Bool {
        values.indices.contains(day) && values[day] != nil
    }
}

/// Sizes the day grid to its bands: as wide as it is offered and exactly as tall as its bands at that width, plus
/// the callout line above them.
private struct DayHeatSizing: Layout {
    let plan: DayHeatCalendar
    let range: Range<Int>
    let labelWidth: CGFloat
    let headerHeight: CGFloat
    /// The callout's line and the space under it; nothing when the reading is printed in the legend.
    let callout: CGFloat
    var centresShortSpan = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        let board = DayHeatLayout.board(
            range,
            calendar: plan,
            width: width,
            labelWidth: labelWidth,
            headerHeight: headerHeight,
            centresShortSpan: centresShortSpan
        )
        return CGSize(width: width, height: callout + board.metrics.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            subview.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        }
    }
}

/// Places the legend of a centred day grid: in the middle of the row when the block above it stands clear of the
/// edges, across the row as usual when the block fills it.
private struct DayHeatFooterPlacement: Layout {
    let plan: DayHeatCalendar
    let range: Range<Int>
    let labelWidth: CGFloat
    let headerHeight: CGFloat

    private func isInset(_ width: CGFloat) -> Bool {
        DayHeatLayout.board(
            range,
            calendar: plan,
            width: width,
            labelWidth: labelWidth,
            headerHeight: headerHeight,
            centresShortSpan: true
        ).metrics.inset > 0
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        let height = subviews.map { $0.sizeThatFits(ProposedViewSize(width: width, height: nil)).height }.max() ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for subview in subviews {
            guard isInset(bounds.width) else {
                subview.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: nil))
                continue
            }
            // At its own width (its spacers closed), in the middle; never wider than the row.
            let ideal = subview.sizeThatFits(.unspecified)
            let width = min(ideal.width, bounds.width)
            subview.place(
                at: CGPoint(x: bounds.midX, y: bounds.minY),
                anchor: .top,
                proposal: ProposedViewSize(width: width, height: nil)
            )
        }
    }
}
