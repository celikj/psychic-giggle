# TaskLockKit

The app's own Swift code for its persisted data (roadmap P2-02a, ADR 0001
sections 2, 3 and 6). A local package next to `App.xcodeproj`.

- `PersistedStore` (P2-02b) is the one writer of every `tl_*` key. Native
  code uses its typed `value`, `write`, `update` and `updateList`, which
  refuse to replace a list or value they could not fully read; `text` and
  `setText` are the web layer's kind of write, which only the tests use now,
  to put the web build's stored values in as they were. `SaveRefusal` says
  what a screen shows for a refusal and what `app_error` gets of it. `reset`
  is Settings' "Reset app data", what the web error screen's "Clear data"
  was: the `tl_` keys and nothing else. It keeps no copy: every read goes to
  `UserDefaults`.
- `PreferencesStore` reads and writes the store Capacitor Preferences used
  on iOS until P3-08: `UserDefaults.standard`, keys prefixed
  `CapacitorStorage.`, string values. `PersistedStore` writes through it, so
  the data stays where and as it was; the Capacitor library itself is gone.
- `StoredKey` lists every persisted key, and the models in `Items.swift`,
  `Models.swift`, `PageSession.swift` and `Monetization.swift` are what the keys hold. Each decodes
  the JSON the web build wrote and encodes it back in the same format.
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
  XCTest to `src/lib/__fixtures__/task-actions.json`, a frozen snapshot of
  the web build's answers. `TaskRules.apply(_:to:)`
  is, from P3-01b, the one writer of `tl_tasks`: one action, read and written
  in one step of `PersistedStore`. Its result carries the events to send
  through `Telemetry`.
- `TasksModel` (P3-01b) is the native Tasks tab's view model, with
  `TasksPaywallThrottle` (a port of `src/lib/paywallTiming.ts`) and
  `TasksFormat` (the screen's dates and percentage, in the device's format).
  `@Observable` and main actor, with no UIKit or SwiftUI: it writes through
  `TaskRules.apply(_:to:)` only, shows the store as it is (read again on
  every change event, so a restore or a reset shows at once), and asks
  for the paywall, the shell's tabs and the haptics through three small
  protocols. `TodayScreen.swift` renders it beside `DailiesModel` in one list
  (`TodayList`), and `TasksEnvironment.swift`, in the App target, provides them.
- `ItemRules` and `WidgetCompletionRules` (P3-02) hold the Dailies and Habits
  tabs' rules (`src/lib/itemActions.ts`, the streaks, the freezes, the widget
  "mark done" plan and the starter builder), held with XCTest to
  `src/lib/__fixtures__/item-rules.json`. `ItemWriters.swift` has the one
  native writer of `tl_dailies`, `tl_habits`, `tl_emergency_pass`,
  `tl_freezes_used` and `tl_freeze_month`, in the pattern of `tl_tasks`;
  `ItemsBridge` is what the `Items` plugin's body was without its Capacitor
  glue: since P3-08 the App target's native onboarding is its one caller,
  carrying the first run's requests out through the same writers.
  `DailiesModel` is the Dailies list's view model and `DailiesScreen` its
  SwiftUI view, here rather than in the App target (the Habits tab went with
  P3-19; its shared item views are in `ItemsViews.swift`); `ItemsSupport.swift`
  has the protocols they ask the app for (the paywall, the scanner, the
  reminders). `ShellTabs.swift` (P3-19) arranges the Today, Blocks, Stats and
  Sleep tabs around the existing screens.
- `BarcodeRules`, `BarcodeScannerModel` and `BarcodeScannerScreen` (P3-05)
  are the barcode scanner cover. The rule reads a code as stored, so that a
  UPC-A the web layer stored as 12 digits verifies with the same bars read as
  a 13-digit EAN-13; `DailiesModel.verify` and `registerBarcode` use it too.
  The model is the cover's view model (`@Observable`, main actor, no camera)
  and the view its SwiftUI screen, clear where the viewfinder is. The camera
  is the App target's: `NativeBarcodeScanner` in
  `ios/App/App/BarcodeScanner.swift` implements `DailiesScanner` over
  VisionKit's data scanner and presents the screen through `NativeRouter`.
  The view imports SwiftUI only; its strings are the web layer's messages,
  by catalog key (`scripts/native-strings/barcode.json`).
