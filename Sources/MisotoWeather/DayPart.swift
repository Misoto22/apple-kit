import Foundation

/// The part of the day an hour falls in, by the local clock: morning 05:00–10:00, day 10:00–16:00, dusk 16:00–19:00,
/// night 19:00–05:00. Each part includes its start hour and excludes its end.
public enum DayPart: String, CaseIterable, Sendable, Codable {
    case morning
    case day
    case dusk
    case night

    /// The part of the day `date` falls in, with the hour read in `timeZone`.
    public init(date: Date, timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        self.init(hour: calendar.component(.hour, from: date))
    }

    /// The part of the day of an hour, 0...23. An hour outside 0...23 wraps.
    public init(hour: Int) {
        switch (hour % 24 + 24) % 24 {
        case 5..<10: self = .morning
        case 10..<16: self = .day
        case 16..<19: self = .dusk
        default: self = .night
        }
    }
}
