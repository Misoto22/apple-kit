import CoreGraphics
import Foundation

/// The shared axis the rows of ``MisotoSpanChart`` are drawn on: a day's twenty-four hours, a run of calendar
/// days, or any numbered stretch the caller ticks. Positions are plain numbers (hours since midnight, days since
/// the axis's first day), so the chart never has to know which it is drawing.
public struct ChartSpanAxis: Equatable, Sendable {
    /// The positions the axis covers.
    public let domain: ClosedRange<Double>
    /// The labelled positions, ascending.
    public let ticks: [ChartTick]
    /// The start of the day position 0 stands for, when the axis is a calendar.
    let origin: Date?
    let calendar: Calendar?

    /// An axis over any positions, with the caller's ticks.
    public init(domain: ClosedRange<Double>, ticks: [ChartTick]) {
        self.init(domain: domain, ticks: ticks, origin: nil, calendar: nil)
    }

    init(domain: ClosedRange<Double>, ticks: [ChartTick], origin: Date?, calendar: Calendar?) {
        self.domain = domain
        self.ticks = ticks
        self.origin = origin
        self.calendar = calendar
    }

    // MARK: - A day

    /// Midnight to midnight, ticked at the quarter points: `00 · 06 · 12 · 18 · 24`. A span is in hours: 8.5 is
    /// half past eight, and a night that began yesterday starts below zero and is cut at the axis's edge.
    public static var day: ChartSpanAxis {
        ChartSpanAxis(
            domain: 0...Double(HourAxis.hours),
            ticks: HourAxis.ticks.map { ChartTick(Double($0), HourAxis.label($0)) }
        )
    }

    // MARK: - A calendar

    /// Up to this many days are ticked by week.
    static let weeklyDays = 45
    /// Up to this many days are ticked by month; longer, by year.
    static let monthlyDays = 800

    /// The days `from` through `through`, both whole. A span is in days since `from`
    /// (``interval(from:through:)``). The ticks are the weeks of a short span, the months of a year or two, the
    /// years of anything longer; a month axis that crosses a year prints the year on its first month.
    public static func dates(from: Date, through: Date, calendar: Calendar = .current) -> ChartSpanAxis {
        let origin = calendar.startOfDay(for: from)
        let days = calendar.dateComponents([.day], from: origin, to: calendar.startOfDay(for: through)).day ?? -1
        guard days >= 0 else { return ChartSpanAxis(domain: 0...1, ticks: [], origin: origin, calendar: calendar) }
        var ticks: [ChartTick] = []
        if days <= weeklyDays {
            var style = Date.FormatStyle(timeZone: calendar.timeZone).month(.defaultDigits).day(.defaultDigits)
            style.calendar = calendar
            style.locale = calendar.locale ?? .current
            ticks = stride(from: 0, through: days, by: 7).compactMap { offset in
                calendar.date(byAdding: .day, value: offset, to: origin).map { ChartTick(Double(offset), $0.formatted(style)) }
            }
        } else {
            let byYear = days > monthlyDays
            let crossesYears = calendar.component(.year, from: origin) != calendar.component(.year, from: through)
            var cursor = calendar.dateInterval(of: .month, for: origin)?.start ?? origin
            while let offset = calendar.dateComponents([.day], from: origin, to: cursor).day, offset <= days {
                let month = calendar.component(.month, from: cursor)
                if offset >= 0, !byYear || month == 1 {
                    let label = byYear || (crossesYears && month == 1)
                        ? String(calendar.component(.year, from: cursor))
                        : calendar.shortMonthSymbols[(month - 1) % calendar.shortMonthSymbols.count]
                    ticks.append(ChartTick(Double(offset), label))
                }
                guard let next = calendar.date(byAdding: .month, value: 1, to: cursor), next > cursor else { break }
                cursor = next
            }
        }
        return ChartSpanAxis(domain: 0...Double(days + 1), ticks: ticks, origin: origin, calendar: calendar)
    }

