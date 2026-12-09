/// Why there is no weather to show. An icon or card simply falls back; a settings page may name it.
public enum WeatherUnavailable: Error, Equatable, Sendable {
    /// Location access was refused, or has not been asked for yet: the weather never asks by itself.
    case locationDenied
    /// Access is granted but no position arrived in time, or Core Location has not yet answered in this run.
    case locationUnknown
    /// WeatherKit refused or could not be reached; the detail is for the log, never for the screen.
    case service(String)
}
