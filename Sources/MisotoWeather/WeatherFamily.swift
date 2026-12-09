import WeatherKit

/// The ten weather glyphs WeatherKit's conditions are drawn with: eight kinds of sky, two of which change to a moon at
/// night. An app keys its tab icon frames and any other weather glyph by it; the drawing itself stays in the app.
public enum WeatherFamily: String, CaseIterable, Sendable, Codable {
    case clear
    case clearNight = "clear-night"
    case partlyCloudy = "partly-cloudy"
    case partlyCloudyNight = "partly-cloudy-night"
    case cloudy
    case fog
    case wind
    case rain
    case thunder
    case snow

    /// Frames per tab icon loop; frame 0 is the rest pose.
    public static let frameCount = 4

    /// The family for a condition, day or night. A condition WeatherKit adds later reads as ``cloudy``: a sky nobody
    /// drew is still a sky.
    public init(condition: WeatherCondition, isDaylight: Bool) {
        let day = Self.dayFamily(condition)
        switch (day, isDaylight) {
        case (.clear, false): self = .clearNight
        case (.partlyCloudy, false): self = .partlyCloudyNight
        default: self = day
        }
    }

    /// The frame index wrapped into `0..<frameCount`, so a player can never ask for a frame that is not there.
    public static func wrappedFrame(_ frame: Int) -> Int {
        (frame % frameCount + frameCount) % frameCount
    }

    // One family to a line, so a reviewer can check the table.
    private static func dayFamily(_ condition: WeatherCondition) -> WeatherFamily {
        switch condition {
        case .clear, .mostlyClear, .hot:
            return .clear
        case .partlyCloudy, .sunShowers, .sunFlurries:
            return .partlyCloudy
        case .mostlyCloudy, .cloudy:
            return .cloudy
        case .foggy, .haze, .smoky, .blowingDust:
            return .fog
        case .breezy, .windy, .hurricane, .tropicalStorm:
            return .wind
        case .drizzle, .rain, .heavyRain, .freezingDrizzle, .freezingRain:
            return .rain
        case .isolatedThunderstorms, .scatteredThunderstorms, .strongStorms, .thunderstorms:
            return .thunder
        case .snow, .flurries, .heavySnow, .sleet, .wintryMix, .hail, .blizzard, .blowingSnow, .frigid:
            return .snow
        @unknown default:
            return .cloudy
        }
    }
}
