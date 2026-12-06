# TaskLockKit

The app's own Swift code for its persisted data (roadmap P2-02a, ADR 0001
sections 2, 3 and 6). A local package next to `App.xcodeproj`.

- `PersistedStore` (P2-02b) is the one writer of every `tl_*` key. The app's
  `Store` plugin (`ios/App/App/StorePlugin.swift`) hands it the web layer's
  reads and writes, text in and text out; native code uses its typed
  `value`, `write`, `update` and `updateList`, which refuse to replace a list
  or value they could not fully read. `reset` is "Clear data": the `tl_` keys
  and nothing else. It keeps no copy: every read goes to `UserDefaults`.
- `PreferencesStore` is the store Capacitor Preferences uses on iOS:
  `UserDefaults.standard`, keys prefixed `CapacitorStorage.`, string values.
  `PersistedStore` writes through it, so the data stays where and as it was.
- `StoredKey` lists every persisted key, and the models in `Items.swift`,
  `Models.swift`, `PageSession.swift` and `Monetization.swift` are what the keys hold. Each decodes
  the JSON the web layer writes and encodes it back so the web layer can read
  it unchanged.
- `StoredJSON` reads and writes the JSON text, with the leniency helpers the
  models share.
- `Telemetry` (P2-08a) is the native analytics entry point. Around it are the
  ports of the web layer's rules: the event names (`TelemetryEvent`), the
  property sanitizer (`TelemetryProps`), the buckets, the usage counters and
  the identity rules (`TelemetryBuckets`, `TelemetryUsage`,
  `TelemetryIdentity`). Events leave through a `TelemetrySink`: `AptabaseClient`
  and `PostHogClient`, two small clients of the providers' HTTP APIs
  (`CaptureTransport.swift` carries the requests), so no analytics SDK joins
  the app, and each provider gets from it what it got from its web SDK. Both
  are told the device (`TelemetryDevice`: phone, tablet or the app running on
  a Mac), which names it in the `User-Agent` and in PostHog's `$os` and
  `$device_type`: as the web view did on a phone and a tablet, and with a
  desktop Safari string and its reading on a Mac, whose web view string was
  never recorded.
- `TaskRules` (P3-01b1, P3-01b2, P3-01b) holds the rules of the Tasks tab,
  ported from `src/lib/taskActions.ts` and `storeLogic.ts` and held with
  XCTest to `src/lib/__fixtures__/task-actions.json`, which
  `scripts/gen-fixtures.mjs` writes from the TypeScript. `TaskRules.apply(_:to:)`
  is, from P3-01b, the one writer of `tl_tasks`: one action, read and written
  in one step of `PersistedStore`. Its result carries the events to send
  through `Telemetry`.
- `TasksModel` (P3-01b) is the native Tasks tab's view model, with
  `TasksPaywallThrottle` (a port of `src/lib/paywallTiming.ts`) and
  `TasksFormat` (the screen's dates and percentage, in the device's format).
  `@Observable` and main actor, with no UIKit or SwiftUI: it writes through
  `TaskRules.apply(_:to:)` only, shows the store as it is (read again on
  every change event, so a restore or Clear data shows at once), and asks
  for the paywall, the shell's tabs and the haptics through three small
  protocols. `TasksScreen.swift` and `TasksEnvironment.swift`, in the App
  target, render it and provide them.
- `ShellRules` (P3-01b) holds the native shell's decisions, with its tabs
  (`ShellTab`): which content the shell shows (the native Tasks screen, or
  the web view while the web layer has a sheet up that is not a tab's
  content), and whose tab changes the web layer is told of. `ShellModel`,
  `ShellView.swift` and `ShellPlugin.swift`, in the App target, keep the
  state and render what they say.
- `WeeklyReportRules`, `WeeklyReportModel`, `WeeklyReportText`,
  `WeeklyReportFormat` and `WeeklyReportView` (P2-06b) are the weekly
  report and its day-7 offer: the rules are a port of
  `src/lib/nativeWeeklyReportPlan.ts` held with XCTest to
  `src/lib/__fixtures__/weekly-report.json`, the model is the cover's view
  model (`@Observable`, main actor), and the view is the SwiftUI cover.
  `WeeklyReportPresenter` in `ios/App/App/ShellPlugin.swift` reads the
  inputs (the store, the App Group's counter, `PurchaseService`), presents
  the cover through `NativeRouter`, and provides the paywall and the close.
  Since P2-06b the package holds SwiftUI views: a new screen's view and
  view model go here, never into a new App-target file, so no task has to
  wait for the Xcode project file (the working protocol of ADR 0001,
  section 6). A view in the package imports SwiftUI only: never Capacitor,
  and never a Screen Time framework. Its strings are looked up by catalog
  key in the app's catalog (`Bundle.main`) through `WeeklyReportText`, whose
  English table is the fallback; `scripts/sync-native-strings.mjs` writes
  the catalog from `scripts/native-strings/weekly-report.json`, and
  `Day7ReportShown` is the flag (`tl_day7_report_shown`), native's alone.

## Rules

- **Never name a type after one in an Apple framework the app uses.**
  StoreKit has `AppStore` (the app calls `AppStore.requestReview(in:)`), so
  the store is `PersistedStore`: a file importing both would not compile.
  `PersistedStoreTests.swift` imports both to keep it that way.

- **Never import FamilyControls, ManagedSettings, ManagedSettingsUI or
  DeviceActivity** in `Sources/`. `scripts/check-screentime-entitlements.mjs`
  fails on it: a target that links a Screen Time framework needs the Family
  Controls entitlement, and this package is linked into test bundles.
- **Never import Capacitor.** The app owns the bridge.
- **SwiftUI views may live here** (since P2-06b): the package may import
  SwiftUI, and a new screen's view and view model go into it rather than
  into a new App-target file, which would need the Xcode project file.
- **Key names never change** (decision D16), and `StoredKey` must list exactly
  the `tl_` keys of `src/`. `src/lib/storedFixtures.test.ts` compares them.

## Tests and fixtures

The tests are not a test target here. They are in the `TaskLockTests` bundle
in `App.xcodeproj` (`ios/App/TaskLockTests`), which CI runs on an iOS
simulator, and they read the fixtures under `Tests/Fixtures` from the
checkout: one file per key, named after it, holding the text exactly as the
web layer stores it. The Vitest suites read the same files and check that the
web layer accepts each of them, so a fixture is a value both layers agree on.
`TelemetryParityTests` and `src/lib/telemetryParity.test.ts` read the
`telemetry-*.json` fixtures under `src/lib/__fixtures__` the same way: each
case is an answer both layers are held to.
