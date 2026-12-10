import Foundation
import WeatherKit

/// Where the weather comes from: WeatherKit on the device (``WeatherKitProvider``), or an app's own fixtures, which
/// touch neither the network nor the location.
public protocol WeatherProvider: Sendable {
    /// Nil when the provider reads the real location, so the store follows the app's location grant; a fixture
    /// answers for itself.
    var locationOverride: WeatherLocationAccess? { get }

    /// The sky now, today's range and the next hour's precipitation.
    func reading() async throws -> WeatherReading

    /// The attribution to show beside it.
    func credit() async throws -> WeatherCredit

    /// The condition in words, in `locale`'s language where the provider can choose it.
    func conditionText(_ condition: WeatherCondition, locale: Locale) -> String
}