- `StatsRules` (P3-03) holds the stats' rules (`src/lib/monthlyStats.ts`,
  `src/lib/statsView.ts` and the weekly stats of `storeLogic.ts`), held with
  XCTest to `src/lib/__fixtures__/stats.json`. `StatsScreens.swift` has their
  views: the calendar strip the Tasks tab shows, the item stats sheet with
  its heatmap and `ItemStatsModel` that the Dailies and Habits rows open, and
  the weekly card for the native Settings tab (P3-06).
- `ShieldSync`, `BlockerRules` and `ShieldSnapshotBuilder` (P3-04b) hold
  the Blocker tab's rules: `src/lib/shieldSync.ts` verbatim (the three
  questions the shield sync asks, in their order, and the schedule gate),
  the actions and the drivers' inputs of `src/lib/blockerActions.ts`, the
  session and block-window functions of `src/lib/focusSessions.ts`, the
  pending dates of `storeLogic.ts` and what their schedule sync arms
  (`scheduleArming`: nothing with the switch off), the block screen's
  snapshot of
  `src/lib/shieldSnapshot.ts` with the two style functions of
  `shieldThemes.ts`, what the screen derives
  (`src/lib/nativeBlockerPlan.ts`) and the widget state's four values
  (`widgetState`, App.tsx's effect). Held with XCTest to
  `src/lib/__fixtures__/blocker-rules.json` and, through the reader in
  `ios/App/Shared/ShieldSnapshot.swift`, to the golden
  `shield-snapshot.v1.json`, both frozen snapshots of the web build's
  answers. `BlockerWriters.swift` has the one native
  writer of `tl_schedules`, `tl_focus`, `tl_focus_telemetry`, `tl_strict`
  and `tl_screentime_enabled`, in the pattern of the item writers (the
  two switches and the marker may replace an unreadable value; the list
  and the session never do); `BlockerBridge` is what the `Blocker` plugin's
  body was without its Capacitor glue, as `ItemsBridge` is for `Items`: the
  App target's native onboarding carries its focus and app-selection
  requests out through it.
  `BlockerModel` and `BlockerScreen` are the tab's view model and SwiftUI
  view, and `BlockerSupport.swift` the protocols they ask the app for
  (the status, the picker, the access prompt, the shield calls and the
  haptics), which the App target implements in `TasksEnvironment.swift`.
  The Screen Time code itself is the App target's: `ShieldCoordinator`
  drives every shield and schedule from P3-04b on.
- `ShellRules` (P3-01b) holds the native shell's decisions, with its tabs
  (`ShellTab`): which content the shell shows for the tab on screen, one
  native screen per tab since P3-06. `ShellModel` and `ShellView.swift`, in
  the App target, keep the state and render what they say.
- `Motion` (P3-07) is the screens' one motion vocabulary (`Motion.swift`):
  the two springs (the press spring, the web `celebrate` class's overshoot,
  for the celebration's appearance; the slide spring for what the web layer
  slid), the durations named for the behaviour that ran at them, and
  `Motion.adjusted(_:reduceMotion:)`, the one gate that turns an animation
  into a plain state change when Reduce Motion is on (each screen passes
  `@Environment(\.accessibilityReduceMotion)` into it). Pure SwiftUI values:
  no UIKit, nothing stored.
- `WeeklyReportRules`, `WeeklyReportModel`, `WeeklyReportText`,
  `WeeklyReportFormat` and `WeeklyReportView` (P2-06b) are the weekly
  report and its day-7 offer: the rules are a port of
  `src/lib/nativeWeeklyReportPlan.ts` held with XCTest to
  `src/lib/__fixtures__/weekly-report.json`, the model is the cover's view
  model (`@Observable`, main actor), and the view is the SwiftUI cover.
  `WeeklyReportPresenter` in `ios/App/App/NativeRouter.swift` reads the
  inputs (the store, the App Group's counter, `PurchaseService`), presents
  the cover through `NativeRouter`, and provides the paywall and the close.
  Like the Dailies and Habits screens (P3-02) and the stats screens
  (P3-03), the report's view lives in the package (the working protocol of
  ADR 0001, section 6). It imports SwiftUI only: never Capacitor, and never
  a Screen Time framework. Its strings are looked up by catalog key in the
  app's catalog (`Bundle.main`) through `WeeklyReportText`, whose English
  table is the fallback; `scripts/sync-native-strings.mjs` writes the
  catalog from `scripts/native-strings/weekly-report.json` (a templates
  file: the English is in the file, because the view has no
  `String(localized:)` call to read it from), and `Day7ReportShown` is the
  flag (`tl_day7_report_shown`), native's alone.

- `OnboardingFlow`, `OnboardingModel` and `OnboardingScreens` (P3-22) are the first run. The rules: twelve screens in Opal 3.145's onboarding structure, the saved run (`tl_onboarding_progress`), the time the user could win back, the first tasks offered and the rating ask. The model stands on them and asks an `OnboardingServices` protocol for what only the app can do (Screen Time, the picker, the paywall, the reminders, the review request, the end of a first run). The screens are in the first run's own look on the house tokens (`Palette.house`, `houseRaised`, `houseScreen`), dark in both appearances by Ali's choice; `OnboardingText` there holds their strings, the Screen Time messages included. The App target implements the protocol and hosts the screen in `NativeOnboarding.swift`.

## Rules

- **Never name a type after one in an Apple framework the app uses.**
  StoreKit has `AppStore` (the app calls `AppStore.requestReview(in:)`), so
  the store is `PersistedStore`: a file importing both would not compile.
  `PersistedStoreTests.swift` imports both to keep it that way.

- **Never import FamilyControls, ManagedSettings, ManagedSettingsUI or
  DeviceActivity** in `Sources/`. `scripts/check-screentime-entitlements.mjs`
  fails on it: a target that links a Screen Time framework needs the Family
  Controls entitlement, and this package is linked into test bundles.
- **Never import Capacitor.** There has been none in the app since P3-08;
  the rule stays so that no dependency brings it back.
- **SwiftUI and Observation are fine.** The kit may import SwiftUI and
  Observation but never Capacitor, FamilyControls, ManagedSettings or
  DeviceActivity (P3-02). A screen's views and view model can live here, so
  adding a screen needs no project file entry; the App target only hosts it.
  The Dailies and Habits screens (P3-02), the stats screens (P3-03), the
  weekly report (P2-06b) and the barcode scanner cover (P3-05) do; a view
  here looks its strings up by catalog key
  in the app's catalog, which stays with the App target.
- **Key names never change** (decision D16), and `StoredKey` must list every
  `tl_` key. `TaskLockKitTests` (`ios/App/TaskLockTests/TaskLockKitTests.swift`)
  holds it to: 46 keys, and a fixture of its own for each.

## Tests and fixtures

The tests are not a test target here. They are in the `TaskLockTests` bundle
in `App.xcodeproj` (`ios/App/TaskLockTests`), which CI runs on an iOS
simulator, and they read two sets of fixtures from the checkout:

- `Tests/Fixtures`: one file per key, named after it, holding the text as the
  web build stored it, and a few `<key>.<variant>` files for other shapes a
  key takes. `TaskLockKitTests` pins the list of keys with them: every key
  has a fixture, and its model reads it and writes back the same JSON. A new
  key needs its case in `StoredKey`, a model and a fixture.
- `src/lib/__fixtures__`: frozen snapshots of what the web build answered,
  which the XCTest suite alone reads. `TelemetryParityTests` holds the
  telemetry rules to the `telemetry-*.json` files, and each rules class to
  its own file (`TaskRulesTests` to `task-actions.json`,
  `BlockerRulesTests` to `blocker-rules.json`, and so on); the script suite
  `scripts/telemetry-doc.test.mjs` reads the telemetry ones too.
