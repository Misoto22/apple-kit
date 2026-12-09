import Foundation
import WeatherKit

/// One look at the sky over the device. It never names the place it was fetched for.
public struct WeatherReading: Equatable, Sendable {
    public let condition: WeatherCondition
    public let isDaylight: Bool
    public let temperature: Measurement<UnitTemperature>
    /// Today's high and low; nil when the forecast carried no day.
    public let high: Measurement<UnitTemperature>?
    public let low: Measurement<UnitTemperature>?
    /// The chance of precipitation in the next hour, 0...1; nil when the forecast carried no hour.
    public let precipitationChance: Double?
    /// Whether that precipitation falls as snow, sleet or a mix, which reads differently from rain.
    public let precipitationIsSnow: Bool
    /// When WeatherKit observed the conditions.
    public let asOf: Date

    public init(
        condition: WeatherCondition,
        isDaylight: Bool,
        temperature: Measurement<UnitTemperature>,
        high: Measurement<UnitTemperature>?,
        low: Measurement<UnitTemperature>?,
        precipitationChance: Double?,
        precipitationIsSnow: Bool,
        asOf: Date
    ) {
        self.condition = condition
        self.isDaylight = isDaylight
        self.temperature = temperature
        self.high = high
        self.low = low
        self.precipitationChance = precipitationChance
        self.precipitationIsSnow = precipitationIsSnow
        self.asOf = asOf
    }

    /// The glyph family this sky is drawn with.
    public var family: WeatherFamily {
        WeatherFamily(condition: condition, isDaylight: isDaylight)
    }
}
