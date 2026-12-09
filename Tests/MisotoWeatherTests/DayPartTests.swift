import Foundation
import Testing
import MisotoWeather

/// Morning 05–10, day 10–16, dusk 16–19, night 19–05, each including its start hour and excluding its end.
struct DayPartTests {
    static let expected: [DayPart] = [
        .night, .night, .night, .night, .night, // 00–04
        .morning, .morning, .morning, .morning, .morning, // 05–09
        .day, .day, .day, .day, .day, .day, // 10–15
        .dusk, .dusk, .dusk, // 16–18
        .night, .night, .night, .night, .night, // 19–23
    ]

    @Test(arguments: 0..<24)
    func eachHourHasItsPart(_ hour: Int) {
        #expect(DayPart(hour: hour) == Self.expected[hour])
    }

    @Test func theBoundariesBelongToThePartTheyStart() throws {
        let utc = try #require(TimeZone(identifier: "UTC"))
        let formatter = ISO8601DateFormatter()
        func part(_ time: String) throws -> DayPart {
            DayPart(date: try #require(formatter.date(from: "2026-12-10T\(time)Z")), timeZone: utc)
        }
        #expect(try part("04:59:59") == .night)
        #expect(try part("05:00:00") == .morning)
        #expect(try part("09:59:59") == .morning)
        #expect(try part("10:00:00") == .day)
        #expect(try part("15:59:59") == .day)
        #expect(try part("16:00:00") == .dusk)
        #expect(try part("18:59:59") == .dusk)
        #expect(try part("19:00:00") == .night)
        #expect(try part("00:00:00") == .night)
    }

    /// The same instant is morning in Sydney and night in London.
    @Test func theHourIsReadInTheTimeZone() throws {
        let instant = try #require(ISO8601DateFormatter().date(from: "2026-12-09T20:30:00Z"))
        let sydney = try #require(TimeZone(identifier: "Australia/Sydney")) // UTC+11 in December
        let london = try #require(TimeZone(identifier: "Europe/London"))
        #expect(DayPart(date: instant, timeZone: sydney) == .morning)
        #expect(DayPart(date: instant, timeZone: london) == .night)
    }

    @Test func hoursWrap() {
        #expect(DayPart(hour: 24) == .night)
        #expect(DayPart(hour: 29) == .morning)
        #expect(DayPart(hour: -1) == .night)
        #expect(DayPart(hour: -8) == .dusk)
    }
}
