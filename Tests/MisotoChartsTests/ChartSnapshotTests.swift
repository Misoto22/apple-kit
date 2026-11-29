import MisotoCharts
import MisotoGallery
import MisotoTesting
import MisotoTheme
import SwiftUI
import Testing

@MainActor
struct ChartSnapshotTests {
    /// Every sample chart, settled, in light and dark on the kioku fixture, and in light on the other brands.
    @Test func everyChartMatchesItsSnapshot() throws {
        for (brandName, theme) in BrandThemeFixtures.allBrands {
            let schemes: [(String, ColorScheme)] = brandName == BrandThemeFixtures.allBrands[0].name
                ? [("light", .light), ("dark", .dark)]
                : [("light", .light)]
            for (schemeName, scheme) in schemes {
                for sample in MisotoChartSample.allCases {
                    let view = MisotoChartCard(sample)
                        .padding(16)
                        .frame(width: 375)
                        .background(theme.colors.paper)
                        .misotoTheme(theme)
                        .chartEntranceDisabled()
                        .environment(\.colorScheme, scheme)
                        .environment(\.dynamicTypeSize, .medium)
                    try SnapshotVerifier.assertSnapshot(
                        of: view,
                        named: "\(brandName.lowercased())-\(schemeName)-\(sample.rawValue)",
                        maxDiffRatio: 0.0075
                    )
                }
            }
        }
    }
}
