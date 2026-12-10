import Testing
import WeatherKit
@testable import MisotoWeather

/// The table from WeatherKit's conditions to the ten families, checked case by case, day and night; and the frame
/// names an app's catalog holds.
struct WeatherFamilyTests {
    /// Every condition WeatherKit knows, as the table groups them.
    static let dayTable: [WeatherCondition: WeatherFamily] = [
        .clear: .clear, .mostlyClear: .clear, .hot: .clear,
        .partlyCloudy: .partlyCloudy, .sunShowers: .partlyCloudy, .sunFlurries: .partlyCloudy,
        .mostlyCloudy: .cloudy, .cloudy: .cloudy,
        .foggy: .fog, .haze: .fog, .smoky: .fog, .blowingDust: .fog,
        .breezy: .wind, .windy: .wind, .hurricane: .wind, .tropicalStorm: .wind,
        .drizzle: .rain, .rain: .rain, .heavyRain: .rain, .freezingDrizzle: .rain, .freezingRain: .rain,
        .isolatedThunderstorms: .thunder, .scatteredThunderstorms: .thunder,
        .strongStorms: .thunder, .thunderstorms: .thunder,
        .snow: .snow, .flurries: .snow, .heavySnow: .snow, .sleet: .snow, .wintryMix: .snow,
        .hail: .snow, .blizzard: .snow, .blowingSnow: .snow, .frigid: .snow,
    ]

    @Test func theTableCoversEveryCondition() {
        #expect(WeatherCondition.allCases.count == 34)
        #expect(Set(WeatherCondition.allCases) == Set(Self.dayTable.keys))
    }

    static let conditionNames = WeatherCondition.allCases.map(\.rawValue)

    @Test(arguments: conditionNames)
    func byDayEachConditionHasItsFamily(_ name: String) throws {
        let condition = try #require(WeatherCondition(rawValue: name))
        #expect(WeatherFamily(condition: condition, isDaylight: true) == Self.dayTable[condition])
    }

    /// Only the two skies with a sun in them change at night.
    @Test(arguments: conditionNames)
    func atNightOnlyTheSunnySkiesTurnToTheMoon(_ name: String) throws {
        let condition = try #require(WeatherCondition(rawValue: name))
        let expected: WeatherFamily?
        switch Self.dayTable[condition] {
        case .clear: expected = .clearNight
        case .partlyCloudy: expected = .partlyCloudyNight
        case let other: expected = other
        }
        #expect(WeatherFamily(condition: condition, isDaylight: false) == expected)
    }

    @Test func tenFamiliesOfFourFrames() {
        #expect(WeatherFamily.allCases.count == 10)
        #expect(Set(WeatherFamily.allCases.map(\.rawValue)).count == 10)
        #expect(WeatherFamily.frameCount == 4)
    }

    @Test func assetNamesTakeTheAppsPrefix() {
        let catalog = WeatherFrameCatalog(prefix: "Weather")
        #expect(catalog.assetName(.rain, frame: 0, filled: false) == "Weather/rain-1-outline")
        #expect(catalog.assetName(.partlyCloudyNight, frame: 3, filled: true) == "Weather/partly-cloudy-night-4-filled")
        #expect(WeatherFrameCatalog(prefix: "Sky").assetName(.snow, frame: 1, filled: false) == "Sky/snow-2-outline")
        #expect(WeatherFrameCatalog(prefix: "").assetName(.fog, frame: 2, filled: true) == "fog-3-filled")
    }

    /// The index wraps, so a player can never ask for a frame that is not there.
    @Test func framesWrap() {
        let catalog = WeatherFrameCatalog(prefix: "Weather")
        #expect(catalog.assetName(.clear, frame: 4, filled: false) == "Weather/clear-1-outline")
        #expect(catalog.assetName(.clear, frame: -1, filled: false) == "Weather/clear-4-outline")
        #expect(WeatherFamily.wrappedFrame(9) == 1)
    }

    /// Ten families, four frames, two weights: eighty distinct images.
    @Test func theCatalogListsEightyFrames() {
        let names = WeatherFrameCatalog(prefix: "Weather").allAssetNames
        #expect(names.count == 80)
        #expect(Set(names).count == 80)
        #expect(names.allSatisfy { $0.hasPrefix("Weather/") })
    }

    /// Hail falls with rain; only snow, sleet and the mix read as snow.
    @Test func onlyFrozenPrecipitationReadsAsSnow() {
        #expect(WeatherKitProvider.isSnow(.snow))
        #expect(WeatherKitProvider.isSnow(.sleet))
        #expect(WeatherKitProvider.isSnow(.mixed))
        #expect(!WeatherKitProvider.isSnow(.rain))
        #expect(!WeatherKitProvider.isSnow(.hail))
        #expect(!WeatherKitProvider.isSnow(.none))
    }
}