    /// Where the start of `date`'s day sits on a calendar axis; nil on an axis that is not one.
    public func position(_ date: Date) -> Double? {
        guard let origin, let calendar else { return nil }
        return calendar.dateComponents([.day], from: origin, to: calendar.startOfDay(for: date)).day.map(Double.init)
    }

    /// The positions a stay from `from` through `through` covers, both days whole: a trip that ends on the 5th
    /// runs to the end of the 5th.
    public func interval(from: Date, through: Date) -> ClosedRange<Double>? {
        guard let start = position(from), let end = position(through), end >= start else { return nil }
        return start...(end + 1)
    }

    /// A span over whole days on a calendar axis, or nil when the axis is not one or the days are out of order.
    public func span(_ label: String, from: Date, through: Date, isQuiet: Bool = false) -> ChartSpan? {
        interval(from: from, through: through).map {
            ChartSpan(label, start: $0.lowerBound, end: $0.upperBound, isQuiet: isQuiet)
        }
    }

    // MARK: - Placing

    /// The part of `start…end` the axis covers, or nil when the span lies wholly outside it or has no length. A
    /// span that began before the axis is cut at its edge, not dropped and not drawn past it.
    func clipped(start: Double, end: Double) -> ClosedRange<Double>? {
        guard start.isFinite, end.isFinite, end > start else { return nil }
        let low = max(start, domain.lowerBound)
        let high = min(end, domain.upperBound)
        return high > low ? low...high : nil
    }

    /// A position as a share of the axis, 0 at its start to 1.
    func fraction(_ value: Double) -> Double {
        let span = domain.upperBound - domain.lowerBound
        guard span > 0, value.isFinite else { return 0 }
        return min(max((value - domain.lowerBound) / span, 0), 1)
    }
}

/// One interval on a ``ChartSpanAxis``: a stay at a place, a trip, a meeting.
public struct ChartSpan: Hashable, Sendable {
    /// What the callout says of it: "Home · 22:10–07:30".
    public var label: String
    public var start: Double
    public var end: Double
    /// Drawn a step back: time in transit between two stays.
    public var isQuiet: Bool

    public init(_ label: String, start: Double, end: Double, isQuiet: Bool = false) {
        self.label = label
        self.start = start
        self.end = end
        self.isQuiet = isQuiet
    }
}

/// One lane of spans: a day of the week, a city, a repository.
public struct ChartSpanRow: Hashable, Sendable {
    /// The row's name at the leading edge: "Mon 16", "Tokyo".
    public var label: String
    public var spans: [ChartSpan]

    public init(_ label: String, spans: [ChartSpan]) {
        self.label = label
        self.spans = spans
    }
}

/// Where the spans of ``MisotoSpanChart`` go in a plot of lanes, and which span a point lands on. Pure, so the
/// layout and the tap are tested without a view.
struct SpanRowsGeometry: Equatable, Sendable {
    /// The shortest a span is drawn: ten minutes of a day is a fraction of a point, and a stay that happened has
    /// to be visible.
    static let minimumSpan: CGFloat = 2
    /// How far outside a span a tap still counts as on it: most are far narrower than a fingertip.
    static let slop: CGFloat = 10

    let width: CGFloat
    let rowHeight: CGFloat
    let barHeight: CGFloat
    let rows: Int

    var height: CGFloat { CGFloat(rows) * rowHeight }

    func x(_ fraction: Double) -> CGFloat {
        CGFloat(fraction) * width
    }

    /// A row's lane, the full length of the axis.
    func track(row: Int) -> CGRect {
        CGRect(x: 0, y: CGFloat(row) * rowHeight + (rowHeight - barHeight) / 2, width: width, height: barHeight)
    }

    /// A span's bar: the part of it the axis covers, never thinner than ``minimumSpan`` and never past the
    /// lane's end.
    func bar(row: Int, covering range: ClosedRange<Double>, on axis: ChartSpanAxis) -> CGRect {
        let lane = track(row: row)
        let start = x(axis.fraction(range.lowerBound))
        let end = x(axis.fraction(range.upperBound))
        let length = max(end - start, Self.minimumSpan)
        let origin = max(min(start, lane.maxX - length), lane.minX)
        return CGRect(x: origin, y: lane.minY, width: length, height: lane.height)
    }

