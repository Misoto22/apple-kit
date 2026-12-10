import CoreLocation
import Foundation

/// One approximate position for the weather, read under the grant the app learned from its Core Location delegate:
/// a recent fix, a fresh one, or failing that the last one the device knew. It never asks for permission, never
/// records, and hands the position straight to the caller without keeping it.
@MainActor
public final class DeviceLocator {
    /// A system fix younger than this is close enough for the weather.
    public static let recentEnough: TimeInterval = 15 * 60
    /// How long a fresh fix may take before the weather gives up.
    public static let fixTimeout: Duration = .seconds(10)

    private let grant: @MainActor () -> WeatherLocationGrant
    /// Built on first use, so a background launch that never shows weather never creates it.
    private lazy var manager = CLLocationManager()

    /// - Parameter grant: the app's current location grant, read again on every call.
    public init(grant: @escaping @MainActor () -> WeatherLocationGrant) {
        self.grant = grant
    }

    /// The position to fetch the weather for.
    /// - Throws: ``WeatherUnavailable/locationDenied`` or ``WeatherUnavailable/locationUnknown``.
    public func position() async throws -> CLLocation {
        try Self.checkAccess(grant())
        if let last = manager.location, Date().timeIntervalSince(last.timestamp) < Self.recentEnough {
            return last
        }
        if let fix = try await Self.firstFix() {
            return fix
        }
        // No fresh fix in time (indoors, or the radio asleep). The last place the device knew is close enough for a
        // forecast, and better than no weather until the next return to the app.
        if let last = manager.location {
            return last
        }
        throw WeatherUnavailable.locationUnknown
    }

    /// Only a live when-in-use or always grant lets the weather read a position. A remembered grant is the previous
    /// run's and is never acted on. Not asked counts as refused, because the weather never asks.
    public nonisolated static func checkAccess(_ grant: WeatherLocationGrant) throws {
        guard grant.isLive else { throw WeatherUnavailable.locationUnknown }
        guard grant.access == .allowed else { throw WeatherUnavailable.locationDenied }
    }

    /// The first live update that carries a position, or nil at the timeout. Leaving the loop ends the updates.
    private nonisolated static func firstFix() async throws -> CLLocation? {
        try await withThrowingTaskGroup(of: CLLocation?.self) { group in
            group.addTask {
                for try await update in CLLocationUpdate.liveUpdates() {
                    if let location = update.location { return location }
                }
                return nil
            }
            group.addTask {
                try await Task.sleep(for: fixTimeout)
                return nil
            }
            defer { group.cancelAll() }
            guard let first = try await group.next() else { return nil }
            return first
        }
    }
}
