import Foundation
import Observation

/// Whether Low Power Mode is on, kept current. Weather glyphs hold still while it is: an animation nobody asked for is
/// the first thing a device saving power should drop. One instance for the process, so its observer never needs
/// removing.
@MainActor
@Observable
public final class LowPowerMode {
    public static let shared = LowPowerMode()

    /// In DEBUG builds, `MISOTO_LOW_POWER=1` in the launch environment stands in for Low Power Mode, which the
    /// simulator lacks, so the still path can be seen and recorded.
    public static let debugEnvironmentVariable = "MISOTO_LOW_POWER"

    public private(set) var isEnabled: Bool

    @ObservationIgnored private var observer: NSObjectProtocol?

    private init() {
        isEnabled = Self.read()
        observer = NotificationCenter.default.addObserver(
            forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.isEnabled = Self.read() }
        }
    }

    private static func read() -> Bool {
        #if DEBUG
        if ProcessInfo.processInfo.environment[debugEnvironmentVariable] == "1" { return true }
        #endif
        return ProcessInfo.processInfo.isLowPowerModeEnabled
    }
}
