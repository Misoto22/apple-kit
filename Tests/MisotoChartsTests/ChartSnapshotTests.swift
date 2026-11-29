import MisotoCharts
import MisotoGallery
import MisotoTesting
import MisotoTheme
import SwiftUI
import Testing

@MainActor
struct ChartSnapshotTests {
    /// Every sample chart, settled, in light and dark on each of the four brand fixtures.
    @Test func everyChartMatchesItsSnapshot() throws {
        for (brandName, theme) in BrandThemeFixtures.allBrands {
            let schemes: [(String, ColorScheme)] = [("light", .light), ("dark", .dark)]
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

    /// The charts whose labels share the geometry, at the largest text size: the labels inside the plot stop at
    /// their ceiling and nothing overprints.
    @Test func chartsHoldTogetherAtAnAccessibilityTextSize() throws {
        let theme = try #require(BrandThemeFixtures.allBrands.first?.theme)
        let samples: [MisotoChartSample] = [
            .share, .spanDay, .heatYears, .rangeBand, .hourDial, .dotStrip, .dumbbell, .barValues,
            .lineGaps, .hourDialPeak, .heatOptions, .rangeBandKey,
        ]
        for sample in samples {
            let view = MisotoChartCard(sample)
                .padding(16)
                .frame(width: 375)
                .background(theme.colors.paper)
                .misotoTheme(theme)
                .chartEntranceDisabled()
                .environment(\.colorScheme, .light)
                .environment(\.dynamicTypeSize, .accessibility3)
            try SnapshotVerifier.assertSnapshot(of: view, named: "largetext-\(sample.rawValue)", maxDiffRatio: 0.0075)
        }
    }
}
