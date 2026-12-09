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
| `kioku-ios` | `Misoto22/kioku-ios` | `MisotoFoundation`, `MisotoTheme`, `MisotoMotion`, `MisotoLayout`, `MisotoBehavior`, `MisotoComponents`, `MisotoTesting` (`MisotoWeather` to adopt) |
| `revala-ios` | `revala-app/revala-ios` | `MisotoFoundation`, `MisotoTheme`, `MisotoMotion`, `MisotoLayout`, `MisotoBehavior`, `MisotoComponents` |
| `kura-ios` | `kura-casa/kura-ios` | `MisotoFoundation`, `MisotoTheme`, `MisotoMotion`, `MisotoLayout`, `MisotoBehavior`, `MisotoComponents`, `MisotoTesting` |
| `jade` | `jade-the-cat/jade` (`JadeKit`) | `MisotoFoundation`, `MisotoTheme`, `MisotoMotion`, `MisotoLayout`, `MisotoBehavior`, `MisotoComponents`, `MisotoTesting` (`MisotoWeather` to adopt) |

## Directory Structure

```text
Sources/
├── MisotoFoundation/      # Keychain, RetryAfter, RateLimitRetry, Base64URL, AppleLanguages, ImageDownsampler
├── MisotoTheme/           # ColorPair, FontRole, ShadowToken, modular Theme (.misotoTheme(_:))
├── MisotoMotion/          # Generated motion SSOT (CubicBezier, StandardEasing), Motion tokens, @ReduceMotion
├── MisotoLayout/          # FlowLayout, EqualWidthRow, CardGrid, .readableWidth(), .hitTargetOutset() (lays out 44 pt), HitArea / .hitShapeOutset()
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
│   ├── Core/              # ChartScale, BarLayout, ChartPath, PolarMath, AxisLabelPlacement, ChartEntrance, ChartPalette, CartesianFrame,
│   │                      # ChartSpanAxis, DayHeatLayout, HeatLevels, DotStack, ShareScale
│   ├── Charts/            # MisotoBarChart, MisotoLineChart, MisotoComboChart, MisotoSparkline, MisotoDonutChart, MisotoGauge, MisotoRadialBarChart,
│   │                      # MisotoRadarChart, MisotoHeatGrid, MisotoProportionStrip, MisotoRangeChart, MisotoSpanChart, MisotoDotStrip,
│   │                      # MisotoRangeBand, MisotoShareChart, MisotoHourColumns, MisotoHourDial, MisotoDeviationChart, MisotoDumbbellChart
│   └── Resources/         # Localizable.xcstrings (en, fr, ja, ko, zh-Hans, zh-Hant)
├── MisotoWeather/         # WeatherFamily, WeatherFrameCatalog, WeatherReading, WeatherCredit, WeatherProvider, WeatherKitProvider,
│                          # DeviceLocator, WeatherCachePolicy, WeatherStore, TabIconPlayback, WeatherTabIcon, LowPowerMode,
│                          # Season/Hemisphere, DayPart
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
- `MisotoWeather`: iOS, iPadOS, macOS, watchOS, and Extension-safe. The app needs the WeatherKit capability.

## Charts (`MisotoCharts`)

A chart family drawn by the kit itself (Decisions 0007, 0008 and 0009): bar (vertical, horizontal, grouped, stacked, percent), line and area with a selectable curvature, bar-plus-line, sparkline, donut and pie, gauge, radial bars, radar, heat grid (a matrix, or a calendar that fits a year at a phone's width and pages by year), proportion strip, range, range band, dumbbell, share (count columns under a share line, two scales), hour columns, hour dial, deviation from the mean, dot strip, and spans on a time axis. Every chart takes its colours and type from `Theme`, prints a scale or its values, reads a tap and a scrub on a callout line (a tap is felt, a scrub is silent), carries an `AXChartDescriptor`, and draws its marks on `Motion.draw`:

```swift
MisotoBarChart(categories: days, series: [ChartSeries("Steps", values: steps)], showsValues: true, title: "Steps")
MisotoLineChart(categories: months, series: [thisYear, lastYear], interpolation: .curved(0.6), area: .gradient)
MisotoDonutChart(spending, centerLabel: "This month")
MisotoHeatGrid(days: stepsByDay, startingOn: firstDay, today: .now, format: .unit("steps"))
MisotoSpanChart(rows: weekOfStays, axis: .day, mark: hourNow, markLabel: "Now", total: .unit("h"))
MisotoShareChart(months, countTitle: "Plays", shareTitle: "Share of all listening")

// Series colours, once at the root (the default is derived from the theme). `accent` colours the one mark a
// chart sets apart (the peak column, today's ring, the median's rule); without it each keeps its own ink:
RootView().chartPalette(ChartPalette(series: brandSeriesColors, accent: brandAccent))

// A selecting tap ticks (docs/haptics.md); an app whose charts are read in silence turns it off:
RootView().chartSelectionFeedback(.none)

// The kit's own words ("Average", "Today", "No reading") follow the environment's locale, so an in-app
// language switch reaches the charts without a relaunch:
RootView().environment(\.locale, chosenLocale)

// A line with hours nobody measured, its axis hidden and its extremes its scale:
MisotoLineChart(categories: hours, series: [ChartSeries("Heart rate", readings: byHour)], showsExtremes: true, valueAxis: .hidden)

// Collapse the marks in place (Motion.slow), or let them collapse as the chart leaves the layout:
chart.chartRevealed(isExpanded)
if isExpanded { chart.transition(.chartMarks) }   // toggled inside withAnimation(Motion.draw)

// Marks arrive once, when the chart is first on screen, and move to new data. Name the series and they
// arrive afresh for another one instead of morphing between two subjects:
chart.chartIdentity(artist.id)

// The same arrival for an app's own plot:
ownPlot.chartEntrance(.wipe, id: series)           // or .chartEntrance($progress, id: series)
```

Decision 0009 lists every option the first adopter needed, with the call an app writes for each (its "Migration map").

## Weather (`MisotoWeather`)

The sky over the device, for an app that wears it (Decision 0010): WeatherKit's conditions folded into ten families
(day and night), a reading without coordinates, a store that refreshes only when the app comes to the front, and a tab
icon that plays its four frames twice and rests. The kit never draws a glyph: each app keeps its own frames in its asset
catalog as `<prefix>/<family>-<1…4>-<outline|filled>` and names the prefix.

```swift
// Once, with the app's own location grant (from its Core Location delegate) and defaults key prefix:
let grant: @MainActor () -> WeatherLocationGrant = { locationModel.weatherGrant }
let weather = WeatherStore(
    provider: WeatherKitProvider(locator: DeviceLocator(grant: grant)),
    defaults: .standard, keyPrefix: "app.weather", grant: grant
)
// On scenePhase == .active:     await weather.sceneBecameActive()
// When Core Location answers:   await weather.locationGrantChanged()

// The tab's icon: two loops at 175 ms on becoming active, a new sky or selection; still under Reduce Motion
// and in Low Power Mode; the plain sun without weather.
WeatherTabIcon(family: weather.family, selected: tab == .today, activations: weather.activations,
               frames: WeatherFrameCatalog(prefix: "Weather"))

// Season and part of the day, by the local clock:
Season(date: .now, hemisphere: Hemisphere(latitude: -33.9))   // southern: December is summer
DayPart(date: .now)                                              // morning 5–10, day 10–16, dusk 16–19, night 19–5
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
