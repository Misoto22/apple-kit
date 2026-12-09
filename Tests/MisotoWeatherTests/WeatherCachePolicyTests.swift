import Foundation
import Testing
@testable import MisotoWeather

/// When the weather is fetched and when it is too old to show, with the clock moved by hand.
struct WeatherCachePolicyTests {
    private let now = Date(timeIntervalSince1970: 1_789_000_000)
    private let policy = WeatherCachePolicy.standard

    private func ago(_ minutes: Double) -> Date { now.addingTimeInterval(-minutes * 60) }

    @Test func theStandardIntervals() {
        #expect(policy.refreshAfter == 30 * 60)
        #expect(policy.staleAfter == 3 * 60 * 60)
        #expect(policy.retryAfter == 5 * 60)
    }

    @Test func nothingKeptIsFetched() {
        #expect(policy.needsRefresh(asOf: nil, lastAttempt: nil, now: now))
    }

    @Test func aReadingIsReusedForHalfAnHour() {
        #expect(!policy.needsRefresh(asOf: ago(29), lastAttempt: ago(29), now: now))
        #expect(policy.needsRefresh(asOf: ago(30), lastAttempt: ago(30), now: now))
        #expect(policy.needsRefresh(asOf: ago(200), lastAttempt: ago(200), now: now))
    }

    /// A failed attempt is not retried on every flick back into the app.
    @Test func anAttemptHoldsTheNextOneForFiveMinutes() {
        #expect(!policy.needsRefresh(asOf: nil, lastAttempt: ago(4), now: now))
        #expect(policy.needsRefresh(asOf: nil, lastAttempt: ago(5), now: now))
        #expect(!policy.needsRefresh(asOf: ago(90), lastAttempt: ago(1), now: now))
    }

    @Test func staleOnlyPastThreeHours() {
        #expect(!policy.isStale(asOf: ago(180), now: now))
        #expect(policy.isStale(asOf: ago(181), now: now))
        #expect(policy.timeUntilStale(asOf: ago(170), now: now) == 10 * 60)
        #expect(policy.timeUntilStale(asOf: ago(200), now: now) == 0)
    }

    /// A reading stamped ahead of the device's clock is skew, not age.
    @Test func aReadingFromTheFutureIsFresh() {
        let ahead = now.addingTimeInterval(10 * 60)
        #expect(!policy.isStale(asOf: ahead, now: now))
        #expect(!policy.needsRefresh(asOf: ahead, lastAttempt: nil, now: now))
    }

    @Test func aCustomPolicyKeepsItsOwnIntervals() {
        let tight = WeatherCachePolicy(refreshAfter: 60, staleAfter: 120, retryAfter: 10)
        #expect(tight.needsRefresh(asOf: ago(1), lastAttempt: nil, now: now))
        #expect(tight.isStale(asOf: ago(2.1), now: now))
    }
}
