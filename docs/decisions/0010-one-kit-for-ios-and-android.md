# 0010. One kit for iOS and Android: shared values, shared policy, native rendering

Date: 2026-12-02. Status: **proposed**. Accepting it is the owner's call (Henry Chen); nothing here is done until he
does. If accepted, it amends 0004 point 4 (an Android kit "deferred until a second Android app exists") and answers the
question 0003 leaves open ("Monorepo or not is revisited if…") for the two platforms.

## Context

AppleKit is a Swift 6 package of nine targets, 13,336 lines of Swift under `Sources/` on `main` at 0.4.1 (counted with
`wc -l`). `MisotoCharts` is 8,453 of them and `MisotoGallery` 1,259; the rest is 3,624:

| Target | Lines | What it holds |
| --- | --- | --- |
| `MisotoFoundation` | 563 | `Keychain`, `BackgroundTasks`, `ImageDownsampler`, `RetryAfter`, `RateLimitRetry`, `Base64URL`, `AppleLanguages` |
| `MisotoTheme` | 465 | `ColorPair`, `FontRole`, `ShadowToken`, `Theme` (0005's roles) |
| `MisotoMotion` | 356 | `Motion`, `CubicBezier`, the motion modifiers, `ReduceMotion`, `GeneratedMotionTokens` |
| `MisotoLayout` | 284 | `FlowLayout`, `EqualWidthRow`, `readableWidth`, `hitTargetOutset` |
| `MisotoBehavior` | 1,099 | Glass (`SurfaceMaterial`, `GlassInk`), Sheets (`SheetPosition`, sheet helpers), Navigation (`TabSwitchFade`), System (`CoverWindow`, `RelockPolicy`, `AppearanceWindow`, `WindowSceneReader`) |
| `MisotoComponents` | 561 | `MisotoSpinner`, `MisotoProgress`, `MisotoToggleStyle`, `LoadingActivity`, `ToastCenter`, `MisotoStrings`, `GeneratedTimingTokens` |
| `MisotoCharts` | 8,453 | the chart family (0007 to 0009) |
| `MisotoGallery` | 1,259 | the multi-brand gallery the snapshot tests render (not a product) |
| `MisotoTesting` | 296 | `RecordingKeychain`, `BrandThemeFixtures` |

There is no toast view in the kit: 0006 removed `MisotoToastCapsule`, and what is shared is `ToastCenter`, the queue and
its timing. Each app draws its own toast.

`tokens/` holds the pipeline: `shared/misoto-motion.tokens.json` and `shared/misoto-timing.tokens.json` in the DTCG
format, `generate-shared.mjs` writing them to Swift (`GeneratedMotionTokens.swift`, `GeneratedTimingTokens.swift`), CSS
and pure-JVM Kotlin (`tokens/dist/MisotoMotionTokens.kt`, `MisotoTimingTokens.kt`), `build.mjs` for a brand's own tokens
against `schema/theme-schema.json`, `to-dtcg.mjs` to move a `{ light, dark }` palette into DTCG, and tests that fail on
drift. The Kotlin in `tokens/dist/` has no reader: nothing in revala-core's `main` names `MisotoMotionTokens` or
`app.misoto.tokens`.

### Who links it

Read on each repository's `origin/main` on 2026-12-02:

| App | Where the pin is | Pin | Products |
| --- | --- | --- | --- |
| kioku-ios | `kioku-ios/project.yml` | `minorVersion: 0.4.1` | Foundation, Theme, Motion, Layout, Behavior, Components, Charts, Testing |
| Revala (iOS) | `revala-core/apps/ios/project.yml` | `minorVersion: 0.3.2` | Foundation, Theme, Motion, Layout, Behavior, Components (the app); Foundation to Behavior (its extensions) |
| kura-ios | `kura-ios/project.yml` | `minorVersion: 0.3.1` | Foundation, Theme, Motion, Layout, Behavior, Components |
| jade | `jade/Packages/JadeKit/Package.swift` | `.upToNextMinor(from: "0.3.1")` | Foundation, Theme, Motion, Layout, Behavior, Components |

Revala's iOS app now lives in revala-core (`apps/ios`, revala-core decision 0269), not in `revala-app/revala-ios` as
the README's table says. No other repository under the maintainer's projects links AppleKit. The one Android app is
Revala's, in `revala-core/apps/android` (Compose, Material 3 `1.5.0-alpha29`), resumed by revala-core decision 0268.

### The same motion, owned twice

revala-core `brand/src/tokens.ts` on `main` (8a46b2e), lines 411 to 434, and this repository's
`tokens/shared/misoto-motion.tokens.json`:

| Fact | Revala `brand/src/tokens.ts` | AppleKit `misoto-motion.tokens.json` |
| --- | --- | --- |
| Standard curve | line 412, `easing: [0.4, 0, 0.2, 1]` | lines 3 to 7, `standardCurve` `[0.4, 0.0, 0.2, 1.0]` |
| Emphasized curve | line 414, `easingEmphasized: [0.16, 1, 0.3, 1]` | lines 8 to 12, `emphasizedCurve` `[0.16, 1.0, 0.3, 1.0]` |
| Durations | line 415, `durationMs: { fast: 150, normal: 200, slow: 300 }` | lines 13 to 24, `quickDuration` 150, `standardDuration` 200, `slowDuration` 300 ms |
| Stagger | line 417, `staggerMs: 60` | lines 54 to 57, `stagger` 60 ms |
| Rise | line 423, `riseDistance: 4` | lines 46 to 49, `enterOffset` 4 pt |
| Enter scale | line 424, `enterScale: 0.92` | lines 50 to 53, `enterScale` 0.92 |
| Breath | line 427, `breathe: { cycleMs: 1600, opacity: 0.55 }` | lines 30 to 33 and 42 to 45, `breathDuration` 800 ms (one way; `breathing()` autoreverses, so a cycle is 1,600 ms) and `breathLow` 0.55 |
| A mark drawing | line 422, `trace: { ms: 600, … }` | lines 25 to 29, `drawDuration` 600 ms |

The first seven rows are the same facts under two names. The last is the same number for "a route drawn between two
places" and "a mark drawing itself"; whether that is one fact is the owner's call. Revala's `brand/` generates its own
Swift, Kotlin and CSS from these (`emit-swift.ts`, `emit-kotlin.ts`, `emit-css.ts`), so a change to the standard curve
today is two edits in two repositories, and nothing fails if only one is made. (`packages/design-tokens/src/tokens.ts`
in revala-core holds the same lines as a copy checked by `scripts/brand-vendor`; it is not a third owner.)

Not duplicates, though near: Revala's spinner (`trimCycleMs: 1500`, `turnCycleMs: 2400`) and AppleKit's `spinDuration`
(850 ms), and Revala's `pickScale: 1.06` and AppleKit's `pressScale: 0.96`.

### What drifts if only the values are shared

The owner's requirement: the UI's logic, not only its values, stays the same across apps and platforms. A shared name
and a written spec do not hold that: two kits that agree on `LoadingTiming.minimumDisplay` can still disagree on what
happens when a load finishes 100 ms after its placeholder appeared, and nothing would fail.

## Prior art

Cited only for what the source says.

- **Spotify Encore.** Figma's design systems publication describes Encore's Mobile and Web subsystems that "share a
  foundation of design decisions", with design tokens for colour, type and spacing at that foundation
  (<https://www.designsystems.com/how-spotifys-design-system-goes-beyond-platforms/>). That article does not use the
  words "system of systems", does not count the systems before Encore, and does not say the foundation is mandatory.
  Those three claims are attributed to Spotify's own "Can I get an Encore? Spotify's Design System, Three Years On"
  (2022), which could not be opened when this was written (the URL redirects to a 404); they are left out of the
  argument below.
- **SAP Fiori for iOS and Android.** Design tokens are SAP's "cross-platform solution to managing color across iOS and
  Android"; they "map to the native OS APIs", which lets teams implement them on both platforms "while preserving the
  native OS components, behaviors, and interactions"
  (<https://www.sap.com/design-system/fiori-design-android/v26-4/foundations/design-tokens>; the iOS page,
  <https://www.sap.com/design-system/fiori-design-ios/v26-4/foundations/design-tokens>, refused an automated fetch).
  The quoted scope is colour.
- **Buffer.** Android components "built with Google's Material 3 Expressive language, fully linked to our Android
  tokens", iOS components using "Apple's Liquid Glass design language linked to our Apple tokens", aiming to be
  "somewhat streamlined whilst respecting platform-specific conventions" (<https://buffer.com/resources/popcorn-to-go/>).
- **Mozilla Application Services.** Components "built using a core of shared code written in Rust, wrapped with native
  language bindings for different platforms" (<https://mozilla.github.io/application-services/book/>); the approach is
  to "write the component in Rust then generate a set of Kotlin/Swift/JS bindings", with UniFFI for the bindings,
  against "duplicate logic across platforms" that was "difficult to maintain"
  (<https://firefox-source-docs.mozilla.org/rust-components/developing-rust-components/index.html>). The second page
  also notes a shared component still needs application glue code.
- **DTCG Format Module 2025.10**, a Final Community Group Report dated 28 October 2025 that says "This specification is
  considered stable" (<https://www.w3.org/community/reports/design-tokens/CG-FINAL-format-20251028/>). It defines
  `duration` (`{ "value", "unit": "ms" | "s" }`), `cubicBezier` and the composite `transition`; it has no spring type.
  `$extensions` carries vendor data, which tools "must preserve" when they do not understand it.
- **Material, generated per platform.** Flutter's `gen_defaults` motion template writes `Durations` and `Easing`
  classes from Material's motion tokens
  (<https://flutter.googlesource.com/mirrors/flutter/+/HEAD/dev/tools/gen_defaults/lib/motion_template.dart>). Compose
  Material 3 1.5.0 has `MotionScheme`, which "provides all the `FiniteAnimationSpec`s for a `MaterialTheme`", in a
  `standard()` and an `expressive()` scheme, with spatial and effects specs at three speeds
  (<https://developer.android.com/reference/kotlin/androidx/compose/material3/MotionScheme>). Material Components for
  Android documents a physics (spring) motion system beside its easing-and-duration slots; the springs are added, not a
  replacement, on the official pages read.
- **In the fleet.** revala-core decision 0075 pins the rules both Revala apps run with JSON test vectors
  (`packages/shared/vectors/*.json`, `{ group, version, description, cases: [{ name, input, expect }] }`, generated from
  the TypeScript reference and checked in CI), and its sync traces pin the account sync. Decision 0268 there moved
  Revala's domain logic into a Rust core with UniFFI (`engine/`); the roughly 2.3 k lines of rules that run on both the
  server and the apps stay two implementations, TypeScript and Rust, pinned by those vectors.

## Proposal

Everything AppleKit holds is one of four kinds, and each kind has one sharing rule.

### 1. Values: one base token source, generated for every platform

Motion, timing, colour roles, the type scale, spacing, radii and shadows are written once, in DTCG 2025.10, in
`tokens/` of the kit repository, and generated to Swift, Kotlin (Compose types, not only JVM primitives) and CSS.

- `duration`, `cubicBezier` and `transition` use DTCG's own types.
- A spring is `"$type": "misoto.spring"` with `{ "duration": { "value", "unit" }, "bounce" }` under
  `$extensions["misoto.spring"]`, SwiftUI's own parameters. The generator writes `Spring(duration:bounce:)` for Swift and
  `spring(dampingRatio:, stiffness:)` for Compose with `stiffness = (2π / duration)²` and `dampingRatio = 1 − bounce`
  (mass 1, `bounce ≥ 0`). That is what SwiftUI itself reports: `Spring(duration: 0.35, bounce: 0.15)` has
  `stiffness` 322.27 and `dampingRatio` 0.85, as the formula gives (checked with the local Swift toolchain for this record). A test pins
  the conversion with those cases.
- Values a policy reads (section 3) are tokens too, so a policy and a token never restate each other.

**Product tokens hold only their own.** A product's brand source (Revala's `brand/`, kura-brand, jade-brand, kioku's)
keeps its own values and its overrides, and references the base for the rest, by token path, from a pinned version of
the kit's `tokens/`.

**The duplicate is resolved toward the base.** The base already serves four apps and was taken from Revala's system in
0002. Follow-up in revala-core, not done here: `brand/src/tokens.ts`'s `motion` drops `easing`, `easingEmphasized`,
`durationMs`, `staggerMs`, `riseDistance`, `enterScale` and `breathe`, and keeps what is Revala's (`trace`, `pickScale`,
`cameraMs`, `standCycleMs`, `thinkingSweepMs`, `revalaMotion`); its emitters read the base for the rest and keep
today's generated names (`RevalaTokens.Motion…`) as aliases until both apps have moved; `system.md`'s tables follow. If
the owner decides `trace.ms` and `drawDuration` are one fact, `trace.ms` becomes a reference too.

### 2. Rendering: native per platform, names aligned, differences written down

AppleKit stays the iOS kit. An Android kit (Compose) is built beside it. A concept both kits have carries the same name
and the same parameters: `Motion.standard`, `Motion.quick`, `unlessReduced`, the `Theme` roles of 0005, `MisotoSpinner`,
`MisotoProgress`, `ToastCenter`, `LoadingActivity`. What each platform does its own way is listed in the kit's README as
a divergence, not forced alike: Liquid Glass on iOS and Material surfaces on Android; system sheets and their detents;
navigation and the tab switch's fade; the privacy cover (`CoverWindow` on iOS, a secure window flag and the recents
screenshot on Android). Each kit has a gallery and screenshot tests over every brand's fixtures, as `MisotoGallery` does.

Rendering is not pinned across platforms by tests. It is held by the shared values, the shared names and each side's
screenshots.

### 3. Policy: one owner, two implementations, drift fails a test

Policy is what a component decides that is not drawing. Read in the code on `main`:

| Piece | Policy (pinned across platforms) | Rendering or platform plumbing (native) |
| --- | --- | --- |
| `LoadingActivity` (`Feedback/LoadingTiming.swift`) | the phases `idle → pendingBeforePlaceholder → showingPlaceholder → slowNotice → timedOut` at 400 ms, 8 s and 20 s; `finish()` holding a shown placeholder until 600 ms have passed; a newer `begin()` winning over an older `finish()` (the generation token) | none: it is all policy; the views that read `phase` are the app's |
| `ToastCenter`, `ToastMessage` (`Feedback/MisotoToast.swift`) | the duration chosen (explicit, else 20 s under VoiceOver, else 5 s with an undo, else 3 s); one toast at a time, the rest first in first out; `pause()` stops the clock and `resume()` restarts the **full** duration; `triggerUndo()` dismisses, then runs the handler; dismissing presents the next | reading the system's VoiceOver state; the toast view (each app's) |
| `RelockPolicy` (`System/RelockPolicy.swift`) | locks when away `≥` grace, and on a negative elapsed time (fail closed); the first background timestamp is kept; default grace 60 s; `lock()` and `unlock()` clear the timestamps | the clocks (`Date`, `ContinuousClock`); `CoverWindow` and `OwnerAuthenticating` |
| `SheetPosition` (`Sheets/SheetDrag.swift`) | `targetStop`: a flick at `≥` 300 pt/s goes to the far stop, otherwise the stop nearest the position projected 0.2 s ahead; `shouldCollapse` at 300 pt/s or 32 pt; `rubberBand` with factor 0.55 | the gesture and the sheet itself |
| `SurfaceMaterial` (`Glass/SurfaceMaterial.swift`) | `paper(lift:)` (a cube over `0…0.95`), `isGlass` below half paper, `systemLift`, `isPaper` (paper at `.large`, at a single `.large` detent, over another sheet, centred, under Reduce Transparency), `isCenteredSheet` (regular × regular only) | the glass, the paper view, the iOS 26.0 workarounds. On Android the policy's question ("is this surface opaque yet?") stays; there is no glass to answer it with, so whether it applies is a divergence to write down |
| Sheet helpers (`Sheets/SheetHelpers.swift`) | partial detents collapse to `.large` at accessibility text sizes; no swipe to dismiss while there are unsaved changes, and a confirmation before discarding | `presentationDetents`, the dialog, `PageTopEdge`, `sheetRootClose`, `bottomActionBar` |
| Reduce Motion (`ReduceMotion.swift`, `Motion.swift`, `MotionModifiers.swift`, `MisotoSpinner`) | for each motion role, what it becomes when motion is reduced: movement becomes nothing (`unlessReduced`), a crossfade (`fadesInsteadOfMoving`, `stateRise` on `quick`), press keeps its dim and drops its scale, the breath stands still, the spinner stops turning and breathes; `press` is instant down and `quick` up; `fold` fades the leaving layer on `quick` and the arriving one on `standard` after `fast`; `arrives(order)` waits `fast + order × stagger` | reading the setting (`UIAccessibility`, `\.accessibilityReduceMotion`, `\.forcesReduceMotion`); Android's equivalent is the animator duration scale and "Remove animations" |
| `TabSwitchFade` (`Navigation/TabSwitchFade.swift`) | the arriving tab crossfades on `fast` with the standard curve, and cuts when animations are disabled | all the rest: the `UITabBarController` delegate proxy and `UIViewPropertyAnimator` |
| `CubicBezier.value` (`Motion.swift`) | the curve's `y(x)`, which Compose's `CubicBezierEasing` must match for the same four numbers | `Animation`, `CAMediaTimingFunction` |

Not policy: `MisotoSpinner`'s and `MisotoProgress`'s drawing, `MisotoToggleStyle`, `GlassInk`, `CoverWindow`,
`AppearanceWindow`, `WindowSceneReader`, the layout primitives and every chart view. `MisotoCharts/Core` (3,616 lines of
scales, ticks and layout) is pure logic of the same shape, but only kioku uses the charts and no Android app needs them;
it takes this rule if and when it gains an Android counterpart.

The policy above is about 500 lines of Swift. Four ways to keep it the same on both platforms were weighed:

| Option | One implementation? | What catches drift | Cost | Verdict |
| --- | --- | --- | --- | --- |
| A. Names and a written spec only | no, two | nothing | the least | Rejected: drift is silent, which is the problem stated |
| B. **Shared behaviour vectors**: the policy as data, a Swift and a Kotlin implementation, each run against the same files in its kit's CI | no, two | a failing test on the side that drifted, on the pull request that drifted it | a harness on each side; a clock seam where one is missing; each rule written twice | **Recommended** |
| C. A shared core for UI state machines in Rust with UniFFI, as Revala's `engine/` and Mozilla's components | yes | the type system and the core's own tests | every app links and builds Rust, including kura, jade and kioku, which have no Rust today; a call across a binding for each interaction on the main thread (UniFFI's Kotlin goes through JNA, per revala-core 0268); the owner reports a clean Release build of Revala's iOS app 24 % slower with its Rust core linked, mostly a cold compile of the core and UniFFI's binding generator on the critical path, with a fix being tried (given by the owner, not re-measured here) | Rejected for this size; kept as the place a policy moves to under the rule below |
| D. Kotlin or Compose Multiplatform sharing the UI code | yes | one codebase | Compose Multiplatform draws its own UI on iOS rather than SwiftUI or UIKit views, so Liquid Glass, system sheets and detents, Dynamic Type and SwiftUI's accessibility come only through interop, against 0001's rule that the kit builds on native controls; sharing only the policy in Kotlin brings revala-core 0268's objections to option B there (an Objective-C header for good, a Kotlin/Native runtime and collector in the widgets and the App Clip, which link the Extension-safe products) | Rejected |

B is enough here because the policy is small, each piece is a pure function or a state machine over a clock and a few
events, and the defect it guards against is two kits disagreeing, which a shared case exposes. C buys one
implementation at a cost every app pays on every build, for a few hundred lines. D gives up the native rendering that
section 2 keeps.

**The rule.**

1. **Where the vectors live.** `spec/policy/<group>.json` beside `tokens/`, one file per policy (`loading-activity`,
   `toast-center`, `relock`, `sheet-position`, `surface-material`, `reduced-motion`, `cubic-bezier`), in revala-core
   0075's shape, `{ group, version, description, cases: [{ name, input, expect }] }`, under
   `spec/policy/vector-file.schema.json`. A pure function's case is its arguments and its result. A state machine's case
   is a trace on a virtual clock: `input` is a list of `{ at, event }`, `expect` the state after each, so the 600 ms hold
   and the generation token are cases, not prose.
2. **No value twice.** A threshold a policy reads is a token (`loading.minimumDisplay`), and a case names it by path
   with an offset (`{ "token": "loading.minimumDisplay", "plusMs": -1 }`), never as a number. The values that are
   literals in the Swift today become tokens first: `SheetPosition`'s 300 pt/s, 32 pt, 0.2 s and 0.55,
   `RelockPolicy`'s 60 s default, `SurfaceMaterial`'s 0.95, 0.07 and 0.5.
3. **Who owns a policy.** The kit repository. A change to a policy is one pull request that changes the vector file
   and both implementations; it cannot pass with one side.
4. **What CI runs.** `node spec/check.mjs` (the schema, and every token path a case names exists) in the tokens job;
   on the Swift side a test target that reads every `spec/policy/*.json` and runs each case against the kit's type
   through its clock seam (`LoadingActivity` has one; `ToastCenter` needs one); on the Android side a JVM unit test in
   the policy module doing the same. A pull request touching `spec/`, `tokens/` or either implementation runs both.
   A group with no implementation on one side fails unless the kit's README lists it as a divergence.
5. **How an app adopts it.** By using the kit's type (`LoadingActivity`, `ToastCenter`, `RelockPolicy`, …), not by
   running the vectors itself. An app that needs a policy the kit lacks, and that a second app shares (0001's two-app
   rule, counting an iOS and an Android app as two), adds it to the kit with its vectors. An app that keeps its own
   version of a kit policy writes down why in its own decision log.
6. **When a policy moves to a shared core.** When it grows past what cases can cover (roughly, more than a thousand
   lines, or a state space a trace list cannot enumerate), or when a divergence would be a real defect for a person
   (a lock that opens on one platform and not the other) and the vectors have once failed to catch one. It then moves
   to a Rust core with UniFFI under the same vectors, which become that core's tests. It is never called per frame.

### 4. Platform tools: native, nothing shared

`Keychain`, `BackgroundTasks`, `ImageDownsampler`, `RecordingKeychain` and the clocks are each platform's own API; the
Android kit has its counterparts (Keystore, WorkManager, its decoder) where an Android app needs them, with no shared
test. `AppleLanguages` is split: the list of supported languages is a value (a token), the storage under the
`AppleLanguages` key is iOS's.

Small pure logic that is not UI (`RetryAfter`, `RateLimitRetry`, `Base64URL`) follows section 3's rule: two small
implementations, pinned by `spec/` vectors.

### Repository shape

apple-kit becomes one multi-platform kit repository:

```text
Package.swift, Sources/, Tests/   the Swift package; stays at the root, where SwiftPM requires its manifest
android/                          the Gradle build: Compose kit modules and the Kotlin policy module, published to Maven
tokens/                           the base DTCG source and the generators for Swift, Kotlin and CSS
spec/policy/                      the behaviour vectors and their schema
docs/decisions/                   this log
```

release-please runs as today on the fleet's reusable workflow, with the Swift package as the root component (plain
`vX.Y.Z` tags, which SwiftPM reads) and `android/` as a second component with its own prefixed tags. A change to a shared
fact (a token, a policy) lands on both platforms in one pull request, reviewed and tested together.

**The alternative**, a separate `android-kit` repository and a `tokens` repository that both depend on, is weaker on the
point that matters: a policy change is then three pull requests in three repositories released in order, the vectors
live in one repository and are run in two others against a pinned version, and nothing stops one kit from shipping a
change the other has not taken. It keeps each repository single-language and each release independent, which this
repository can also have through its two release components.

## Costs, listed apart

What accepting this costs, separately from what it buys:

1. **Building the Android kit.** The Compose counterparts of `Motion`, the Reduce Motion fallbacks, `Theme` roles over
   Material 3, `MisotoSpinner`, `MisotoProgress`, the toggle style, a gallery and screenshot tests; the Kotlin policy
   implementations (about 500 lines of Swift today). It has one consumer at first, Revala's Android app.
2. **The harnesses.** A vector runner on each side, a clock seam in `ToastCenter`, and moving the policy literals in
   section 3 into tokens, which changes generated files every app reads.
3. **Android consumption via Maven.** The fleet's CI (`Misoto22/ci`) has release, Docker and Swift package workflows
   and no Maven publish. One is needed, and a host: GitHub Packages needs an authenticated read even for a public
   package, so every consumer's CI carries a token; Maven Central needs a verified namespace and signing. Revala's
   Android build gains a remote dependency it does not have today.
4. **Renaming.** If the repository is renamed (to `misoto-kit` or similar), GitHub redirects the old URL, but SwiftPM
   derives the package identity from the URL, so jade's `.product(name:package: "apple-kit")` and every
   `project.yml`'s `url:` change in the same release; the README, comments and 0003's references follow. Keeping the
   name avoids this and leaves an Android kit inside a repository called apple-kit.
5. **Migrating Revala's brand motion.** The follow-up in section 1: `brand/`'s emitters read the base, its generated
   names stay as aliases until both Revala apps move, its spec tables are regenerated, and Revala's iOS pin moves from
   0.3.2 to the release that carries the base it reads.
6. **Two implementations of every policy**, for as long as each stays below the shared-core threshold.

## Benefits

- Each shared fact (a curve, a delay, a rule) has one owner and one pull request, on both platforms.
- Drift in policy fails a test on the pull request that causes it, on the side that drifted.
- No app builds a language it does not already build; rendering stays native on each platform.
- The Android kit starts from the iOS kit's names, values and cases instead of from a reading of its Swift.

## Not decided here

- Whether `trace.ms` and `drawDuration` are one fact.
- The repository's new name, if any.
- The Maven host.
- Which of the four kinds' work comes first. A suggested order: tokens (the spring type, the policy literals, Revala's
  brand reading the base), then `spec/policy/` with the Swift runner, then the Android kit with its runner.
