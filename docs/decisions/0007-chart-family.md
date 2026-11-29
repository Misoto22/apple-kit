# 0007. A chart family in AppleKit (`MisotoCharts`)

Date: 2026-11-29. Status: accepted.

## Context

`kioku-ios` draws every chart by hand in `Sources/Kioku/UI/Charts/` (`BarChart`, `TrendChart`, `CountColumns`, `DeviationColumns`, `Dumbbell`, `HourDial`, `HourLineChart`, `MonthStrip`, `RadarChart`, `ProportionStrip`). The maintainer finds that vocabulary too small and asked for more chart types to live in AppleKit, with the React collection EvilCharts (`legions-developer/evilcharts`, shadcn + Recharts/ECharts) as the reference for which types to offer, and for charts to animate when they load and when they collapse.

Decision 0001 lists "`kioku`'s charts" as an example of single-app structure that stays in its app under the two-app rule. This record amends that example on the maintainer's instruction: the app's *editorial* charts stay where they are (see "Stays app-specific"), while the general chart vocabulary becomes shared so `revala-ios`, `kura-ios` and `jade` can use it without redrawing it.

EvilCharts today is one composable component per family with variant props rather than a list of named one-off charts. Its families: area, bar, line, pie/donut, radar, radial, composed (bar + line), heatmap, sankey. Its styling variants: fills (gradient, solid, dotted, lines, hatched, duotone), strokes (solid, dashed, animated-dashed), curves (bump, monotone, step), stacking (default, stacked, percent/expanded), glow, hover-highlight (other marks dim), a "buffer" (provisional last mark). Its motion: a mask wipe for lines and areas, a staggered grow from the baseline for bars, a staggered wave round a pie, all off under `prefers-reduced-motion`.

## Decision

### 1. One new target, `MisotoCharts`, at the component tier

`MisotoCharts` depends on `MisotoTheme`, `MisotoMotion` and `MisotoLayout`, ships as its own product (an app that draws no charts links nothing), and supports iOS, iPadOS and macOS. It is Extension-safe.

### 2. The kit draws its own marks; it does not build on Swift Charts

Every chart is a SwiftUI `Canvas` inside an `Animatable` view, over pure geometry (`ChartScale`, `ChartSlots`, `BarLayout`, `ChartPath`, `PolarMath`, `HeatGridLayout`, `AxisLabelPlacement`).

- **Motion is the requirement Swift Charts cannot meet.** Bars growing from the baseline with a stagger, a line drawing on along its length, an arc sweeping, and all of them running backwards on collapse need a per-mark progress the chart owns. Swift Charts animates data changes but exposes no entrance or exit progress; `kioku-ios` already wraps its Swift Charts plots in masks to fake one.
- **Half the family is not in Swift Charts.** Radar, radial gauge, calendar heat grid, proportion strip and dumbbell have no mark there, so a kit built on it would still hand-draw them, in a second style.
- **Its axis has already failed this codebase.** On iOS 27 a categorical axis prints every label whatever `AxisMarks` is given; `kioku-ios` prints its own thinned labels for that reason (`ChartAxis.place`). The kit keeps that rule as `AxisLabelPlacement`.
- **Pure geometry is testable.** Scales, ticks, band and stack layout, hit-testing, arc angles and label thinning are value-in, value-out functions under `swift test`, with no view.
- **Cost accepted**: the kit owns its scale, ticks and VoiceOver descriptor (`AXChartDescriptor` is built by hand for every chart), and gets no new Swift Charts mark for free.

### 3. The family, and the EvilCharts variants each one covers

