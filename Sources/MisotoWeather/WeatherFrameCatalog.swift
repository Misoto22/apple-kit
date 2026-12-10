import Foundation

/// Where an app keeps its weather glyph frames: template images in its own asset catalog, named
/// `<prefix>/<family>-<n>-<outline|filled>` with `n` counting 1...``WeatherFamily/frameCount``. The kit never draws a
/// glyph; it only names the frame to show.
public struct WeatherFrameCatalog: Sendable, Equatable {
    /// The asset catalog folder (namespace) the frames sit in, such as `"Weather"`.
    public let prefix: String
    /// The bundle holding the catalog; nil is the main bundle.
    public let bundle: Bundle?

    public init(prefix: String, bundle: Bundle? = nil) {
        self.prefix = prefix
        self.bundle = bundle
    }

    /// The image name for a zero-based frame: the outline set while the tab is idle, the filled set while it is
    /// selected. The frame wraps, so `-1` is the last frame and ``WeatherFamily/frameCount`` the first.
    public func assetName(_ family: WeatherFamily, frame: Int, filled: Bool) -> String {
        let index = WeatherFamily.wrappedFrame(frame) + 1
        let name = "\(family.rawValue)-\(index)-\(filled ? "filled" : "outline")"
        return prefix.isEmpty ? name : "\(prefix)/\(name)"
    }

    /// Every frame name the catalog must hold, for an app's test that the catalog is complete.
    public var allAssetNames: [String] {
        WeatherFamily.allCases.flatMap { family in
            [false, true].flatMap { filled in
                (0..<WeatherFamily.frameCount).map { assetName(family, frame: $0, filled: filled) }
            }
        }
    }
}
