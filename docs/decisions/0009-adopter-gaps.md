# 0009. What the first adopter found: a hit-target regression and fifteen chart gaps

Date: 2026-11-29. Status: accepted. Amends 0008 ("Not done, and why").

## Context

`kioku-ios` adopted AppleKit 0.4.0 and migrated ten of its chart families to `MisotoCharts`. It kept six of its own (`TrendChart`, `CountColumns`, `HourDial`, `HourLineChart`, `MonthStrip`, `Sparkline`), kept a local key beside a seventh (`RatingShadeKey` under `MisotoDotStrip`), set a second palette for one chart (`chartsUnderALine` for `MisotoShareChart`), and worked round one layout modifier by hand. Each of those is a gap in the kit. This record closes them.

The sections are numbered as the adopter's list was. Every change is opt-in through a parameter or an environment value, with two exceptions stated where they occur: the hit target (section 1, a regression restored) and the year printed on January (section 7, a label that was ambiguous). Every snapshot golden recorded before this change still passes without being re-recorded.

## 1. The hit-target regression, stated plainly

`View.hitTargetOutset(minSize:)` shipped in 0.3.0 as `frame(minWidth: minSize, minHeight: minSize).contentShape(.rect)`: it laid out a 44 pt target, so two neighbouring targets could not overlap.

Commit `939f7a4` (#17, "fix audit defects, tighten snapshots and CI gates") replaced that body with `contentShape(HitArea(minSize:))`: only the hit shape widens, and the view keeps its own size in the layout. It kept the name and the signature. It was released as **0.3.2, a patch**, and carried unchanged into 0.4.0. `kioku-ios` went from 0.3.1 to 0.4.0 and met it there.

That was a breaking change to layout under an unchanged API, in a patch release, with no changelog entry naming it. Every control an adopter had sized with the modifier silently shrank to its drawn size and its target began to overlap its neighbours'. Nothing failed to compile, and the same commit added a test asserting the new behaviour (`hitTargetOutsetPreservesVisualLayoutSize`), so nothing in CI could catch it. Decision 0003 says a breaking change is visible in the version an app has to accept, and before 1.0 moves the minor; this one moved the patch.

**Restored:** `hitTargetOutset(minSize:)` lays out at least `minSize × minSize` again (the 0.3.0 and 0.3.1 behaviour), and that is the default.

**The other form keeps existing, under its own name:** `hitShapeOutset(minSize:)` widens only the hit shape. It is right for a control drawn inside a tight geometry whose surroundings already keep neighbours apart.

**The kit's own two callers** (`MisotoToggleStyle`, the heat grid's pager chevrons) move to `hitShapeOutset`, so both keep the size they have drawn at since 0.3.2 and their goldens do not move. Whether the toggle should lay out 44 pt again, as it did in 0.3.0 and 0.3.1, is a separate question about that component and is not decided here.

**Pinned:** `LayoutTests.hitTargetOutsetLaysOutTheMinimumTarget` asserts a 12 pt view renders 44 × 44 pt, `hitTargetOutsetKeepsNeighbouringTargetsApart` asserts two of them side by side take 88 pt, and `hitShapeOutsetPreservesVisualLayoutSize` asserts the other form leaves 12 × 12 pt.

An adopter who relied on the 0.3.2 or 0.4.0 behaviour (a control that must not grow) renames the call to `hitShapeOutset`. An adopter who worked round it by hand deletes the workaround.

## 2. Selection feedback is an environment value

`docs/haptics.md` gives a selecting tap the `.selection` tick, and 0008 made a scrub silent. `kioku-ios`'s own rule is that reading a chart is silent altogether. `ChartSelectionFeedback` (`.selection`, `.none`) is read from the environment by every chart; `.chartSelectionFeedback(.none)` at the root silences the tap. The default is unchanged.

## 3. `ChartPalette` gains an accent role

A chart often sets exactly one mark apart: the peak column, today's ring, the median's rule, the dot where a share peaked, the "now" rule across lanes. `kioku-ios` draws that mark in rust and everything else in ink; the kit drew it in whatever ink the chart already had, so the app's one hue had nowhere to go.

`ChartPalette(series:accent:accentText:)`. `accent` colours the emphasised mark; `accentText` colours its figure or label and falls back to `accent` (set it when the fill colour does not reach text contrast). Both default to nil, and nil means **the ink that mark had before the role existed**: the series colour for a column or a spoke, the theme's ink for a ring, a rule and a label. A palette without an accent draws exactly as before.

Every chart that emphasises a mark reads it:

