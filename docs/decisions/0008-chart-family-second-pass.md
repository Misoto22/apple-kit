# 0008. The chart family, second pass: what `kioku-ios` drew that the kit could not

Date: 2026-11-29. Status: accepted. Amends 0007, section 5.

## Context

After Decision 0007 merged, `kioku-ios` went on drawing charts by hand (`Sources/Kioku/UI/Charts/`): `DayHeatGrid`, `SpanRows`, `DotStrip`, `RangeBand`, `ShareColumns`, `HourColumns`, a shared `ChartEntrance`, beside the older `TrendChart`, `CountColumns`, `DeviationColumns`, `Dumbbell`, `HourDial`, `HourLineChart`, `MonthStrip` and `RadarChart`. The maintainer asked for the merged family to be reviewed against those and against EvilCharts, and improved until the app could drop its copies.

The app adopts a kit chart only if it satisfies the app's own rules: a scale or printed values on every chart; a bar's length encodes the number printed beside it; tap and scrub selection with a callout; an `AXChartDescriptor`; no haptic on a scrub; composition available as a proportion strip; colour from theme tokens in light and dark; Dynamic Type handled.

## The gaps found

**Missing types.** No chart of intervals on a time axis; no dot strip; no min-average-max band (the range chart is rows, not a series); no chart with two labelled scales (the combo shares one, by design); no hourly column chart with the day's own axis; no dial; no columns about a mean; no dumbbell that names its two ends.

**The calendar heat grid did not fit a phone.** It laid every week in one row, so a year was fifty-three 4 pt squares. It had no today, no paging past a year, and a linear shade scale that one exceptional day washes out.

**Axes and labels.** A long category name was never cut: it pushed its neighbours off the axis, and beside a track it squeezed the track. Ticks closer together than the format's rounding printed alike (five ticks all reading `70 kg`); a value under 0.05 printed `0`; a value in the millions made a gutter a third of the plot wide. Ticks stood on the trailing edge only. The category axis could not take a natural period (the quarter points of a day).

