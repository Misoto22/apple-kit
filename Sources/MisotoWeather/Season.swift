import Foundation

/// Which half of the globe a place is in; the seasons of the two halves are six months apart.
public enum Hemisphere: String, CaseIterable, Sendable, Codable {
    case northern
    case southern

    /// The hemisphere of a latitude in degrees; the equator counts as northern.
    public init(latitude: Double) {
        self = latitude < 0 ? .southern : .northern
    }
}

/// The meteorological season: whole months, three to a season. In the northern hemisphere spring is March to May,
/// summer June to August, autumn September to November and winter December to February; the southern hemisphere flips
/// them.
public enum Season: String, CaseIterable, Sendable, Codable {
    case spring
    case summer
    case autumn
    case winter

    /// The season `date` falls in, in `hemisphere`, with the month read in `timeZone`.
    public init(date: Date, hemisphere: Hemisphere, timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        self.init(month: calendar.component(.month, from: date), hemisphere: hemisphere)
    }

    /// The season of a Gregorian month, 1...12, in `hemisphere`. A month outside 1...12 wraps.
    public init(month: Int, hemisphere: Hemisphere) {
        let wrapped = ((month - 1) % 12 + 12) % 12 + 1
        let northern: Season
        switch wrapped {
        case 3...5: northern = .spring
        case 6...8: northern = .summer
        case 9...11: northern = .autumn
        default: northern = .winter
        }
        self = hemisphere == .northern ? northern : northern.opposite
    }

    /// The season on the other side of the equator at the same moment.
    public var opposite: Season {
        switch self {
        case .spring: .autumn
        case .summer: .winter
        case .autumn: .spring
        case .winter: .summer
        }
    }
}