| Chart | The emphasised mark |
| --- | --- |
| `MisotoBarChart` (one series) | the highlighted columns or rows, and their figures |
| `MisotoHourColumns` | the peak hour's column and its figure |
| `MisotoDeviationChart` | the peak column and its figure |
| `MisotoHourDial` (`marksPeak`) | the peak spoke and the peak line in the centre |
| `MisotoHeatGrid(days:)` | today's ring, and its key |
| `MisotoHeatGrid` matrix (`marksPeak`) | the ring round the highest cell |
| `MisotoDotStrip` | the median or mean rule and its label; the highlighted dot's ring |
| `MisotoShareChart` | the dot where the share peaked, and its figure |
| `MisotoSpanChart` | the `mark` rule and its label on the axis |
| `MisotoRangeChart` | the marker ring |

Not accented, on purpose: the selection ring (the finger's, always ink), a line chart's `reference` rule and a range band's mean (quiet rules a reading is judged against, not marks set apart), and a bar chart with several series (each colour already means its series; only the tones change).

## 4. `MisotoLineChart`

- **Gaps.** `ChartSeries(_:readings:)` takes `[Double?]`; nil is a category nothing was measured in. The line is drawn one run of readings at a time and breaks over a gap, the area under it breaks with it, a reading alone between two gaps is a point, the extremes ignore gaps, the callout says "No reading", and the audio graph is silent there. A gap in a *stacked* series counts as nothing, since a stack has no way to omit a layer. This reverses 0008's "left until a second chart needs it": the second chart was `HourLineChart`.
- **A key for the provisional point.** `provisionalLabel` names the hollow last point under the plot ("Sep so far"), beside the reference rule's key when there is one.
- **A hidden value axis.** `valueAxis: .hidden` drops the tick column and every gridline but the floor; with `showsExtremes` the two labelled extremes are the scale. `ChartValueAxis` (`.trailing`, `.leading`, `.hidden`) is shared with `MisotoRangeBand`.
- **Axis candidates.** `axisCandidates` offers only the named categories to the label thinner: the first month and every third, periodic by construction rather than by a fifth of a point of measured width.

## 5. `MisotoBarChart`

- **Per-bar emphasis.** `emphasis: ChartEmphasis(highlighted:receded:)`: a set of categories in full ink, and a set a further step back than the rest (the weekend's two days). It is joined with the existing `highlighted: Int?`, and horizontal rows take it too, which 0008 had left undone.
- **A maximum column width.** `maximumBarWidth`; nil keeps 32 pt.
- **A bare format for figures on bars.** `valueFormat` prints the figure on the bar ("12"); `format` stays the axis, the callout and VoiceOver ("12 flights").
- **A callout label.** `calloutLabels` names each category in the callout and to VoiceOver ("August") while `categories` stays the label under the column ("8").
- **A packed axis.** `axisLabels: .packed` prints every category label that physically fits (see section 12).

## 6. `MisotoHourDial`

- **The peak.** `marksPeak` draws the highest hour's spoke in full ink (the accent, when there is one) with the rest a step back, and names it in the centre under the day's figure: "Peak 18:00 · 112 bpm".
- **No "lowest".** `showsLowest: false` drops the lowest hour from the line under the dial: for a count it is a zero. With `marksPeak` the line goes altogether, since the centre already names the highest.
- **The offered width.** `diameter: nil` fills the width the dial is given; a number still fixes it. The parameter's type widened from `CGFloat` to `CGFloat?`, which every existing call still satisfies.

## 7. `MisotoHeatGrid(days:)`

- **The opening page.** `opening: .latest` (the default), `.busiest`, or `.year(2025)`. Busiest is the highest total for counts; for a rate it is the most measured days, with a later year as fully measured winning, so a year worn every day does not lose to the current one for not being over.
- **The reading in the legend.** `reading: .legend` prints the selected day in the legend's place and reserves no callout line above the grid: for a grid straight under its own heading. The pager stays where it is.
- **Short spans.** `centersShortSpan` centres a block narrower than its container, with its legend under it, and lets one band of eight weeks or fewer take squares up to 24 pt.
- **Counts.** `countsFromZero` leads the legend with the empty shade and a bare 0, and makes `.busiest` weigh by total. Off (a rate), the legend runs from the least reading, as before.
- **The year on January.** This one is **not opt-in**. A rolling year from September printed "Sep Oct Nov Dec Jan Feb …" with nothing saying which January. A page that holds a first of January after its own first day now prints that year in place of "Jan", in ink. `ChartSpanAxis.dates` already did the same on its month axis. A page inside one calendar year, which is every page of a paged span, is unchanged.

## 8. `MisotoHeatGrid` matrix

- **Labels inside cells.** `cellLabels[row][column]` is drawn inside each cell and the column names are no longer printed above; they remain the cells' names in the callout and to VoiceOver. A matrix whose rows are all unnamed has no row gutter. Twelve months are one row of cells each carrying its initial.
- **The peak.** `marksPeak` rings the highest cell.

## 9. `MisotoDotStrip`

- **A key for levels.** `legend: ChartShadeKey(low:high:colors:)` prints the shades between the names of their two ends under the axis.
- **An outline.** `outlinesDots` gives every dot a hairline edge, so the palest shade of a ramp still shows on paper.
- **Highlight by id.** `ChartDatum` gains an optional `id`, and `highlightedID` picks the dot by it.

## 10. `MisotoShareChart`

`columns:` is `.series` (the palette's second colour, as before), `.quiet` (the theme's ink a long step back, whatever the palette), or `.color(_:)`. The line reads over quiet columns without a palette made for one chart. The dot where the share peaked, and its figure, take the accent (section 3).

## 11. `MisotoRangeBand`

`bandName` and `averageName` put a key under the plot naming the band and the line, beside the mean's. `axisCandidates` offers only the named buckets to the label thinner, as on the line chart. `valueAxis: .leading` prints the scale down the leading edge, where the reader of a rate looks first.

## 12. `MisotoDeviationChart`

`calloutLabels` as on the bar chart. `axisLabels: .packed`: the default thinner keeps 28 pt between two labels' centres, which at twelve columns on a phone drops every second month even when the labels are one or two digits wide. Packed, only the labels' own widths decide, so "1" to "12" all print; labels too wide to stand side by side are still thinned to an even stride. The default stays spaced.

## 13. `MisotoSparkline`

`isInteractive: false` takes no touches at all, so a tappable row it sits in receives them. `showsExtremes: false` drops the rings on the highest and lowest point. `includesZero` draws the line over a floor of zero, so its height is its magnitude.

## 14. `MisotoRadarChart`

`showsLegend: false`, for a page whose own rows already name the series.

## 15. Kit strings follow the environment's locale

`MisotoChartStrings.average` and its siblings resolved through `Bundle.module` in the process's localization, fixed at launch. An app that switches language in place by setting `\.locale` on its root got its own strings in the new language and the kit's ("Average", "Median", "Today", "No reading", "No data", "Previous", "Next", the extremes sentence) in the old one until relaunch.

Every string now has a second form taking a `Locale` (`MisotoChartStrings.average(_:)`), resolved in that locale's table of the catalog. Every chart reads `\.locale` from the environment and uses that form, in what it draws and in what it tells VoiceOver; `ChartReference.average(of:)` is re-read where it is drawn. The process-localized properties stay for callers outside a view. Two strings are new, in all six languages: `chart_highest`, `chart_peak`.

Under a plain `swift build` the catalog is copied uncompiled and there is no table to resolve in: every string then reads in English, as it already did. Xcode builds, which is how every app consumes the kit, compile the tables. The tests assert the Japanese strings when the tables exist and the fallback when they do not, and one renders the same chart under two locales and asserts the pixels differ.

## Migration map

What each change unblocks in `kioku-ios`, and the call the adopter writes.

| # | Unblocks in `kioku-ios` | The adopter writes |
| --- | --- | --- |
| 1 | `ChipButtonStyle`'s hand-written `frame(minWidth:minHeight:)` + `contentShape(.rect)` | `.hitTargetOutset()` (44 pt laid out). Where the 0.4.0 form was wanted: `.hitShapeOutset()` |
| 2 | The app's rule "tap and scrub are silent", on every migrated chart | `RootView().chartSelectionFeedback(.none)` |
| 3 | Rust on the one emphasised mark, in every chart below | `RootView().chartPalette(ChartPalette(series: inkRamp, accent: Palette.rust, accentText: Palette.rustText))` |
| 4 | `TrendChart` | `MisotoLineChart(categories: months, series: [ChartSeries(name, values: values)], interpolation: .soft, area: .gradient, showsExtremes: true, reference: .average(of: wholeMonths), lastIsProvisional: endsPartial, provisionalLabel: "Sep so far", valueAxis: .hidden, axisCandidates: Array(stride(from: 0, to: months.count, by: 3)), format: format, height: 90)` |
| 4 | `HourLineChart` (unmeasured hours) | `MisotoLineChart(categories: hours, series: [ChartSeries(name, readings: valuesByHour)], valueAxis: .hidden, axisCandidates: [0, 6, 12, 18, 23], format: format, height: 64)` |
| 5 | `CountColumns` | `MisotoBarChart(categories: shortNames, series: [ChartSeries(name, values: counts)], showsValues: true, emphasis: ChartEmphasis(highlighted: [latest], receded: weekend), format: .unit("flights"), valueFormat: .number, calloutLabels: fullNames, axisLabels: .packed, maximumBarWidth: 22, height: 64)` |
| 6 | `HourDial` | `MisotoHourDial(hours, centerValue: figure, centerLabel: unit, night: span, nightLabel: label, marksPeak: true, showsLowest: false, format: format, diameter: nil)` |
| 7 | The migrated `DayHeatGrid` call sites (`MusicDaysBlock`, `FinanceCategoryBlocks`, `FinanceMerchantBlocks`, `HealthMetricSeries`, `MailSenderContent`, …), at their pre-migration quality | `MisotoHeatGrid(days: values, startingOn: first, calendar: calendar, today: .now, opening: .busiest, reading: .legend, centersShortSpan: true, countsFromZero: absentIsZero, format: format)`; a named year: `opening: .year(2025)`. The year on January needs no call |
| 8 | `MonthStrip` | `MisotoHeatGrid(rows: [""], columns: monthNames, values: [counts.map(Double.init)], cellLabels: [monthInitials], marksPeak: true, format: format)` |
| 9 | `RatingShade` + `RatingShadeKey` beside `MisotoDotStrip` (`ScreenSetBlocks`, `BookSubjectBlocks`, `ScreenPersonBlocks`) | `MisotoDotStrip(dots, highlightedID: subject.id, legend: ChartShadeKey(low: "★", high: "★★★★★", colors: shades), outlinesDots: true, format: format)`, each dot built `ChartDatum(title, year, color: shades[stars - 1], id: work.id)` |
| 10 | `KiokuTheme.chartsUnderALine`, and the `.chartPalette` override at each of its call sites | `MisotoShareChart(buckets, countTitle: "Plays", shareTitle: "Share of all listening", columns: .quiet)` |
| 11 | The migrated `RangeBand` (`HealthMetricSeries`), with its key and leading scale | `MisotoRangeBand(readings, bandName: "Lowest to highest", averageName: "Daily average", valueAxis: .leading, axisCandidates: everySeventh, format: format)` |
| 12 | The migrated `DeviationColumns` (`HealthStepsPage`, `HealthMetricBlocks`, `FinanceCategoryBlocks`), twelve months each labelled | `MisotoDeviationChart(categories: monthNumbers, deviations: deviations, calloutLabels: monthNames, axisLabels: .packed)` |
| 13 | `Sparkline` in a rank row (`CodingWalkBlocks`) | `MisotoSparkline(series, interpolation: .linear, showsValue: false, showsExtremes: false, includesZero: true, isInteractive: false, title: label).frame(width: 56)` |
| 14 | `ElementBalanceBars`, whose rows beneath already name the series | `MisotoRadarChart(axes: elements, series: [visible, withHidden], maximum: scale, showsLegend: false)` |
| 15 | Every chart, under the app's in-place language switch (`LanguageStore`) | Nothing in the charts: `RootView().environment(\.locale, chosen)`, which the app already sets |

## Not done, and why

- **`HourLineChart`'s axis.** It places each hour at the middle of its own band and closes the axis at 24:00. `MisotoLineChart` pins its first and last point to the plot's edges, so its last label is 23. Hours with a zero that means something belong on `MisotoHourColumns`, which has the day's own axis.
- **`CountColumns`' remaining details.** The emphasised column's name is not set in semibold ink, and a zero keeps no sliver of a column.
- **`TrendChart`'s "now" dot.** The last whole period is not marked with a filled point; the provisional point after it is hollow, which says the same thing by contrast.
- **`MonthStrip`'s proportions.** Matrix cells are squares capped at 28 pt, not 26 pt-tall rectangles that fill the width, and an empty cell is the track shade without a hairline frame.
- **`MisotoToggleStyle`'s target.** See section 1.
- **A chart palette role in `Theme.Colors`.** Still deferred, as in 0007: the accent lives on `ChartPalette` until a second app adopts the family.

## Consequences

- An adopter on 0.3.2 or 0.4.0 whose controls use `hitTargetOutset` sees them grow back to 44 pt. That is the point; it is also a visible change, and the release note has to say so in its first line.
- `kioku-ios` can drop `TrendChart`, `CountColumns`, `HourDial`, `MonthStrip`, `Sparkline`, `RatingShade`, `RatingShadeKey`, `chartsUnderALine` and its chip workaround, with the differences listed above.
- `ChartSeries.values` may now hold `.nan`. Charts other than the line treat it as they always treated a value that is not a number: nothing drawn.