    /// The span under a point, as (row, span), from each row's bars. A tap names a bar it lands on or within
    /// ``slop`` of, in the row it is in; a scrub takes the nearest bar of the nearest row, and holds over a row
    /// with none.
    func hit(at point: CGPoint, bars: [[CGRect?]], pointer: ChartPointer) -> (row: Int, span: Int)? {
        guard rows > 0, bars.count == rows, rowHeight > 0 else { return nil }
        if pointer == .tap, point.y < 0 || point.y >= height { return nil }
        let row = min(max(Int(point.y / rowHeight), 0), rows - 1)
        let near = bars[row].indices.compactMap { index -> (index: Int, distance: CGFloat)? in
            guard let bar = bars[row][index] else { return nil }
            let distance = point.x < bar.minX ? bar.minX - point.x : max(point.x - bar.maxX, 0)
            return (index, distance)
        }
        guard let best = near.min(by: { $0.distance < $1.distance }) else { return nil }
        if pointer == .tap, best.distance > Self.slop { return nil }
        return (row, best.index)
    }
}

/// How a heat grid cuts its shade into steps.
public enum ChartHeatScale: Sendable, Hashable {
    /// Steps cut at the quartiles of the values present. A year of steps or of plays has one 30,000-step hike
    /// that would put every ordinary day in the palest step of a linear scale; this keeps the grid readable.
    case quantile
    /// Steps cut at quarters of the highest value: counts that stay within one order of magnitude.
    case linear
}

/// Which page a calendar heat grid of more than a year opens on.
public enum ChartHeatPage: Sendable, Hashable {
    /// The last year of the span: the default.
    case latest
    /// The year with the most in it. For counts that is the highest total; for a rate (whose values do not add
    /// up) the year with the most measured days, a later year as fully measured winning a tie, so a year worn
    /// every day does not lose to the last one for not being over yet.
    case busiest
    /// A calendar year by its number; the latest when the span has no such year.
    case year(Int)
}

/// Where a calendar heat grid prints the selected day and its value.
public enum ChartHeatReading: Sendable, Hashable {
    /// On a line of its own over the grid, above the square it names. The line keeps its height with nothing
    /// selected.
    case above
    /// In the legend's place under the grid, with no line reserved above: for a grid that sits straight under
    /// a heading of its own, where an empty line between the two reads as a gap.
    case legend
}

/// How a value becomes one of a heat grid's shade levels: 0 for nothing, 1 to 4 for something. The legend prints
/// the two ends, so the shade still has a number. Pure, so it is tested without a view.
struct HeatLevels: Equatable, Sendable {
    static let levels = 4

    let kind: ChartHeatScale
    /// The least value of each level, 1 to 4, ascending. Empty when nothing is above zero.
    let floors: [Double]
    /// The highest value, which the legend's dark end stands for.
    let peak: Double

    /// The least value above zero, which the legend's pale end stands for.
    var least: Double { floors.first ?? 0 }

    init(_ values: some Sequence<Double>, kind: ChartHeatScale) {
        self.kind = kind
        var distinct = Array(Set(values.filter { $0.isFinite && $0 > 0 })).sorted()
        let top = distinct.last ?? 0
        peak = top
        guard let least = distinct.first else {
            floors = []
            return
        }
        if kind == .linear {
            floors = [least, top / 4, top / 2, top * 3 / 4]
            return
        }
        // A handful of distinct values (a day either has a workout or it does not) are spread up the ramp so the
        // highest is always the darkest: one value is level 4, two are 2 and 4, three are 2, 3, 4.
        switch distinct.count {
        case 1: distinct = [least, least, least, least]
        case 2: distinct = [least, least, top, top]
        case 3: distinct = [least, least, distinct[1], top]
        default: break
        }
        let count = distinct.count
        floors = (0..<Self.levels).map { level in
            distinct[min(Int((Double(count * level) / Double(Self.levels)).rounded(.up)), count - 1)]
        }
    }

