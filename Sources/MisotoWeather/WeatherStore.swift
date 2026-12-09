import CoreLocation
import Foundation
import Observation
import WeatherKit

/// The weather an app shows: the last good reading, held in memory and in one small defaults record without
/// coordinates, refreshed only when the app comes to the front and the reading has aged past the policy's refresh
/// interval. A reading past the stale interval, a switched-off setting, a location grant Core Location has withdrawn,
/// or any failure leaves ``current`` nil, so an icon falls back and a card drops its weather line; nothing here ever
/// shows an error.
@MainActor
@Observable
public final class WeatherStore {
    /// The last good reading, however old; ``current`` decides whether it shows.
    public private(set) var reading: WeatherReading?
    public private(set) var credit: WeatherCredit?
    public private(set) var isEnabled: Bool
    /// Why the last attempt brought nothing; cleared by the next success.
    public private(set) var problem: WeatherUnavailable?
    public private(set) var isFetching = false
    /// Bumped each time the app comes to the front with weather to show; a tab icon plays its loops on it.
    public private(set) var activations = 0
    /// Whether ``reading`` has aged past the stale interval. Set by a timer too, so an icon falls back without waiting
    /// for a refetch.
    public private(set) var isStale = false

    @ObservationIgnored public let policy: WeatherCachePolicy
    @ObservationIgnored private let provider: any WeatherProvider
    @ObservationIgnored private let storage: WeatherDefaults
    /// Read inside ``current``, so a view drawing the weather also redraws when an observable grant changes.
    @ObservationIgnored private let grant: @MainActor () -> WeatherLocationGrant
    @ObservationIgnored private let clock: () -> Date
    @ObservationIgnored private var lastAttempt: Date?
    /// A grant change that landed while a fetch was out. That fetch was asked under the old grant, so another goes as
    /// soon as it ends.
    @ObservationIgnored private var retryAfterFetch = false
    @ObservationIgnored private var creditFetched = false
    @ObservationIgnored private var expiry: Task<Void, Never>?

    /// - Parameters:
    ///   - provider: ``WeatherKitProvider``, or an app's fixture.
    ///   - defaults: where the switch and the last reading are kept.
    ///   - keyPrefix: the app's defaults key prefix, such as `"app.weather"`.
    ///   - grant: the app's current location grant, from its own Core Location delegate.
    ///   - policy: when to refetch and when a reading is too old to show.
    ///   - clock: the time now; tests move it by hand.
    public init(
        provider: any WeatherProvider,
        defaults: UserDefaults,
        keyPrefix: String,
        grant: @escaping @MainActor () -> WeatherLocationGrant,
        policy: WeatherCachePolicy = .standard,
        clock: @escaping () -> Date = Date.init
    ) {
        self.provider = provider
        self.storage = WeatherDefaults(defaults: defaults, keyPrefix: keyPrefix)
        self.grant = grant
        self.policy = policy
        self.clock = clock
        isEnabled = storage.isEnabled
        restoreRecord()
        evaluateStaleness()
    }

    // MARK: - What the screens read

    /// What an app draws: nothing while off, stale or refused the location.
    public var current: WeatherReading? {
        isEnabled && !isStale && !isLocationRefused ? reading : nil
    }

    /// Whether the location grant rules the weather out. Only Core Location's live answer does: until it arrives in
    /// this run, the previous run's grant leaves the kept reading on screen, so a cold launch does not flash the
    /// fallback. A fixture answers for itself.
    public var isLocationRefused: Bool {
        if let override = provider.locationOverride {
            return override != .allowed
        }
        let grant = grant()
        return grant.isLive && grant.access != .allowed
    }

    /// The glyph family to draw; nil means the app's fallback.
    public var family: WeatherFamily? { current?.family }

    /// The Apple Weather mark for the scheme it sits on; nil until the attribution has been fetched.
    public func mark(dark: Bool) -> URL? {
        credit?.mark(dark: dark)
    }

