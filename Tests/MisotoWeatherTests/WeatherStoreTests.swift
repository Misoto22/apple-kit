import CoreLocation
import Foundation
import Testing
import WeatherKit
@testable import MisotoWeather

/// When the store fetches, what falls back, and what is kept, with the clock moved by hand and a provider that answers
/// from a script, so nothing reaches WeatherKit or the network.
@MainActor
final class WeatherStoreTests {
    private static let keyPrefix = "test.weather"
    private let start = Date(timeIntervalSince1970: 1_789_000_000)
    private let clock: TestClock
    private let provider = ScriptedWeatherProvider()
    private let grants: GrantSource
    private let suite: String
    private let defaults: UserDefaults
    private let keys: WeatherDefaults

    init() throws {
        clock = TestClock(start)
        grants = GrantSource(.live(.authorizedAlways))
        suite = "misoto.weather.tests.\(UUID().uuidString)"
        defaults = try #require(UserDefaults(suiteName: suite))
        keys = WeatherDefaults(defaults: defaults, keyPrefix: Self.keyPrefix)
    }

    deinit {
        UserDefaults().removePersistentDomain(forName: suite)
    }

    private func makeStore(provider: (any WeatherProvider)? = nil) -> WeatherStore {
        let clock = self.clock
        let grants = self.grants
        return WeatherStore(
            provider: provider ?? self.provider, defaults: defaults, keyPrefix: Self.keyPrefix,
            grant: { grants.grant }, clock: { clock.now }
        )
    }

    private func reading(
        _ condition: WeatherCondition = .rain, minutesAgo: Double = 0, daylight: Bool = true
    ) -> WeatherReading {
        WeatherReading(
            condition: condition,
            isDaylight: daylight,
            temperature: Measurement(value: 18, unit: .celsius),
            high: Measurement(value: 21, unit: .celsius),
            low: Measurement(value: 12, unit: .celsius),
            precipitationChance: 0.6,
            precipitationIsSnow: false,
            asOf: clock.now.addingTimeInterval(-minutesAgo * 60)
        )
    }

    // MARK: - Refresh

    @Test func becomingActiveFetchesAndShows() async {
        provider.next = .success(reading())
        let store = makeStore()
        #expect(store.family == nil)
        await store.sceneBecameActive()
        #expect(provider.readings == 1)
        #expect(store.family == .rain)
        #expect(store.current?.condition == .rain)
        #expect(store.problem == nil)
    }

    @Test func aFreshReadingIsNotFetchedAgain() async {
        provider.next = .success(reading())
        let store = makeStore()
        await store.sceneBecameActive()
        clock.advance(minutes: 20)
        await store.sceneBecameActive()
        #expect(provider.readings == 1)
        clock.advance(minutes: 11)
        provider.next = .success(reading(.clear))
        await store.sceneBecameActive()
        #expect(provider.readings == 2)
        #expect(store.family == .clear)
    }

    /// The icon plays on activation only when there is weather to play.
    @Test func activationsCountOnlyWithWeather() async {
        provider.next = .failure(.service("offline"))
        let store = makeStore()
        await store.sceneBecameActive()
        #expect(store.activations == 0)
        clock.advance(minutes: 6)
        provider.next = .success(reading())
        await store.sceneBecameActive()
        #expect(store.activations == 0)
        await store.sceneBecameActive()
        #expect(store.activations == 1)
    }

    @Test func theAttributionIsFetchedOnceALaunch() async {
        provider.next = .success(reading())
        let store = makeStore()
        await store.sceneBecameActive()
        clock.advance(minutes: 31)
        await store.sceneBecameActive()
        #expect(provider.credits == 1)
        #expect(store.legalPage == ScriptedWeatherProvider.credit.legalPage)
        #expect(store.mark(dark: true) == ScriptedWeatherProvider.credit.markDark)
        #expect(store.mark(dark: false) == ScriptedWeatherProvider.credit.markLight)
    }

    @Test func theLegalPageIsNeverMissing() {
        let store = makeStore()
        #expect(store.credit == nil)
        #expect(store.legalPage == WeatherCredit.fallbackLegalPage)
    }

