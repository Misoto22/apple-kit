import CoreLocation
import Foundation
import WeatherKit

/// The real weather: WeatherKit, called from the device for its approximate position. Nothing here reaches an app's
/// own server. The app needs the WeatherKit capability and entitlement.
public struct WeatherKitProvider: WeatherProvider {
    public let locator: DeviceLocator

    public init(locator: DeviceLocator) {
        self.locator = locator
    }

    public var locationOverride: WeatherLocationAccess? { nil }

    public func reading() async throws -> WeatherReading {
        let position = try await locator.position()
        let now = Date()
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? now.addingTimeInterval(86_400)
        do {
            let (current, days, hours) = try await WeatherService.shared.weather(
                for: position,
                including: .current,
                .daily(startDate: today, endDate: tomorrow),
                .hourly(startDate: now, endDate: now.addingTimeInterval(2 * 60 * 60))
            )
            let day = days.first { calendar.isDate($0.date, inSameDayAs: now) } ?? days.first
            let hour = hours.first { $0.date > now } ?? hours.first
            return WeatherReading(
                condition: current.condition,
                isDaylight: current.isDaylight,
                temperature: current.temperature,
                high: day?.highTemperature,
                low: day?.lowTemperature,
                precipitationChance: hour?.precipitationChance,
                precipitationIsSnow: hour.map { Self.isSnow($0.precipitation) } ?? false,
                asOf: current.date
            )
        } catch {
            WeatherLog.logger.error("weather request failed: \(error.localizedDescription, privacy: .public)")
            throw WeatherUnavailable.service(error.localizedDescription)
        }
    }

    public func credit() async throws -> WeatherCredit {
        do {
            return WeatherCredit(try await WeatherService.shared.attribution)
        } catch {
            WeatherLog.logger.error("attribution request failed: \(error.localizedDescription, privacy: .public)")
            throw WeatherUnavailable.service(error.localizedDescription)
        }
    }

    /// WeatherKit words its conditions in the app's launch language; an in-app language switch reaches them at the
    /// next launch.
    public func conditionText(_ condition: WeatherCondition, locale: Locale) -> String {
        condition.description
    }

    /// Hail falls with rain, so only snow, sleet and the rain-snow mix read as snow.
    static func isSnow(_ precipitation: Precipitation) -> Bool {
        switch precipitation {
        case .snow, .sleet, .mixed: return true
        case .none, .rain, .hail: return false
        @unknown default: return false
        }
    }
}