    /// 0 for no value or none above zero, else 1 to 4.
    func level(_ value: Double?) -> Int {
        guard let value, value.isFinite, value > 0, peak > 0 else { return 0 }
        switch kind {
        case .linear:
            return min(Self.levels, max(1, Int((value / peak * Double(Self.levels)).rounded(.up))))
        case .quantile:
            return min(Self.levels, max(1, floors.filter { $0 <= value }.count))
        }
    }
}

/// A run of consecutive days as a heat grid sees it: how many, which weekday row the first falls on, and where
/// its months and years begin. Everything else about the grid is integer arithmetic over these.
struct DayHeatCalendar: Equatable, Sendable {
    let count: Int
    /// The weekday row of day 0, 0...6 from the calendar's first weekday.
    let lead: Int
    /// The day each month piece begins on, ascending, the first always 0; and each piece's short name.
    let monthStarts: [Int]
    let monthNames: [String]
    /// The day each calendar-year piece begins on, ascending, the first always 0; and each piece's year.
    let yearStarts: [Int]
    let yearNames: [String]

    init(count: Int, lead: Int, monthStarts: [Int], monthNames: [String], yearStarts: [Int], yearNames: [String]) {
        self.count = count
        self.lead = lead
        self.monthStarts = monthStarts
        self.monthNames = monthNames
        self.yearStarts = yearStarts
        self.yearNames = yearNames
    }

    init(start: Date, count: Int, calendar: Calendar) {
        let first = calendar.startOfDay(for: start)
        var monthStarts: [Int] = []
        var monthNames: [String] = []
        var yearStarts: [Int] = []
        var yearNames: [String] = []
        var cursor = first
        var index = 0
        let symbols = calendar.shortMonthSymbols
        while index < count {
            let month = calendar.component(.month, from: cursor)
            monthStarts.append(index)
            monthNames.append(symbols.isEmpty ? "" : symbols[(month - 1) % symbols.count])
            if index == 0 || month == 1 {
                yearStarts.append(index)
                yearNames.append(String(calendar.component(.year, from: cursor)))
            }
            guard let next = calendar.dateInterval(of: .month, for: cursor)?.end,
                  let offset = calendar.dateComponents([.day], from: first, to: next).day, offset > index
            else { break }
            cursor = next
            index = offset
        }
        self.init(
            count: max(count, 0),
            lead: (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7,
            monthStarts: monthStarts,
            monthNames: monthNames,
            yearStarts: yearStarts,
            yearNames: yearNames
        )
    }

    /// The weekday row of `day`.
    func weekday(_ day: Int) -> Int {
        ((lead + day) % 7 + 7) % 7
    }

    /// The year that begins on `day`, when `day` is a first of January inside the span (not its first day).
    func yearBeginning(on day: Int) -> String? {
        guard day > 0, let index = yearStarts.firstIndex(of: day), yearNames.indices.contains(index) else { return nil }
        return yearNames[index]
    }
}

/// The day heat grid's arithmetic: how a span of days is cut into pages a reader steps through and bands that fit
/// a width, which week column and weekday row a day takes, and where its square goes. Pure, so the layout and
/// the tap are tested without a view.
enum DayHeatLayout {
    /// The longest span drawn as one page: 53 weeks. A longer one is paged by calendar year.
    static let singlePageDays = 371

    // MARK: - Pages and bands

    /// The pages of a span: itself when it is a year or less, else one page per calendar year, the first and
    /// the last cut to the span.
    static func pages(_ calendar: DayHeatCalendar) -> [Range<Int>] {
        guard calendar.count > 0 else { return [] }
        guard calendar.count > singlePageDays, calendar.yearStarts.count > 1 else { return [0..<calendar.count] }
        return pieces(calendar.yearStarts, in: 0..<calendar.count)
    }

    /// The month pieces of `page`, the ends cut to it.
    static func months(_ page: Range<Int>, calendar: DayHeatCalendar) -> [Range<Int>] {
        pieces(calendar.monthStarts, in: page)
    }