    /// The legal page the attribution links to, never missing beside weather on screen.
    public var legalPage: URL? {
        credit?.legalPage ?? WeatherCredit.fallbackLegalPage
    }

    public func conditionText(_ reading: WeatherReading, locale: Locale) -> String {
        provider.conditionText(reading.condition, locale: locale)
    }

    /// A fixture answers for itself; the real provider follows the app's grant, whose status the caller passes in.
    public func locationAccess(system status: CLAuthorizationStatus) -> WeatherLocationAccess {
        provider.locationOverride ?? WeatherLocationAccess(status)
    }

    // MARK: - Triggers

    /// The app came to the front: the icon plays if there is weather, and an aged reading is fetched again.
    public func sceneBecameActive() async {
        evaluateStaleness()
        if current != nil { activations += 1 }
        await refreshIfNeeded()
    }

    /// Core Location answered for the first time in this run, or the person changed the grant: a fetch the old grant
    /// held back goes now rather than after the retry pause. A fresh reading is still not refetched.
    public func locationGrantChanged() async {
        lastAttempt = nil
        guard !isFetching else {
            retryAfterFetch = true
            return
        }
        await refreshIfNeeded()
    }

    public func refreshIfNeeded() async {
        guard isEnabled, !isFetching,
              policy.needsRefresh(asOf: reading?.asOf, lastAttempt: lastAttempt, now: clock())
        else { return }
        await refresh()
    }

    /// Off stops every fetch and hands the icon back to the fallback; on fetches at once unless the kept reading is
    /// still fresh.
    public func setEnabled(_ enabled: Bool) async {
        storage.setEnabled(enabled)
        isEnabled = enabled
        guard enabled else {
            problem = nil
            return
        }
        lastAttempt = nil
        evaluateStaleness()
        await refreshIfNeeded()
    }

    // MARK: - Fetching

    private func refresh() async {
        await fetchOnce()
        guard retryAfterFetch else { return }
        retryAfterFetch = false
        guard isEnabled, problem != nil else { return }
        lastAttempt = nil
        await fetchOnce()
    }

    private func fetchOnce() async {
        isFetching = true
        lastAttempt = clock()
        defer { isFetching = false }
        do {
            let fresh = try await provider.reading()
            // Switched off while the request was out: drop the answer.
            guard isEnabled else { return }
            reading = fresh
            problem = nil
            await fetchCreditOnce()
            persist()
        } catch let unavailable as WeatherUnavailable {
            problem = unavailable
            // No position means WeatherKit was never asked, so there is nothing to spare it from: the next
            // activation tries again rather than waiting out the retry pause.
            if unavailable == .locationUnknown { lastAttempt = nil }
        } catch {
            problem = .service(error.localizedDescription)
        }
        evaluateStaleness()
    }

    /// The attribution rarely changes; once a launch is enough. Without it the legal link falls back to Apple's
    /// published page.
    private func fetchCreditOnce() async {
        guard !creditFetched else { return }
        do {
            credit = try await provider.credit()
            creditFetched = true
        } catch {
            WeatherLog.logger.error("attribution unavailable: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - Keeping it

    private func restoreRecord() {
        do {
            guard let record = try storage.loadRecord() else { return }
            reading = record.reading
            credit = record.credit
        } catch {
            WeatherLog.logger.error("dropped an unreadable weather record: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func persist() {
        guard let reading else { return }
        do {
            try storage.save(WeatherRecord(reading, credit: credit))
        } catch {
            WeatherLog.logger.error("could not keep the weather: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Marks the reading stale now, or arms a timer for the moment it will be.
    private func evaluateStaleness() {
        expiry?.cancel()
        guard let asOf = reading?.asOf else {
            isStale = false
            return
        }
        let now = clock()
        isStale = policy.isStale(asOf: asOf, now: now)
        guard !isStale else { return }
        let wait = policy.timeUntilStale(asOf: asOf, now: now) + 1
        expiry = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(wait))
            } catch {
                return
            }
            self?.evaluateStaleness()
        }
    }
}