    // MARK: - Fallback

    @Test func aStaleReadingFallsBackButIsKept() async {
        provider.next = .success(reading(minutesAgo: 170))
        let store = makeStore()
        await store.sceneBecameActive()
        #expect(store.family == .rain)
        clock.advance(minutes: 11)
        provider.next = .failure(.service("offline"))
        await store.sceneBecameActive()
        #expect(store.isStale)
        #expect(store.current == nil)
        #expect(store.family == nil)
        #expect(store.reading?.condition == .rain)
    }

    /// A failed refresh keeps showing the last good reading while it is still fresh enough.
    @Test func aFailureKeepsTheLastGoodValue() async {
        provider.next = .success(reading())
        let store = makeStore()
        await store.sceneBecameActive()
        clock.advance(minutes: 45)
        provider.next = .failure(.service("offline"))
        await store.sceneBecameActive()
        #expect(provider.readings == 2)
        #expect(store.problem == .service("offline"))
        #expect(store.family == .rain)
    }

    @Test func noPermissionMeansTheFallback() async {
        provider.next = .failure(.locationDenied)
        let store = makeStore()
        await store.sceneBecameActive()
        #expect(store.family == nil)
        #expect(store.problem == .locationDenied)
    }

    @Test func anUnknownErrorIsAServiceProblem() async {
        provider.next = .unexpected
        let store = makeStore()
        await store.sceneBecameActive()
        guard case .service = store.problem else {
            Issue.record("expected a service problem, got \(String(describing: store.problem))")
            return
        }
        #expect(store.family == nil)
    }

    @Test func nightSkiesComeThrough() async {
        provider.next = .success(reading(.mostlyClear, daylight: false))
        let store = makeStore()
        await store.sceneBecameActive()
        #expect(store.family == .clearNight)
    }

    // MARK: - The switch

    @Test func offStopsFetchingAndShowsTheFallback() async {
        provider.next = .success(reading())
        let store = makeStore()
        await store.sceneBecameActive()
        await store.setEnabled(false)
        #expect(store.family == nil)
        #expect(store.current == nil)
        clock.advance(minutes: 120)
        await store.sceneBecameActive()
        #expect(provider.readings == 1)
        #expect(store.activations == 0)
    }

    @Test func theSwitchIsKeptAcrossLaunchesUnderTheAppsPrefix() async {
        let store = makeStore()
        #expect(store.isEnabled)
        await store.setEnabled(false)
        #expect(keys.enabledKey == "test.weather.enabled")
        #expect(defaults.object(forKey: keys.enabledKey) as? Bool == false)
        let relaunched = makeStore()
        #expect(!relaunched.isEnabled)
        await relaunched.sceneBecameActive()
        #expect(provider.readings == 0)
    }

    /// On unless the person turned it off: a fresh install shows the weather.
    @Test func theSwitchIsOnUntilTurnedOff() async {
        #expect(defaults.object(forKey: keys.enabledKey) == nil)
        let store = makeStore()
        #expect(store.isEnabled)
        await store.setEnabled(false)
        #expect(!makeStore().isEnabled)
    }

    @Test func onFetchesAtOnce() async {
        let store = makeStore()
        await store.setEnabled(false)
        provider.next = .success(reading(.snow))
        await store.setEnabled(true)
        #expect(provider.readings == 1)
        #expect(store.family == .snow)
    }

    /// Switched off while the request was out: the answer is dropped.
    @Test func anAnswerArrivingAfterOffIsDropped() async {
        let store = makeStore()
        provider.next = .success(reading())
        provider.beforeAnswer = { await store.setEnabled(false) }
        await store.sceneBecameActive()
        #expect(store.reading == nil)
        #expect(defaults.data(forKey: keys.recordKey) == nil)
    }

    // MARK: - What is kept