    /// A page cut into the fewest bands of whole months whose week columns each number `maxWeeks` or fewer, the
    /// months shared out evenly: a year on a phone is January to June over July to December. A year of weeks in
    /// one row is 5 pt squares nobody can tap.
    static func bands(_ page: Range<Int>, calendar: DayHeatCalendar, maxWeeks: Int) -> [Range<Int>] {
        let months = months(page, calendar: calendar)
        guard !months.isEmpty else { return [] }
        for count in 1...months.count {
            let size = Int((Double(months.count) / Double(count)).rounded(.up))
            let groups = stride(from: 0, to: months.count, by: size).map { start in
                months[start].lowerBound..<months[min(start + size, months.count) - 1].upperBound
            }
            if count == months.count || groups.allSatisfy({ weekCount($0, calendar: calendar) <= maxWeeks }) {
                return groups
            }
        }
        return months
    }

    /// The page with the most in it, or the last when nothing is in any.
    ///
    /// - Parameters:
    ///   - countsDays: For a rate, whose values do not add up: a page is weighed by its measured days, and a
    ///     later page as fully measured as the one with the most opens instead.
    ///   - today: Days after it have not happened and weigh nothing.
    static func busiestPage(_ pages: [Range<Int>], values: [Double?], countsDays: Bool, today: Int?) -> Int {
        var weights = [Double](repeating: 0, count: pages.count)
        for (index, page) in pages.enumerated() {
            for day in page where values.indices.contains(day) {
                if let today, day > today { continue }
                guard let value = values[day], value.isFinite else { continue }
                weights[index] += countsDays ? 1 : max(value, 0)
            }
        }
        var best = max(pages.count - 1, 0)
        var most = 0.0
        for (index, weight) in weights.enumerated() where weight > 0 && weight >= most {
            most = weight
            best = index
        }
        guard countsDays, most > 0 else { return best }
        func coverage(_ index: Int) -> Double {
            let end = today.map { min($0 + 1, pages[index].upperBound) } ?? pages[index].upperBound
            let length = end - pages[index].lowerBound
            return length > 0 ? weights[index] / Double(length) : 0
        }
        let bar = coverage(best)
        return pages.indices.last { $0 >= best && weights[$0] > 0 && coverage($0) >= bar } ?? best
    }

    /// The page a grid opens on.
    static func openingPage(
        _ opening: ChartHeatPage,
        pages: [Range<Int>],
        calendar: DayHeatCalendar,
        values: [Double?],
        countsDays: Bool,
        today: Int?
    ) -> Int {
        let latest = max(pages.count - 1, 0)
        switch opening {
        case .latest:
            return latest
        case .busiest:
            return busiestPage(pages, values: values, countsDays: countsDays, today: today)
        case .year(let year):
            // A paged span has one page per calendar year, in the order of the calendar's years.
            guard pages.count > 1, let index = calendar.yearNames.firstIndex(of: String(year)), pages.indices.contains(index) else { return latest }
            return index
        }
    }

    /// The column each month of `band` begins in, with what is printed over it: the month's name, or the year
    /// on a January when `crossesYears`, since two Decembers apart a month alone does not say which.
    static func monthHeaders(
        _ band: Range<Int>,
        calendar: DayHeatCalendar,
        crossesYears: Bool
    ) -> [(column: Int, name: String, isYear: Bool)] {
        var headers: [(column: Int, name: String, isYear: Bool)] = []
        for (index, start) in calendar.monthStarts.enumerated() {
            let end = index + 1 < calendar.monthStarts.count ? calendar.monthStarts[index + 1] : calendar.count
            guard start < band.upperBound, end > band.lowerBound else { continue }
            let column = slot(max(start, band.lowerBound), in: band, calendar: calendar).week
            if crossesYears, start >= band.lowerBound, let year = calendar.yearBeginning(on: start) {
                headers.append((column, year, true))
            } else {
                headers.append((column, index < calendar.monthNames.count ? calendar.monthNames[index] : "", false))
            }
        }
        return headers
    }

