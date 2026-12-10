import Foundation
import Testing
import MisotoWeather

/// Meteorological seasons: whole months, three to a season, flipped south of the equator.
struct SeasonTests {
    static let northern: [Int: Season] = [
        12: .winter, 1: .winter, 2: .winter,
        3: .spring, 4: .spring, 5: .spring,
        6: .summer, 7: .summer, 8: .summer,
        9: .autumn, 10: .autumn, 11: .autumn,
    ]

    @Test(arguments: 1...12)
    func eachMonthHasItsNorthernSeason(_ month: Int) {
        #expect(Season(month: month, hemisphere: .northern) == Self.northern[month])
    }

    @Test(arguments: 1...12)
    func theSouthFlipsEveryMonth(_ month: Int) throws {
        let north = try #require(Self.northern[month])
        #expect(Season(month: month, hemisphere: .southern) == north.opposite)
        #expect(Season(month: month, hemisphere: .southern) != north)
    }

    @Test func oppositesPairUp() {
        #expect(Season.spring.opposite == .autumn)
        #expect(Season.summer.opposite == .winter)
        for season in Season.allCases {
            #expect(season.opposite.opposite == season)
        }
    }

    /// The month is read in the given time zone: the same instant is still February in London and already March in
    /// Sydney.
    @Test func theBoundaryFollowsTheTimeZone() throws {
        let london = try #require(TimeZone(identifier: "Europe/London"))
        let sydney = try #require(TimeZone(identifier: "Australia/Sydney"))
        // 2026-02-28 20:00 UTC is 2026-03-01 07:00 in Sydney.
        let instant = try #require(ISO8601DateFormatter().date(from: "2026-02-28T20:00:00Z"))
        #expect(Season(date: instant, hemisphere: .northern, timeZone: london) == .winter)
        #expect(Season(date: instant, hemisphere: .northern, timeZone: sydney) == .spring)
        #expect(Season(date: instant, hemisphere: .southern, timeZone: london) == .summer)
        #expect(Season(date: instant, hemisphere: .southern, timeZone: sydney) == .autumn)
    }

    @Test func theFirstAndLastDaysOfASeason() throws {
        let utc = try #require(TimeZone(identifier: "UTC"))
        let formatter = ISO8601DateFormatter()
        let lastOfMay = try #require(formatter.date(from: "2026-05-31T23:59:59Z"))
        let firstOfJune = try #require(formatter.date(from: "2026-06-01T00:00:00Z"))
        #expect(Season(date: lastOfMay, hemisphere: .northern, timeZone: utc) == .spring)
        #expect(Season(date: firstOfJune, hemisphere: .northern, timeZone: utc) == .summer)
        #expect(Season(date: lastOfMay, hemisphere: .southern, timeZone: utc) == .autumn)
        #expect(Season(date: firstOfJune, hemisphere: .southern, timeZone: utc) == .winter)
    }

    @Test func monthsWrap() {
        #expect(Season(month: 13, hemisphere: .northern) == .winter)
        #expect(Season(month: 0, hemisphere: .northern) == .winter)
        #expect(Season(month: -9, hemisphere: .northern) == .spring)
    }

    @Test func theHemisphereOfALatitude() {
        #expect(Hemisphere(latitude: -33.87) == .southern)
        #expect(Hemisphere(latitude: 51.5) == .northern)
        #expect(Hemisphere(latitude: 0) == .northern)
        #expect(Hemisphere(latitude: -0.0001) == .southern)
    }
}