    @Test func theRecordSurvivesARelaunchWithoutCoordinates() async throws {
        provider.next = .success(reading(.thunderstorms, minutesAgo: 10))
        await makeStore().sceneBecameActive()
        #expect(keys.recordKey == "test.weather.last")
        let data = try #require(defaults.data(forKey: keys.recordKey))
        let json = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(json.keys) == [
            "condition", "isDaylight", "celsius", "highCelsius", "lowCelsius",
            "precipitationChance", "precipitationIsSnow", "asOf", "credit",
        ])
        let text = String(decoding: data, as: UTF8.self).lowercased()
        for word in ["lat", "lon", "coordinate", "location"] {
            #expect(!text.contains(word), "the record mentions \(word)")
        }
        let relaunched = makeStore()
        #expect(relaunched.family == .thunder)
        #expect(relaunched.reading?.temperature.value == 18)
        #expect(relaunched.legalPage == ScriptedWeatherProvider.credit.legalPage)
        #expect(provider.readings == 1)
    }

    @Test func anUnreadableRecordIsDropped() {
        defaults.set(Data("not json".utf8), forKey: keys.recordKey)
        let store = makeStore()
        #expect(store.reading == nil)
        #expect(defaults.data(forKey: keys.recordKey) == nil)
    }

    @Test func aRecordOfAnUnknownConditionIsIgnored() throws {
        var record = WeatherRecord(reading(), credit: nil)
        record.condition = "meteorShower"
        defaults.set(try JSONEncoder().encode(record), forKey: keys.recordKey)
        #expect(makeStore().reading == nil)
    }

    @Test func removingTheRecordForgetsTheReading() async {
        provider.next = .success(reading())
        await makeStore().sceneBecameActive()
        keys.removeRecord()
        #expect(makeStore().reading == nil)
    }

    @Test func aRecordKeepsTheNumbersInCelsius() {
        let fahrenheit = WeatherReading(
            condition: .clear, isDaylight: true,
            temperature: Measurement(value: 64.4, unit: .fahrenheit),
            high: nil, low: nil, precipitationChance: nil, precipitationIsSnow: false,
            asOf: start
        )
        let record = WeatherRecord(fahrenheit, credit: nil)
        #expect(abs(record.celsius - 18) < 0.001)
        #expect(record.highCelsius == nil)
        #expect(record.reading?.high == nil)
    }

    // MARK: - Location

    @Test func theRealProviderDefersToCoreLocation() {
        let store = makeStore()
        for status in CLAuthorizationStatus.allowingWeather {
            #expect(store.locationAccess(system: status) == .allowed)
        }
        #expect(store.locationAccess(system: .denied) == .denied)
        #expect(store.locationAccess(system: .restricted) == .denied)
        #expect(store.locationAccess(system: .notDetermined) == .notAsked)
    }

    /// A fetch that ran before Core Location answered goes again when the answer arrives, without waiting out the
    /// retry pause.
    @Test func aGrantChangeRetriesAtOnce() async {
        provider.next = .failure(.locationUnknown)
        let store = makeStore()
        await store.sceneBecameActive()
        #expect(store.problem == .locationUnknown)
        provider.next = .success(reading())
        await store.locationGrantChanged()
        #expect(provider.readings == 2)
        #expect(store.family == .rain)
        #expect(store.problem == nil)
    }

    /// Core Location answering while the launch's first fetch is still out retries as soon as that fetch ends.
    @Test func aGrantChangeDuringAFetchRetriesWhenItEnds() async {
        provider.next = .failure(.locationUnknown)
        let store = makeStore()
        let provider = self.provider
        let fresh = reading()
        var calls = 0
        provider.beforeAnswer = {
            calls += 1
            if calls == 1 {
                await store.locationGrantChanged()
            } else {
                provider.next = .success(fresh)
            }
        }
        await store.sceneBecameActive()
        #expect(provider.readings == 2)
        #expect(store.family == .rain)
        #expect(store.problem == nil)
    }

    /// No position means WeatherKit was never asked, so the next return to the app tries again at once.
    @Test func anUnknownPositionDoesNotHoldTheNextActivation() async {
        provider.next = .failure(.locationUnknown)
        let store = makeStore()
        await store.sceneBecameActive()
        provider.next = .success(reading())
        clock.advance(minutes: 1)
        await store.sceneBecameActive()
        #expect(provider.readings == 2)
        #expect(store.family == .rain)
    }

    /// A refusal from WeatherKit still spares it for five minutes.
    @Test func aServiceFailureStillWaitsFiveMinutes() async {
        provider.next = .failure(.service("down"))
        let store = makeStore()
        await store.sceneBecameActive()
        provider.next = .success(reading())
        clock.advance(minutes: 1)
        await store.sceneBecameActive()
        #expect(provider.readings == 1)
        clock.advance(minutes: 5)
        await store.sceneBecameActive()
        #expect(provider.readings == 2)
        #expect(store.family == .rain)
    }

    @Test func aGrantChangeLeavesAFreshReadingAlone() async {
        provider.next = .success(reading())
        let store = makeStore()
        await store.sceneBecameActive()
        clock.advance(minutes: 10)
        await store.locationGrantChanged()
        #expect(provider.readings == 1)
    }

    @Test func aGrantChangeFetchesNothingWhileOff() async {
        let store = makeStore()
        await store.setEnabled(false)
        provider.next = .success(reading())
        await store.locationGrantChanged()
        #expect(provider.readings == 0)
        #expect(store.current == nil)
    }

    /// A provider that answers for the location itself (an app's fixture) overrides the grant both ways.
    @Test func aProviderOverrideAnswersForItself() {
        let denied = makeStore(provider: ScriptedWeatherProvider(locationOverride: .denied))
        #expect(denied.locationAccess(system: .authorizedAlways) == .denied)
        #expect(denied.isLocationRefused)
        let allowed = makeStore(provider: ScriptedWeatherProvider(locationOverride: .allowed))
        #expect(allowed.locationAccess(system: .notDetermined) == .allowed)
        #expect(!allowed.isLocationRefused)
    }

    /// The simulator's own grant never hides a fixture's sky.
    @Test func anOverrideShowsItsSkyWhateverTheGrant() async {
        grants.grant = .live(.denied)
        let fixture = ScriptedWeatherProvider(locationOverride: .allowed)
        fixture.next = .success(reading())
        let store = makeStore(provider: fixture)
        await store.sceneBecameActive()
        #expect(store.family == .rain)
    }

    // MARK: - A withdrawn grant

    /// Revoking the permission hides the kept reading at once, however fresh, and the icon has nothing to play.
    @Test(arguments: [CLAuthorizationStatus.denied, .restricted, .notDetermined])
    func aWithdrawnGrantFallsBackAtOnce(_ status: CLAuthorizationStatus) async {
        provider.next = .success(reading())
        let store = makeStore()
        await store.sceneBecameActive()
        #expect(store.family == .rain)

        grants.grant = .live(status)
        #expect(store.isLocationRefused)
        #expect(store.current == nil)
        #expect(store.family == nil)
        #expect(store.reading?.condition == .rain)
        await store.sceneBecameActive()
        #expect(store.activations == 0)
    }

    /// Granting it again brings the kept reading back without a refetch.
    @Test(arguments: CLAuthorizationStatus.allowingWeather)
    func aRestoredGrantShowsTheReadingAgain(_ status: CLAuthorizationStatus) async {
        provider.next = .success(reading())
        let store = makeStore()
        await store.sceneBecameActive()
        grants.grant = .live(.denied)
        #expect(store.family == nil)

        grants.grant = .live(status)
        #expect(!store.isLocationRefused)
        #expect(store.family == .rain)
        await store.locationGrantChanged()
        #expect(provider.readings == 1)
        await store.sceneBecameActive()
        #expect(store.activations == 1)
    }

    /// A cold launch shows what was kept under the previous run's grant, whatever it was, and only Core Location's
    /// answer can hide it.
    @Test func aRememberedGrantKeepsTheReadingUntilTheAnswer() async {
        provider.next = .success(reading(minutesAgo: 10))
        await makeStore().sceneBecameActive()

        for remembered in [CLAuthorizationStatus.authorizedAlways, .denied, .notDetermined] {
            grants.grant = WeatherLocationGrant(status: remembered, isLive: false)
            let relaunched = makeStore()
            #expect(!relaunched.isLocationRefused)
            #expect(relaunched.family == .rain)
        }
        let relaunched = makeStore()
        grants.grant = .live(.denied)
        #expect(relaunched.family == nil)
    }
}
