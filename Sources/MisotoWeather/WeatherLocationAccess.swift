import CoreLocation

/// Whether the weather may read the device's position.
public enum WeatherLocationAccess: Equatable, Sendable {
    case allowed
    case denied
    case notAsked

    public init(_ status: CLAuthorizationStatus) {
        switch status {
        case .authorizedAlways, .authorizedWhenInUse: self = .allowed
        case .notDetermined: self = .notAsked
        default: self = .denied
        }
    }
}

/// The location grant as the app knows it from its own Core Location delegate. The weather reads it and never asks
/// `CLLocationManager.authorizationStatus` itself, which can hold the main thread at launch.
public struct WeatherLocationGrant: Equatable, Sendable {
    public var status: CLAuthorizationStatus
    /// Whether Core Location has answered in this run. Until it has, the grant is the previous run's: shown, never
    /// acted on.
    public var isLive: Bool

    public init(status: CLAuthorizationStatus, isLive: Bool) {
        self.status = status
        self.isLive = isLive
    }

    /// Core Location's answer in this run.
    public static func live(_ status: CLAuthorizationStatus) -> WeatherLocationGrant {
        WeatherLocationGrant(status: status, isLive: true)
    }

    public var access: WeatherLocationAccess { WeatherLocationAccess(status) }
}