| Kit view | EvilCharts family and variants covered | Closed variants |
| --- | --- | --- |
| `MisotoBarChart` | bar: default, horizontal, stacked, percent, gradient, hatched, hover-highlight, printed values | `orientation` (vertical, horizontal), `arrangement` (grouped, stacked, percent), `ChartFill` (solid, gradient, hatched) |
| `MisotoLineChart` | line and area: multi-series, gradient/solid/hatched area, bump/monotone and step curves, dashed stroke, glowing stroke, dots, stacked area | `ChartInterpolation` (linear, curved with a 0–1 curvature, stepped), `ChartStroke` (solid, dashed, glowing), `area` (`ChartFill?`), `stacked` |
| `MisotoSparkline` | (no EvilCharts equivalent; the inline form of line/area) | `ChartInterpolation`, `area` |
| `MisotoDonutChart` | pie, donut, padded rounded sectors, labels, centre figure | `ringRatio` (0 is a pie) |
| `MisotoGauge` | radial: full, semi, for one value | `ChartGaugeShape` (ring, semicircle) |
| `MisotoRadialBarChart` | radial: several values as concentric rings | none |
| `MisotoRadarChart` | radar: filled, lines, polygon or circle grid, multi-series | `ChartRadarGrid` (polygon, circle), `filled` |
| `MisotoHeatGrid` | heatmap: calendar, rounded cells, Monday start, thresholds | `ChartHeatLayout` (calendar, matrix) |
| `MisotoProportionStrip` | (bar "expanded" at one row; `kioku`'s share strip) | none |
| `MisotoRangeChart` | (no EvilCharts equivalent; `kioku`'s dumbbell, generalised to rows of low–high ranges) | none |
| `MisotoComboChart` | composed: bars plus one or more lines over one scale | bar `ChartFill`, line `ChartInterpolation` and `ChartStroke` |

Every variant enum is closed at three cases or fewer (Decision 0001, rule 2).

Not taken from EvilCharts, with reasons: **sankey** (no app has flow data); **animated-dashed strokes, background patterns, isometric and block bars, glowing sectors, dotted fills** (decoration that carries no data, and continuous motion a chart should not have at rest); **duotone bars** (the two tones encode nothing); **brush zoom** (a desktop pointer idiom); **loading shimmer** (`LoadingTiming` and each app's skeleton own loading); **frosted tooltip** (the callout is a reserved line above the plot, so it never covers the mark it names).

### 4. What every chart shares

- **Tokens only.** Ink, hairline, accent, type and radii come from `Theme`; durations and curves from `MisotoMotion`. Series colours come from a `ChartPalette` in the environment whose default is derived from theme roles (accent, ink tones, status hues); an app sets its own once with `.chartPalette(_:)`. The chart metrics the kit needs (bar width cap, stroke widths, dim share) are named once in `ChartMetrics`.
- **A scale or labelled values on every chart.** Cartesian charts print value ticks and thinned category labels with both ends always kept; a horizontal bar, a strip, a range row, a donut and a gauge print their values; a radar prints its ring scale; a heat grid prints its legend scale; a sparkline prints its latest value and marks its extremes.
- **Selection** by tap and by horizontal scrub (a UIKit pan on iOS that declines vertical drags, so a chart in a scroll view does not block it), a callout line with reserved height above the plot, unselected marks dimmed (a heat grid rings its cell instead, since its shades are the data), selection changes never animated. A selected point on a line is a true hollow ring cut out of the canvas, not a patch of paper colour, so it is right on any card. `.sensoryFeedback(.selection)` per `docs/haptics.md`.
- **Accessibility.** One element per chart with an `AXChartDescriptor` (audio graph), a spoken summary of extremes, and the adjustable action stepping through marks.
- **Dynamic Type.** Labels use theme type roles and scale; labels drawn inside chart geometry stop at `accessibility1` because the geometry does not grow with them, and the callout, legend and VoiceOver carry the full reading.
- **Motion.** A new shared token `motion.drawDuration` (600 ms) and `Motion.draw` (emphasized curve). Marks arrive once when the chart is first 20% on screen and change value on the same curve. They leave the way they came, backwards, on the shorter `Motion.slow` when `.chartRevealed(false)` is set or the chart is removed with `.transition(.chartMarks)`: the draw curve run backwards leaves the first marks lingering as stubs through its tail. Under Reduce Motion everything lands at once.

### 5. Stays app-specific

*Amended by Decision 0008: `HourDial` and `DeviationColumns` now have kit counterparts.*

`kioku`'s `HourDial` (a 24-hour day with a night span), `MonthStrip` (twelve named months), `DeviationColumns` (columns about a mean line), `CountColumns`' emphasis rules and `BarChart`'s under-eight-slots fallback to `RankRow`s are editorial decisions about that app's data, not chart types; they stay in `kioku-ios` and may be rebuilt over `MisotoCharts` geometry later. Page composition (which chart a page uses, its title row, its rows beneath) stays in each app.

## Consequences

- `kioku-ios` migrates chart by chart, in a later change; nothing in the app moves with this one.
- A chart palette role in `Theme.Colors` and the DTCG schema is deferred until a second app adopts the family; until then `ChartPalette` is the one place series colours are decided.
- Right-to-left mirroring of plots is not implemented; no Misoto app ships an RTL language (en, fr, ja, ko, zh-Hans, zh-Hant).
