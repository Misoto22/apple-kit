# AppleKit

What `kioku-ios`, `revala-ios`, `kura-ios`, and `jade` share, as one layered Swift 6 package.

## Single Source of Truth (SSOT)

AppleKit owns **the semantic contract** (token roles, generated shared motion/timing constants, glass-to-paper mechanics, adopted atomic primitives, and 6-language UI strings). Each brand owns **only its values** in DTCG tokens validated against `tokens/schema/theme-schema.json`:

```swift
// At app root, once:
RootView()
    .misotoTheme(BrandTheme.current)

// Components resolve variants and roles from Environment(\.misotoTheme),
// or accept explicit per-site overrides (variant, tint, track) without extra .environment boilerplate:
MisotoSpinner()
MisotoProgress(value: 0.6)
Toggle("Setting", isOn: $enabled).toggleStyle(.misoto)
```

## Users today

| App / Package | Repo | Linked products |
| --- | --- | --- |
| `kioku-ios` | `Misoto22/kioku-ios` | `MisotoFoundation`, `MisotoTheme`, `MisotoMotion`, `MisotoLayout`, `MisotoBehavior`, `MisotoComponents`, `MisotoTesting` |
| `revala-ios` | `revala-app/revala-ios` | `MisotoFoundation`, `MisotoTheme`, `MisotoMotion`, `MisotoLayout`, `MisotoBehavior`, `MisotoComponents` |
| `kura-ios` | `kura-casa/kura-ios` | `MisotoFoundation`, `MisotoTheme`, `MisotoMotion`, `MisotoLayout`, `MisotoBehavior`, `MisotoComponents`, `MisotoTesting` |
| `jade` | `jade-the-cat/jade` (`JadeKit`) | `MisotoFoundation`, `MisotoTheme`, `MisotoMotion`, `MisotoLayout`, `MisotoBehavior`, `MisotoComponents`, `MisotoTesting` |

## Directory Structure

```text
Sources/
├── MisotoFoundation/      # Keychain, RetryAfter, RateLimitRetry, Base64URL, AppleLanguages, ImageDownsampler
├── MisotoTheme/           # ColorPair, FontRole, ShadowToken, modular Theme (.misotoTheme(_:))
├── MisotoMotion/          # Generated motion SSOT (CubicBezier, StandardEasing), Motion tokens, @ReduceMotion
├── MisotoLayout/          # FlowLayout, EqualWidthRow, CardGrid, .readableWidth(), HitArea / .hitTargetOutset()
├── MisotoBehavior/
│   ├── Glass/             # SurfaceMaterial, .surfaceMaterialSheet, GlassInkStyle, GlassFill, .glassSurface
│   ├── Navigation/        # TabSwitchFade (.fadingTabSwitches())
│   ├── Sheets/            # SheetPosition, fittedSheet, guardsUnsavedChanges, bottomActionBar, pageTopEdge, sheetRootClose
│   ├── System/            # CoverWindow, WindowSceneReader, AppearanceWindow, RelockPolicy, PlatformSystem
│   └── Resources/         # Localizable.xcstrings (en, fr, ja, ko, zh-Hans, zh-Hant)
├── MisotoComponents/
│   ├── Feedback/          # MisotoSpinner, MisotoProgress, MisotoToast (ToastTiming/ToastCenter), LoadingTiming/LoadingActivity
│   ├── Controls/          # MisotoToggleStyle (.misoto)
│   ├── Localization/      # MisotoStrings (Bundle.module)
│   └── Resources/         # Localizable.xcstrings (en, fr, ja, ko, zh-Hans, zh-Hant)
├── MisotoCharts/
│   ├── Core/              # ChartScale, BarLayout, ChartPath, PolarMath, AxisLabelPlacement, ChartEntrance, ChartPalette, CartesianFrame
│   ├── Charts/            # MisotoBarChart, MisotoLineChart, MisotoComboChart, MisotoSparkline, MisotoDonutChart, MisotoGauge, MisotoRadialBarChart,
│   │                      # MisotoRadarChart, MisotoHeatGrid, MisotoProportionStrip, MisotoRangeChart
│   └── Resources/         # Localizable.xcstrings (en, fr, ja, ko, zh-Hans, zh-Hant)
├── MisotoGallery/         # Internal multi-brand gallery for visual review & snapshot tests (not exported as a product)
└── MisotoTesting/         # RecordingKeychain, BrandThemeFixtures

tokens/
├── schema/                # theme-schema.json (SSOT semantic key & $type contract)
├── shared/                # misoto-motion.tokens.json, misoto-timing.tokens.json
├── dist/                  # Generated CSS & Kotlin artifacts consumed by Web / Android
├── examples/              # complete-brand.tokens.json
├── generate-shared.mjs    # Generates Swift, CSS, and Kotlin from tokens/shared/*.tokens.json (--check)
├── build.mjs              # Brand CLI (--swift, --theme, --css, --kotlin, --check)
├── formats.mjs            # Swift, Theme extension, CSS (dark + high contrast), pure-JVM Kotlin
└── test/                  # Schema validation, formatter, and SSOT drift tests
```

## Platforms & Extensions

Minimum platforms: **iOS 26 / iPadOS 26 / macOS 26 / watchOS 26**.

- `MisotoFoundation`, `MisotoTheme`, `MisotoMotion`, `MisotoLayout`: iOS, iPadOS, macOS, watchOS, and Extension-safe (`Widgets`, `App Clips`).
- `MisotoBehavior`: iOS, iPadOS, macOS (`UIWindow`/`UIApplication` APIs marked `#if os(iOS)` and `@available(iOSApplicationExtension, unavailable)`).
- `MisotoComponents`: iOS, iPadOS, macOS.
- `MisotoCharts`: iOS, iPadOS, macOS, and Extension-safe.

## Charts (`MisotoCharts`)

A chart family drawn by the kit itself (Decision 0007): bar (vertical, horizontal, grouped, stacked, percent), line and area with a selectable curvature, bar-plus-line, sparkline, donut and pie, gauge, radial bars, radar, heat grid, proportion strip, and range. Every chart takes its colours and type from `Theme`, prints a scale or its values, reads a tap and a scrub on a callout line, carries an `AXChartDescriptor`, and draws its marks on `Motion.draw`:

```swift
MisotoBarChart(categories: days, series: [ChartSeries("Steps", values: steps)], showsValues: true, title: "Steps")
MisotoLineChart(categories: months, series: [thisYear, lastYear], interpolation: .curved(0.6), area: .gradient)
MisotoDonutChart(spending, centerLabel: "This month")

// Series colours, once at the root (the default is derived from the theme):
RootView().chartPalette(ChartPalette(series: brandSeriesColors))

// Collapse the marks in place (Motion.slow), or let them collapse as the chart leaves the layout:
chart.chartRevealed(isExpanded)
if isExpanded { chart.transition(.chartMarks) }   // toggled inside withAnimation(Motion.draw)
```

## Design Guidelines

- [Haptics Vocabulary](docs/haptics.md)
- [Architecture Decisions](docs/decisions)

## Token Pipeline (`tokens/`)

```sh
cd tokens && npm ci
node generate-shared.mjs --check
npm test
node build.mjs examples/complete-brand.tokens.json \
  --swift Generated/BrandTokens.swift --enum KiokuTokens --theme kioku \
  --css generated/tokens.css \
  --kotlin generated/BrandTokens.kt --kotlin-package app.misoto.tokens
```

## Developing

```sh
swift test
xcodebuild test -scheme AppleKit-Package -destination 'platform=iOS Simulator,name=iPhone 17' SWIFT_TREAT_WARNINGS_AS_ERRORS=YES
```
