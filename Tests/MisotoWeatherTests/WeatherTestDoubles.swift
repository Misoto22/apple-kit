import CoreLocation
import Foundation
import Synchronization
import WeatherKit
@testable import MisotoWeather

/// A clock the test moves.
final class TestClock: Sendable {
    private let lock: Mutex<Date>

    init(_ start: Date) {
        lock = Mutex(start)
    }

    var now: Date { lock.withLock { $0 } }

    func advance(minutes: Double) {
        lock.withLock { $0 = $0.addingTimeInterval(minutes * 60) }
    }
}

/// A grant the test changes by hand, standing in for the app's Core Location delegate.
@MainActor
final class GrantSource {
    var grant: WeatherLocationGrant

    init(_ grant: WeatherLocationGrant) {
        self.grant = grant
    }
}

/// Answers from a script and counts the calls.
final class ScriptedWeatherProvider: WeatherProvider {
    enum Answer {
        case success(WeatherReading)
        case failure(WeatherUnavailable)
        /// An error WeatherKit might throw that is not the kit's.
        case unexpected
    }

    struct Unexpected: Error {}

    static let credit = WeatherCredit(
        serviceName: "Weather",
        markLight: URL(string: "https://example.invalid/light.png"),
        markDark: URL(string: "https://example.invalid/dark.png"),
        legalPage: URL(fileURLWithPath: "/legal")
    )

    private struct State {
        var next: Answer = .failure(.service("unscripted"))
        var beforeAnswer: (@MainActor @Sendable () async -> Void)?
        var readings = 0
        var credits = 0
    }

    /// Behind a lock: the store reads the provider off the main actor.
    private let state = Mutex(State())
    let locationOverride: WeatherLocationAccess?

    /// - Parameter locationOverride: non-nil makes it answer for the location itself, as an app's fixture does.
    init(locationOverride: WeatherLocationAccess? = nil) {
        self.locationOverride = locationOverride
    }

    var next: Answer {
        get { state.withLock { $0.next } }
        set { state.withLock { $0.next = newValue } }
    }
    var beforeAnswer: (@MainActor @Sendable () async -> Void)? {
        get { state.withLock { $0.beforeAnswer } }
        set { state.withLock { $0.beforeAnswer = newValue } }
    }
    var readings: Int { state.withLock { $0.readings } }
    var credits: Int { state.withLock { $0.credits } }

    func reading() async throws -> WeatherReading {
        let beforeAnswer = state.withLock { state in
            state.readings += 1
            return state.beforeAnswer
        }
        if let beforeAnswer { await beforeAnswer() }
        switch next {
        case .success(let reading): return reading
        case .failure(let problem): throw problem
        case .unexpected: throw Unexpected()
        }
    }

    func credit() async throws -> WeatherCredit {
        state.withLock { $0.credits += 1 }
        return Self.credit
    }

    func conditionText(_ condition: WeatherCondition, locale: Locale) -> String {
        condition.rawValue
    }
}

extension CLAuthorizationStatus {
    /// The grants that let the weather read a position on this platform: macOS has no when-in-use grant.
    static var allowingWeather: [CLAuthorizationStatus] {
        #if os(macOS)
        [.authorizedAlways]
        #else
        [.authorizedWhenInUse, .authorizedAlways]
        #endif
    }
}
