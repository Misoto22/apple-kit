# 0010. MisotoWeather: the sky, shared by kioku and jade

Date: 2026-12-10. Status: accepted.

## Context

`kioku-ios` shows today's sky on its Today tab icon and its "now" card: WeatherKit's 34 conditions folded into ten
glyph families, an approximate position read under the app's own location grant, a cached reading without
coordinates, and a tab icon that plays four frames twice and rests. `jade` decided (D66 point 3) that its Today tab icon
wears the sky the same way. That is the second real use, so under Decision 0001's two-app rule the model, the cache and
the playback move here; the drawing does not.

## Decision

A new product, `MisotoWeather`, layered above `MisotoMotion` (for `@ReduceMotion` and `Motion.quick`) and depending on
nothing else in the kit. It holds:

- `WeatherFamily` (ten families, `frameCount` 4) and `WeatherFrameCatalog`, which names an app's frames as
  `<prefix>/<family>-<n>-<outline|filled>`. Each app draws and ships its own frames; the kit never draws a glyph and
  takes no view closures (Decision 0001, guardrail 2).
- `WeatherReading`, `WeatherCredit`, `WeatherUnavailable`, the `WeatherProvider` protocol and `WeatherKitProvider`.
- `DeviceLocator` and `WeatherLocationGrant`: the grant is the app's, from its own Core Location delegate; the kit
  never asks for permission and never reads `authorizationStatus`.
- `WeatherCachePolicy` (30 min refresh, 3 h stale, 5 min retry by default), `WeatherDefaults` under an app-chosen key
  prefix, and the `@Observable` `WeatherStore`.
- `TabIconPlayback` (pure) and `WeatherTabIcon` (its SwiftUI driver), plus `LowPowerMode`.
- `Season`/`Hemisphere` (meteorological, flipped south of the equator) and `DayPart` (morning 5–10, day 10–16, dusk
  16–19, night 19–5), which jade needs to pick the room's light.

App-specific pieces stay in the apps: fixtures and their launch variables, settings copy, the card's glyph drawing and
its keyframes, and how the location grant is obtained.