    /// Whether `page` holds a first of January after its own first day: two calendar years on one page.
    static func crossesYears(_ page: Range<Int>, calendar: DayHeatCalendar) -> Bool {
        calendar.yearStarts.contains { $0 > page.lowerBound && $0 < page.upperBound }
    }

    private static func pieces(_ starts: [Int], in range: Range<Int>) -> [Range<Int>] {
        var cuts = [range.lowerBound] + starts.filter { $0 > range.lowerBound && $0 < range.upperBound }
        cuts.append(range.upperBound)
        return zip(cuts, cuts.dropFirst()).compactMap { $0 < $1 ? $0..<$1 : nil }
    }

    // MARK: - Weeks

    /// How many week columns `band` takes.
    static func weekCount(_ band: Range<Int>, calendar: DayHeatCalendar) -> Int {
        guard !band.isEmpty else { return 0 }
        return (calendar.weekday(band.lowerBound) + band.count - 1) / 7 + 1
    }

    /// The week column and weekday row of `day` within `band`. A week that straddles two months is one column.
    static func slot(_ day: Int, in band: Range<Int>, calendar: DayHeatCalendar) -> (week: Int, weekday: Int) {
        ((calendar.weekday(band.lowerBound) + day - band.lowerBound) / 7, calendar.weekday(day))
    }

    /// The day in a slot of `band`, or nil for a slot before its first day or after its last.
    static func day(week: Int, weekday: Int, in band: Range<Int>, calendar: DayHeatCalendar) -> Int? {
        let day = band.lowerBound + week * 7 + weekday - calendar.weekday(band.lowerBound)
        return band.contains(day) ? day : nil
    }

    /// The column each month of `band` begins in, with the month's name: the first column for the month the
    /// band opens in, then the column holding each first of the month.
    static func monthLabels(_ band: Range<Int>, calendar: DayHeatCalendar) -> [(column: Int, name: String)] {
        var labels: [(column: Int, name: String)] = []
        for (index, start) in calendar.monthStarts.enumerated() {
            let end = index + 1 < calendar.monthStarts.count ? calendar.monthStarts[index + 1] : calendar.count
            guard start < band.upperBound, end > band.lowerBound else { continue }
            let column = slot(max(start, band.lowerBound), in: band, calendar: calendar).week
            labels.append((column, index < calendar.monthNames.count ? calendar.monthNames[index] : ""))
        }
        return labels
    }

    // MARK: - Geometry

    /// A page's bands at `width`, and where their squares go.
    static func board(
        _ page: Range<Int>,
        calendar: DayHeatCalendar,
        width: CGFloat,
        labelWidth: CGFloat,
        headerHeight: CGFloat,
        centresShortSpan: Bool = false
    ) -> (bands: [Range<Int>], metrics: Metrics) {
        let limit = Metrics.maxWeeks(width: width, labelWidth: labelWidth)
        let bands = bands(page, calendar: calendar, maxWeeks: limit)
        let metrics = Metrics(
            width: width,
            weeks: bands.map { weekCount($0, calendar: calendar) },
            labelWidth: labelWidth,
            headerHeight: headerHeight,
            centresShortSpan: centresShortSpan
        )
        return (bands, metrics)
    }

    /// Where the squares go at one width. Every band shares one square size, set by the widest, so the bands
    /// line up under each other.
    struct Metrics: Equatable, Sendable {
        static let gap: CGFloat = 2
        /// The smallest square a finger can still tell from its neighbour.
        static let minimumCell: CGFloat = 8.5
        /// The largest: a short span does not blow up into tiles.
        static let maximumCell: CGFloat = 18
        /// The largest for a centred span of `shortWeeks` columns or fewer: a month is five columns, and at
        /// 18 pt it is a stamp in the middle of a card.
        static let shortMaximumCell: CGFloat = 24
        static let shortWeeks = 8
        static let bandSpacing: CGFloat = 10
        /// Between the weekday initials and the first column.
        static let labelGap: CGFloat = 4