**Values on marks.** Only bars printed theirs. A line had no figures on it, no reference level (a mean, a goal), and no way to say its last point was a period still running (EvilCharts' "buffer"). A bar chart could not set one column apart.

**Selection.** The selection haptic fired on every mark a scrub crossed, against `docs/haptics.md` rule 1 (never inside a continuous gesture).

**Empty and single-point states.** An empty chart drew an invented 0-to-1 axis and nothing else. A sparkline of one value drew nothing.

**Dynamic Type.** Rows of name, track and figure squeezed the track to nothing at accessibility sizes. Gutters measured with `@ScaledMetric` kept growing past the ceiling their labels stop at.

**Animation semantics.** Marks arrived once and moved to new data, which is right for one series changing. Handed *another* series (another artist, another year) they morphed from one subject's values to the other's, drawing a change nobody measured. An app's own plot (Swift Charts, an image) had no way to arrive the way the kit's do.

## Decision

### 1. New charts

| Kit view | Replaces in `kioku-ios` | What it is |
| --- | --- | --- |
| `MisotoSpanChart` | `SpanRows`, `SpanAxis`, `SpanRowsGeometry` | Lanes of intervals on a `ChartSpanAxis`: `.day` (0 to 24 h), `.dates(from:through:)`, or the caller's own |
| `MisotoDotStrip` | `DotStrip`, `DotStack` | Values as dots that stack, never jitter, with the median or mean ruled |
| `MisotoRangeBand` | `RangeBand`, `RangeBandGeometry` | Low-to-high band with the average through it, gaps where nothing was measured |
| `MisotoShareChart` | `ShareColumns`, `ShareScale`, `ChartTicks` | Count columns on a leading scale, share line on a trailing one, ruled at the same heights |
| `MisotoHourColumns` | `HourColumns`, `HourAxis` | One column per hour over `00 · 06 · 12 · 18 · 24` |
| `MisotoHourDial` | `HourDial` | A day as spokes round a ring, the night an arc |
| `MisotoDeviationChart` | `DeviationColumns` | Columns about a mean line |
| `MisotoDumbbellChart` | `Dumbbell` | Rows of two named readings joined by a rule |
| `MisotoHeatGrid(days:)` | `DayHeatGrid`, `DayHeatLayout`, `DayHeatScale` | Bands of whole months, paged by year, today ringed, quantile shade scale with both ends printed |

0007 section 5 kept `HourDial` and `DeviationColumns` in the app as editorial marks. They move here because the maintainer asked for them, and because nothing in them is `kioku`'s: a dial is how any day is drawn and a deviation column is how any pooled set is. What stays in the app is what was always editorial: which chart a page uses, its rust emphasis rules, `MonthStrip`'s initials inside its cells, and the under-eight-slots fallback to `RankRow`s.

The pure geometry (`DotStack`, `SpanRowsGeometry`, `ShareScale`, `ChartTicks.ceiling`, the day grid's bands, pages and slots, the heat levels) is ported from the app with its tests. Two things changed in the port: the app's `yyyy-MM-dd` keys and fixed Monday weeks became `Date` and `Calendar` (the kit has four apps and cannot assume one's keys or one's week), and UIKit text measurement became layout (the kit builds for macOS).

### 2. Existing charts

- `MisotoLineChart`: `showsExtremes`, `reference: ChartReference?` (a dashed rule named beneath the plot), `lastIsProvisional`.
- `MisotoBarChart`: `highlighted`.
- `MisotoHeatGrid`: `scale: ChartHeatScale` on both forms; the calendar form gains `today`.
- `ChartValueFormat`: a `tick` form for axes; `.number` keeps the decimals a small value needs and prints compact on an axis from ten thousand; ticks that would print alike are printed with the decimals their spacing needs; `.unit(_:maximumFractionDigits:)`.
- A category name wider than its share of the axis is cut with an ellipsis; a name beside a track is cut at a column limit. The callout and VoiceOver still say it whole.
- A chart with nothing to draw says "No data" (six languages) and rules no axis. A sparkline of one value draws its point.
- Rows of name, track and figure put the name and figure on a line above the track at accessibility sizes.

### 3. Selection is felt on a tap only

`.sensoryFeedback(.selection)` now fires when a tap changes the selection and stays silent through a scrub, in every chart. A scrub is a continuous gesture; the callout moving is its feedback.

### 4. Entrance semantics

- Once, when the chart is first a fifth on screen. Scrolling it away and back replays nothing.
- Again when the chart is handed another series: `.chartIdentity(_:)` names the series; while it stays the same, new data moves each mark, and when it changes the plot is emptied at once and the marks arrive afresh.
- Collapse and return with `.chartRevealed(_:)` and `.transition(.chartMarks)`, unchanged.
- Under Reduce Motion, or below `.chartEntranceDisabled()`, there is no arrival.
- The same semantics are public for an app's own plot in two forms: `.chartEntrance($progress, id:)` for a chart that grows its own marks, and `.chartEntrance(.rise | .wipe | .sweep | .fade, id:)` as an effect. `ChartEntranceStyle` has four cases; it is the vocabulary of one effect, not a component's visual variants, so 0001 rule 2's limit of three does not apply to it.

## Not done, and why

*Amended by Decision 0009: gaps in a line, emphasis on horizontal bars and labels inside matrix cells are now done.*

- **Gaps in a line.** `MisotoLineChart` takes a value for every category. `kioku`'s `HourLineChart` with unmeasured hours maps to `MisotoHourDial` or `MisotoHourColumns`, which both draw an absence; a line with breaks is left until a second chart needs it.
- **`highlighted` on horizontal bars**, and **`MonthStrip`'s initials inside its cells**: a one-row matrix `MisotoHeatGrid` names its columns above the cells instead.
- **The share chart's audio graph** carries the counts; the share is in the spoken reading, not a second tone, because one descriptor has one value format.
- **Sankey, brush zoom, decorative fills**: as 0007.
- **Right-to-left plots**: as 0007.

## Consequences

- `kioku-ios` can migrate chart by chart; nothing in the app moves with this change. Its ink ramp is a `ChartPalette` it sets once at the root.
- A scrub no longer ticks. An app that wanted that feedback would have to add it, against the haptics rule.
- The calendar heat grid's default shade scale is now quantile; a caller comparing against a linear legend passes `scale: .linear`.
