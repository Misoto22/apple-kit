import CoreLocation
import Foundation
import Testing
@testable import MisotoWeather

/// The weather reads its position under the app's grant, which its Core Location delegate delivers, and never reads
/// `authorizationStatus` itself. A remembered grant is not acted on, and the weather never asks. Every refusal here
/// comes before Core Location or WeatherKit is reached.
@MainActor
struct DeviceLocatorTests {
    @Test(arguments: CLAuthorizationStatus.allowingWeather)
    func aLiveGrantLetsTheWeatherRead(_ status: CLAuthorizationStatus) throws {
        try DeviceLocator.checkAccess(.live(status))
    }

    /// Not asked is refused too: asking is the app's business.
    @Test(arguments: [CLAuthorizationStatus.denied, .restricted, .notDetermined])
    func anyOtherLiveGrantIsRefused(_ status: CLAuthorizationStatus) {
        #expect(throws: WeatherUnavailable.locationDenied) {
            try DeviceLocator.checkAccess(.live(status))
        }
    }

    /// The previous run's grant is only shown; until Core Location answers there is no position, however generous
    /// that grant was.
    @Test(arguments: CLAuthorizationStatus.allowingWeather + [.denied])
    func aRememberedGrantIsNotActedOn(_ status: CLAuthorizationStatus) {
        #expect(throws: WeatherUnavailable.locationUnknown) {
            try DeviceLocator.checkAccess(WeatherLocationGrant(status: status, isLive: false))
        }
    }

    /// Each read asks the app again, so the answer that arrives after the locator was built is the one it follows.
    @Test func eachReadFollowsTheCurrentGrant() async {
        let source = GrantSource(WeatherLocationGrant(status: .authorizedAlways, isLive: false))
        let locator = DeviceLocator(grant: { source.grant })
        await #expect(throws: WeatherUnavailable.locationUnknown) {
            try await locator.position()
        }
        source.grant = .live(.denied)
        await #expect(throws: WeatherUnavailable.locationDenied) {
            try await locator.position()
        }
    }

    /// The real provider asks WeatherKit nothing before Core Location answers.
    @Test func theRealProviderWaitsForTheAnswer() async {
        let source = GrantSource(WeatherLocationGrant(status: .authorizedAlways, isLive: false))
        let provider = WeatherKitProvider(locator: DeviceLocator(grant: { source.grant }))
        #expect(provider.locationOverride == nil)
        await #expect(throws: WeatherUnavailable.locationUnknown) {
            _ = try await provider.reading()
        }
    }

    @Test func accessFollowsTheStatus() {
        for status in CLAuthorizationStatus.allowingWeather {
            #expect(WeatherLocationAccess(status) == .allowed)
        }
        #expect(WeatherLocationAccess(.denied) == .denied)
        #expect(WeatherLocationAccess(.restricted) == .denied)
        #expect(WeatherLocationAccess(.notDetermined) == .notAsked)
    }
}
