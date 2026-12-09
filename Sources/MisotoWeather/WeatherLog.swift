import Foundation
import os

/// The kit's weather log, under the host app's subsystem so it reads beside the app's own lines.
enum WeatherLog {
    static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "MisotoWeather", category: "weather")
}
