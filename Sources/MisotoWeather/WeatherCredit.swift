import Foundation
import WeatherKit

/// Apple Weather's attribution, which must accompany any weather an app shows: the marks for light and dark
/// backgrounds and the legal page.
public struct WeatherCredit: Equatable, Sendable, Codable {
    public let serviceName: String
    public let markLight: URL?
    public let markDark: URL?
    public let legalPage: URL

    /// Apple's published attribution page, used until the service's own attribution has been fetched once, so the
    /// legal link is never missing beside weather on screen.
    public static let fallbackLegalPage = URL(string: "https://weatherkit.apple.com/legal-attribution.html")

    public init(serviceName: String, markLight: URL?, markDark: URL?, legalPage: URL) {
        self.serviceName = serviceName
        self.markLight = markLight
        self.markDark = markDark
        self.legalPage = legalPage
    }

    public init(_ attribution: WeatherAttribution) {
        self.init(
            serviceName: attribution.serviceName,
            markLight: attribution.combinedMarkLightURL,
            markDark: attribution.combinedMarkDarkURL,
            legalPage: attribution.legalPageURL
        )
    }

    /// The mark for the colour scheme it is drawn on.
    public func mark(dark: Bool) -> URL? {
        dark ? markDark : markLight
    }
}
