import Foundation
import WeatherKit

/// The last good reading as it is kept across launches: the sky, the numbers in Celsius, when, and the attribution.
/// Deliberately no coordinates: the weather cache must never become a location history.
struct WeatherRecord: Codable, Equatable {
    var condition: String
    var isDaylight: Bool
    var celsius: Double
    var highCelsius: Double?
    var lowCelsius: Double?
    var precipitationChance: Double?
    var precipitationIsSnow: Bool
    var asOf: Date
    var credit: WeatherCredit?

    init(_ reading: WeatherReading, credit: WeatherCredit?) {
        condition = reading.condition.rawValue
        isDaylight = reading.isDaylight
        celsius = reading.temperature.converted(to: .celsius).value
        highCelsius = reading.high?.converted(to: .celsius).value
        lowCelsius = reading.low?.converted(to: .celsius).value
        precipitationChance = reading.precipitationChance
        precipitationIsSnow = reading.precipitationIsSnow
        asOf = reading.asOf
        self.credit = credit
    }

    /// Nil when the stored condition is one this build does not know.
    var reading: WeatherReading? {
        guard let condition = WeatherCondition(rawValue: condition) else { return nil }
        return WeatherReading(
            condition: condition,
            isDaylight: isDaylight,
            temperature: Measurement(value: celsius, unit: .celsius),
            high: highCelsius.map { Measurement(value: $0, unit: .celsius) },
            low: lowCelsius.map { Measurement(value: $0, unit: .celsius) },
            precipitationChance: precipitationChance,
            precipitationIsSnow: precipitationIsSnow,
            asOf: asOf
        )
    }
}
