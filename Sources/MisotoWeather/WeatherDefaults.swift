import Foundation

/// Where the weather keeps its switch and its last reading: one small defaults entry each, under the app's own key
/// prefix (`<keyPrefix>.enabled`, `<keyPrefix>.last`).
public struct WeatherDefaults {
    public let defaults: UserDefaults
    public let keyPrefix: String

    public init(defaults: UserDefaults, keyPrefix: String) {
        self.defaults = defaults
        self.keyPrefix = keyPrefix
    }

    public var recordKey: String { "\(keyPrefix).last" }
    public var enabledKey: String { "\(keyPrefix).enabled" }

    /// On until the person turns it off.
    public var isEnabled: Bool {
        defaults.object(forKey: enabledKey) as? Bool ?? true
    }

    public func setEnabled(_ enabled: Bool) {
        defaults.set(enabled, forKey: enabledKey)
    }

    /// Forgets the kept reading, as a fixture launch does so the scene it asks for is not hidden behind the last
    /// run's record.
    public func removeRecord() {
        defaults.removeObject(forKey: recordKey)
    }

    /// A record that no longer decodes is dropped rather than trusted.
    func loadRecord() throws -> WeatherRecord? {
        guard let data = defaults.data(forKey: recordKey) else { return nil }
        do {
            return try JSONDecoder().decode(WeatherRecord.self, from: data)
        } catch {
            removeRecord()
            throw error
        }
    }

    func save(_ record: WeatherRecord) throws {
        defaults.set(try JSONEncoder().encode(record), forKey: recordKey)
    }
}