        /// The week columns of each band.
        let weeks: [Int]
        /// The weekday initials' gutter.
        let labelWidth: CGFloat
        /// The line the month names take over each band.
        let headerHeight: CGFloat
        let cell: CGFloat
        /// What is left of the width either side of the block when a short span is centred: it sits in the
        /// middle of its card, not against one edge with the rest left blank. Zero otherwise.
        let inset: CGFloat

        /// The most week columns a band may have at `width`.
        static func maxWeeks(width: CGFloat, labelWidth: CGFloat) -> Int {
            let room = width - labelWidth - labelGap
            return max(Int((room + gap) / (minimumCell + gap)), 6)
        }

        /// - Parameter centresShortSpan: Centres a block narrower than `width`, and lets the squares of one
        ///   band of ``shortWeeks`` columns or fewer grow to ``shortMaximumCell``.
        init(width: CGFloat, weeks: [Int], labelWidth: CGFloat, headerHeight: CGFloat, centresShortSpan: Bool = false) {
            self.weeks = weeks
            self.labelWidth = labelWidth
            self.headerHeight = headerHeight
            let widest = CGFloat(max(weeks.max() ?? 1, 1))
            let room = width - labelWidth - Self.labelGap
            let isShort = centresShortSpan && weeks.count == 1 && Int(widest) <= Self.shortWeeks
            let cell = min(max((room - (widest - 1) * Self.gap) / widest, 1), isShort ? Self.shortMaximumCell : Self.maximumCell)
            self.cell = cell
            let used = widest * (cell + Self.gap) - Self.gap
            inset = centresShortSpan ? max(((room - used) / 2).rounded(.down), 0) : 0
        }

        private var pitch: CGFloat { cell + Self.gap }
        var bandHeight: CGFloat { headerHeight + 7 * cell + 6 * Self.gap }

        var height: CGFloat {
            let count = CGFloat(weeks.count)
            return count * bandHeight + max(count - 1, 0) * Self.bandSpacing
        }

        func bandY(_ band: Int) -> CGFloat {
            CGFloat(band) * (bandHeight + Self.bandSpacing)
        }

        /// The squares of one band, its header and gutter left out.
        func gridFrame(band: Int) -> CGRect {
            let columns = CGFloat(weeks.indices.contains(band) ? weeks[band] : 0)
            return CGRect(
                x: inset + labelWidth + Self.labelGap,
                y: bandY(band) + headerHeight,
                width: max(columns * pitch - Self.gap, 0),
                height: 7 * pitch - Self.gap
            )
        }

        func frame(band: Int, week: Int, weekday: Int) -> CGRect {
            let grid = gridFrame(band: band)
            return CGRect(x: grid.minX + CGFloat(week) * pitch, y: grid.minY + CGFloat(weekday) * pitch, width: cell, height: cell)
        }

        /// The slot under a point. A tap names only a square it lands on; a scrub takes the nearest slot of the
        /// nearest band, however far off the grid the finger strays.
        func index(at point: CGPoint, nearest: Bool = false) -> (band: Int, week: Int, weekday: Int)? {
            guard !weeks.isEmpty else { return nil }
            let band: Int
            if let hit = weeks.indices.first(where: { gridFrame(band: $0).contains(point) }) {
                band = hit
            } else if nearest {
                band = weeks.indices.min { distance(point.y, to: gridFrame(band: $0)) < distance(point.y, to: gridFrame(band: $1)) } ?? 0
            } else {
                return nil
            }
            let grid = gridFrame(band: band)
            guard grid.width > 0 else { return nil }
            let x = min(max(point.x - grid.minX, 0), grid.width - 0.01)
            let y = min(max(point.y - grid.minY, 0), grid.height - 0.01)
            return (band, Int(x / pitch), Int(y / pitch))
        }

        private func distance(_ y: CGFloat, to rect: CGRect) -> CGFloat {
            y < rect.minY ? rect.minY - y : max(y - rect.maxY, 0)
        }
    }
}
