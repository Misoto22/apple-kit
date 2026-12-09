import Foundation

/// A weather tab icon's frame player: which frame shows and how many steps are left. The icon never loops for long:
/// a trigger plays the four frames twice (1.4 s) and the icon rests on frame 0. Pure, so the triggers, the loop count,
/// the rest and the still paths are tested without a clock; ``WeatherTabIcon`` drives it.
public struct TabIconPlayback: Equatable, Sendable {
    /// What starts the two loops. The icon plays on nothing else.
    public enum Trigger: Equatable, Sendable {
        /// The app came to the front (a cold launch included).
        case becameActive
        /// The sky changed to another family.
        case familyChanged
        /// The icon's tab was selected.
        case tabSelected
    }

    public static let loops = 2
    /// One frame's time on screen, inside 150–200 ms.
    public static let frameInterval: Duration = .milliseconds(175)

    /// The zero-based frame on screen; 0 is the rest pose.
    public private(set) var frame = 0
    /// Frame steps still to show before the icon rests.
    public private(set) var stepsLeft = 0
    /// Bumped by every play, so the driver restarts even when a trigger arrives mid-play.
    public private(set) var run = 0

    public init() {}

    public var isPlaying: Bool { stepsLeft > 0 }

    /// Whether the icon may move at all: never under Reduce Motion, never in Low Power Mode.
    public static func allowsMotion(reduceMotion: Bool, lowPower: Bool) -> Bool {
        !reduceMotion && !lowPower
    }

    /// Starts two loops from frame 0, or, when motion is not allowed, stays on frame 0. A trigger mid-play starts
    /// over.
    public mutating func trigger(_ trigger: Trigger, allowsMotion: Bool) {
        frame = 0
        guard allowsMotion else {
            stepsLeft = 0
            return
        }
        stepsLeft = WeatherFamily.frameCount * Self.loops
        run += 1
    }

    /// One frame on. The last step lands on frame 0, where the icon rests.
    public mutating func advance() {
        guard isPlaying else { return }
        stepsLeft -= 1
        frame = (frame + 1) % WeatherFamily.frameCount
    }

    /// Back to the rest pose at once: Reduce Motion or Low Power Mode switched on mid-play, or the weather went away.
    public mutating func stop() {
        frame = 0
        stepsLeft = 0
    }
}
