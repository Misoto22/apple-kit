import Foundation

/// When the weather is fetched again and when it is too old to show. Pure, so the clock can be moved in tests. There
/// is no background fetch: a refresh is considered only when the app comes to the front or the switch is turned on.
public struct WeatherCachePolicy: Equatable, Sendable {
    /// A reading younger than this is reused when the app comes back.
    public var refreshAfter: TimeInterval
    /// A reading older than this is not shown at all; the icon falls back.
    public var staleAfter: TimeInterval
    /// After an attempt, failed or not, the next waits at least this long, so flicking in and out of the app does not
    /// hammer WeatherKit.
    public var retryAfter: TimeInterval

    public init(refreshAfter: TimeInterval, staleAfter: TimeInterval, retryAfter: TimeInterval) {
        self.refreshAfter = refreshAfter
        self.staleAfter = staleAfter
        self.retryAfter = retryAfter
    }

    /// Refresh after 30 minutes, stale after 3 hours, retry after 5 minutes.
    public static let standard = WeatherCachePolicy(refreshAfter: 30 * 60, staleAfter: 3 * 60 * 60, retryAfter: 5 * 60)

    public func needsRefresh(asOf: Date?, lastAttempt: Date?, now: Date) -> Bool {
        if let lastAttempt, Self.elapsed(since: lastAttempt, now: now) < retryAfter {
            return false
        }
        guard let asOf else { return true }
        return Self.elapsed(since: asOf, now: now) >= refreshAfter
    }

    /// A reading from the future is clock skew, not an old reading.
    public func isStale(asOf: Date, now: Date) -> Bool {
        Self.elapsed(since: asOf, now: now) > staleAfter
    }

    /// Seconds until `asOf` turns stale; zero once it has.
    public func timeUntilStale(asOf: Date, now: Date) -> TimeInterval {
        max(staleAfter - Self.elapsed(since: asOf, now: now), 0)
    }

    private static func elapsed(since date: Date, now: Date) -> TimeInterval {
        max(now.timeIntervalSince(date), 0)
    }
}
