# ADR 0001: Move from React inside Capacitor to native SwiftUI

- Status: accepted. Reviewed with `Verdict: APPROVE` and merged on 2026-12-04 (PR #53), so Phase 2 tasks may start.
- Date: 2026-12-04. Decider: Ali (`celikj`). Written for roadmap task P2-00.
- Relates to: `docs/roadmap.md` phases 2 and 3; decisions D2 (iOS 17),
  D3 (custom paywall), D4 (Premium shield extras), D7 (backup file names).
- Amended by P2-04a2 (#76) and P2-04b: native onboarding sends commands, and the web layer stays
  the writer of the onboarding flags until P3-01 (P3-02 since P3-01a, #82). See the note in
  section 2 and stage 4 in section 9.
- Amended by P2-02b (#68) and P2-02c: see the notes in sections 2 and 5. The
  persistence type this record calls `AppStore` is `PersistedStore` in
  `TaskLockKit`, renamed so it never clashes with StoreKit's `AppStore`.
- Amended by P3-04a (#97): the widget and shield snapshot drivers are still the
  web's after P3-02 (it left them, as its plan records) and move in P3-04b; the
  plugin's driver methods leave the device plugin as each effect moves; the web
  effects stay for the browser build until P3-08, off on a device. See the key
  table, sections 7, 9 and 11, and [the Blocker plan](../research/native-blocker-plan.md).
- Amended by P2-06b (#94): the working protocol of the two agent sessions, after P3-02 (#93) and
  P3-03 (#95): SwiftUI views and their view models live in `TaskLockKit`, not in the App target.
  See the note in section 6.

## Context

- **Host.** `Main.storyboard` makes `MainViewController: CAPBridgeViewController` the root view
  controller. Capacitor's `loadView()` is `final` and sets `view = webView`, so the `WKWebView`
  *is* the root view. The Capacitor view controller already presents SwiftUI: the app picker in
  `ScreenTimePlugin.selectApps` is a `UIHostingController` presented over `bridge.viewController`.
  `capacitorDidLoad()` registers `ScreenTimePlugin` by hand (15 methods: status and authorization,
  picker, shields, schedules, focus, emergency pass, widget and shield snapshots, the
  blocked-attempt count and the widget completion queue). The npm plugins arrive
  through `CapApp-SPM` (Capacitor-managed: Preferences, App, LocalNotifications, Filesystem, Share,
  Haptics, StatusBar, SplashScreen, Browser, RevenueCat via `purchases-hybrid-common`, Cordova).
  `AppDelegate` is the stock UIKit delegate forwarding to `ApplicationDelegateProxy`.
- **Web layer.** React 18 in `src/`. `App.tsx` owns five tabs, onboarding, the paywall, and effects
  that push derived state to native: shield sync (`st.sync`), scheduled blocks, midnight and timed
  re-lock schedules, the widget snapshot, the shield snapshot, notification resync. Pure logic is
  in `src/lib/*.ts` under Vitest; Playwright covers ten specs in `e2e/`.
- **Persisted state lives in two stores.**
  1. 34 `tl_*` keys through `@capacitor/preferences`. 23 go through `usePersisted.ts`: tasks,
     habits, dailies, schedules, focus session, strict mode, emergency pass, freezes, settings,
     first-run flags, the telemetry once-set. Eleven are written straight to Preferences by
     `telemetry.ts`, `telemetryUsage.ts`, `pageSession.ts`, `firstSession.ts`,
     `dismissReason.ts`, `revenueAttributes.ts` and `reviewPrompt.ts`: the install date and
     usage counters, the page session, the first locking item's marker (P1-14), the paywall
     dismiss-reason flag, the RevenueCat attribute bookkeeping and the review prompt state
     (P1-17), and three 1.0.0-era `tl_track_*` keys that this build only lists to date an
     install. Until
     P2-02b only the web layer reads or writes them. `StoredKey` in `TaskLockKit` lists all 34,
     and `src/lib/storedFixtures.test.ts` keeps that list equal to the keys `src/` names.
  2. App Group `group.com.celikj.tasklock`, keys `tasklock.*` (`ios/App/Shared/TaskLockShared.swift`,
     `ShieldSnapshot.swift`): the Family Activity selections, the blocking switch, pending lock
     dates, the widget state, the shield snapshot, the legacy-store-migration flag.
     `ScreenTimePlugin` writes them for the web layer; the extensions read them.
  The OS owns the rest: three named `ManagedSettingsStore`s (`tasklock.shield.tasks`, `.schedule`,
  `.focus`), `DeviceActivity` schedules (`tasklock.daily`, `tasklock.time.HHMM`,
  `tasklock.focus.<id>`, `tasklock.sched.<id>.<day>`, `tasklock.emergency`), pending local
  notifications, and RevenueCat's own cache (anonymous app user ID).
- **Extensions.** `ShieldConfig` (ManagedSettingsUI), `TaskMonitor` (DeviceActivity), `TaskLockWidget`
  (WidgetKit). Each compiles the shared files it needs from `ios/App/Shared/` by target membership;
  no framework, no package. The widget must never link a Screen Time framework:
  `TaskLockWidget.entitlements` has no Family Controls.
- **CI** (`ci.yml`): a Node 22 web job (metadata check, typecheck, `check:entitlements`, Vitest,
  build, Playwright) and a macOS job that runs `cap sync` and an **unsigned `xcodebuild` against
  `-sdk iphoneos`**, because the simulator SDK does not ship FamilyControls, ManagedSettings or
  DeviceActivity. Nothing under `ios/` has tests.

Constraints behind every decision below:

1. No user may lose data, a streak or a subscription. Formats only grow (lenient read, versioned
   writers); every change ships an old-format fixture.
2. Screen Time code can only be compile-checked and device-tested; a simulator cannot run it. Keep
   it thin. App Review also rejects any binary that links a Screen Time framework without the
   Family Controls entitlement; `scripts/check-screentime-entitlements.mjs` enforces this per
   target by parsing the pbxproj's Sources phases.
3. `project.pbxproj` conflicts are costly (AGENTS.md rule 8): one pbxproj task at a time, as few
   membership edits as possible.
4. `usePersisted` never writes before its first read resolved, and the `App.tsx` sync effects wait
   for `store.ready` and a definite Screen Time answer, so a default never overwrites real state.
   Native keeps that rule.
5. Telemetry event names never change; one entry point per layer; `trackOnce` milestones live in
   `tl_telemetry_once`. RevenueCat is configured once per process.

## Decision

1. **Strangler inside the shipping app**: native screens replace web screens one at a time; every stage ships.
2. **Native is the source of truth for persisted state from P2-02 on**: a Swift `AppStore` owns every
   `tl_*` key; the web layer reads and writes it through a `Store` plugin and stops calling `Preferences`.
3. **Phase 2 flows are native full-screen covers over the Capacitor view controller; Phase 3 gets a
   native shell** (a UIKit root that embeds the Capacitor view controller as a child under a native tab
   bar). A `Shell` plugin routes navigation both ways.
4. **State management is `@Observable`** (iOS 17 floor, D2): `@MainActor` classes, value-type `Codable`
   models; no third-party state library, no SwiftData (the storage format must stay what it is).
5. **Module layout**: `ios/App/Shared/` stays the layer compiled into several targets; one new local
   Swift package, `ios/App/TaskLockKit`, holds app-only pure logic and persistence; the App target holds
   the glue. The extensions, entitlements and targets are untouched in Phase 2.
   The kit may import SwiftUI and Observation but never Capacitor, FamilyControls, ManagedSettings or
   DeviceActivity (amended by P3-02: its screens' views and view models may live there, so a new
   screen needs no project file entry; the App target keeps the glue that hosts them).
6. **One driver per native effect**: each derived sync (shields, schedules, widget snapshot, shield
   snapshot, notifications, auto-freeze, auto-backup) has exactly one driving layer at a time and moves
   in a named task.
7. **Tests**: a simulator XCTest bundle (P2-01) for everything that needs no Screen Time framework, with
   fixtures shared with Vitest; the `-sdk iphoneos` compile check and device checklists cover the rest.
8. **Capacitor and React are removed (P3-08) only when the exit criteria at the end hold.** The
   `CapacitorStorage.tl_*` keys keep their names forever.

## 1. Presenting native screens next to the web view

| Option | In this project | Verdict |
| --- | --- | --- |
| A. Covers presented from the Capacitor view controller | `bridge.viewController.present(UIHostingController(...))`, `.fullScreen`; the app picker already does this with a `.formSheet`. No project change beyond new files. Web view alive underneath; tabs stay web. | **Phase 2** |
| B. Native shell, Capacitor view controller as a child | A UIKit `RootViewController` (from `Main.storyboard`) hosting a `UIHostingController` with the SwiftUI shell and a native tab bar, embedding `MainViewController` as a child VC for web tabs. Capacitor's lifecycle (bridge created in `loadView`) is unchanged. One storyboard edit plus new files. | **Phase 3, in P3-01** |
| C. A second `UIWindow` per native screen | Overlay window. | Rejected: keyboard, status bar and safe areas split between windows; no navigation link to the web content. |
| D. Big bang behind a flag | Build everything, switch once. | Rejected by the roadmap: nothing ships until the end. |
| E. Capacitor as a `UIViewRepresentable` in a SwiftUI `App` | Replace the UIKit delegate and storyboard first. | Rejected for now: changes the launch path before anything is gained. P3-08 may revisit. |

Why A then B: the Phase 2 screens (onboarding, paywall, weekly report) are modal by nature (overlays
in `App.tsx` today), while the shell changes the launch path of the shipping app and deserves its
own device checklist in a Medium task, not a High one. Phase 3 screens are tabs, which a cover
cannot express (two bottom bars, modal transitions between tabs).

Rules for both phases:

- Native screens never wait for the web view: `AppStore` is created in
  `application(_:didFinishLaunchingWithOptions:)` and reads its keys synchronously from
  `UserDefaults` (already cached by the process), so a cover can show over the launch screen while
  the web boots.
- A `NativeRouter` (`@Observable`, App target) is the only code that presents or dismisses:
  `bridge.viewController` in Phase 2, the shell from P3-01. Covers are `.fullScreen` over the app
  background (`#0A0A0F`, `capacitor.config.ts`) so launch screen, web splash (`App.tsx`'s blank
  `#0a0a0f` div until `ready`) and a cover read as one surface.
- Under a cover the web view is hidden but alive: plugin events still reach it, but **WebKit may
  throttle its timers**, so nothing time-critical may rely on web timers once a native screen can
  be in front (see Risks). In the shell, `ios.contentInset: 'always'` keeps applying inside the web
  view's container; the native bar sits outside it (device-checked in P3-01).

## 2. State: the single source of truth, stage by stage

Stages: S0 today · S1 after P2-02 · S2 after P2-04 to P2-08 · S3 after P3-01 to P3-06 · S4 after
P3-08. "Web view" = the web layer still renders and edits the data, through the `Store` plugin;
"Native" = only Swift touches it.

| Keys (`CapacitorStorage.` omitted) | S0 | S1 | S2 | S3 | S4 |
| --- | --- | --- | --- | --- | --- |
| `tl_tasks`, `tl_habits`, `tl_dailies` | Web | Native, web view | Native, web view | Native (tasks P3-01b, #91; dailies, habits P3-02) | Native |
| `tl_schedules`, `tl_focus`, `tl_focus_telemetry`, `tl_strict`, `tl_emergency_pass` | Web | Native, web view | Native, web view | Native (P3-04b; amended by P3-04a (#97): `tl_emergency_pass` since P3-02, whose driver still waits for P3-04b) | Native |
| `tl_freezes_used`, `tl_freeze_month` | Web | Native, web view | Native, web view | Native (P3-02) | Native |
| `tl_screentime_enabled` | Web | Native, web view | Native, web view; asked for by the native onboarding through the web layer (`apps_chosen`), written by the web Blocker tab (amended by P3-04a (#97)) | Native (P3-04b) | Native |
| `tl_onboarded`, `tl_starter_done` | Web | Native, web view | Native, web view; native onboarding reads them, the web layer writes them (P2-04a2) | Native (P3-02b, with the native starter builder and the onboarding's finish, `FirstRunFlags`; the web hooks read-only on iOS, the backup restore's key-level write kept; a stored value that is not a boolean is replaced by the write, these being app state with nothing of the user's in it, decided for P3-02b as #93 decided for the emergency pass record (`replacingUnreadable`); amended by P3-01a and P3-02b) | Native |
| `tl_first_unlock_paywall_shown`, `tl_onboarding_paywall_shown` (read-only) | Web | Native, web view | Native; written by the web watch until P3-02b (amended by P3-01a and P3-02b) | Native (P3-02b: `FirstUnlockWatch`, the only driver and writer, with `replacingUnreadable` as for the two flags above; `tl_onboarding_paywall_shown` read only) | Native |
| `tl_notif_prompted`, `tl_quickstart_dailies_hidden`, `tl_quickstart_habits_hidden` | Web | Native, web view | Native, web view | Native (P3-02; amended by P3-01a) | Native |
| `tl_locale`, `tl_notifications_enabled`, `tl_shield_theme`, `tl_shield_message` | Web | Native, web view | Native, web view | Native (P3-06) | Native |
| `tl_last_backup` | Web | Native, web view | Native, web view | Native (P3-06) | Native |
| `tl_telemetry_once` | Web | Native, web view | **Native** (P2-08) | Native | Native |
| `tl_install_date`, `tl_usage_stats` (telemetry counters) and the read-only `tl_track_apps_selected`, `tl_track_authorized`, `tl_track_first_locking` | Web | Native, web view | **Native** (P2-08) | Native | Native |
| `tl_page_session` (P1-13; describes the web view itself) | Web | Native, web view | Native, web view | Native, web view | Gone with the web view |
| `tl_first_locking` (P1-14; telemetry only, written once) | Web | Native, web view | **Native** (P2-08) | Native | Native |
| `tl_trial_reminder` (new in P2-05) | – | – | Native | Native | Native |
| `tl_trial_reminder_lead` (new in P3-23; the trial reminder's lead, 2 or 3 days, as chosen on the paywall's reminder step; absent reads as 3) | – | – | – | – | Native |
| `tl_day7_report_shown` (new in P2-06b; written once, by the day-7 check alone, read by it alone) | – | – | Native | Native | Native |
| `tl_appearance` (new in P3-10; the Settings tab's Appearance row writes it, the App applies it to its window) | – | – | – | – | Native |
| `tl_ipad_tip_dismissed` (new with the iPad layout; the To-Dos tab's iPad tip writes it when closed, and alone reads it) | – | – | – | – | Native |
| `tl_notification_prefs` (new in P3-13; the Settings tab's Notifications page writes it, the reminder scheduler reads it; absent reads as every kind on) | – | – | – | – | Native |
| `tl_waiting_room` (new in P3-14; Settings writes it, the Blocker's emergency pass reads it; absent reads as on, 30 seconds) | – | – | – | – | Native |
| `tl_sleep` (new in P3-14; the Blocker's sleep card and onboarding's sleep step write it, together with its block in `tl_schedules`) | – | – | – | – | Native |
| `tl_calendar` (new in P3-14; the calendar lock's page and the setup's calendar step write the switch, the page the calendars and, since P3-70, `skipped`, the events left out as hashes; the app writes the windows of the next seven days, never a title; the shield coordinator arms the next four and keeps the rest in the App Group, `tasklock.calendarQueue`, where the monitor extension arms them as earlier ones end; `skipped` is absent when empty, so what 1.2 and 1.3.0 wrote reads as before) | – | – | – | – | Native |
| `tl_milestones` (new in P3-14; written when a milestone is reached, read by the milestones page) | – | – | – | – | Native |
| `tl_peek_hat` (new in P3-61; the milestones page writes what Peek wears, the hat's moment writes that it was shown; absent reads as the hat in January and the streak's clothes after it) | – | – | – | – | Native |
| `tl_early_stops` (new in P3-54; the Blocks tab counts the locks ended early on a day, so the next wait is longer; absent or of another day reads as none) | – | – | – | – | Native |
| `tl_uninstall_lock` (new in P3-20; the Profile tab's "Prevent uninstall while blocking" writes it, the shield coordinator copies it to the App Group and onto the shield stores; absent reads as off) | – | – | – | – | Native |
| `tl_reminder_offer_closed` (new in 1.3; written once, when Today's reminder suggestion is answered or the onboarding's reminders step is put off; absent reads as open) | – | – | – | – | Native |
| `tl_streak_intro_shown` (new in P3-21; written once, the moment before the streak introduction appears, and read by its driver alone) | – | – | – | – | Native |
| `tl_onboarding_progress` (new in P3-22; a first run writes it at every screen and reads it only at its start, so an interrupted run returns to its screen with its answers; removed when the run ends) | – | – | – | – | Native |
| App Group `tasklock.*` | Plugin writes for the web | Same | Same | `ShieldCoordinator` writes (amended by P3-04a (#97): all of it in P3-04b, in three steps: the widget and shield snapshots, which P3-02 left the web's; the three schedule keys; the rest with the switch) | Same |

The telemetry rows marked P2-08 are done as two pull requests: P2-08a (#70)
added the Swift entry point and its sinks without switching anything on, and
P2-08b is the switch. P2-08b also moves PostHog (P1-18, added after this record
was written) to native, through a small client of PostHog's capture API in
`TaskLockKit` rather than the official iOS SDK. Aptabase is served the same
way, by a client of its HTTP API (#70 first linked the official SDK, which adds
the OS version, the build number and the device model to every event), so the
App target gained no package dependency for telemetry at all, and section 6's
plan to add one there did not come to pass. Exit criterion 6 stays as it lists. PostHog's identity lives outside
the `tl_` keys, in the app's `UserDefaults`, as it lived in the web view's
`localStorage`. On a device `appLaunched` is one event per process from then
on, so the `reload` tag on launches and opens is no longer sent there.

The `tl_tasks` row's move is P3-01b (#91), and it follows the handover of
P2-04a2. From then on `TaskRules.apply(_:to:)` in `TaskLockKit` is the only
writer: it reads the list from `PersistedStore` under its lock, applies one
action and writes back in one step, so a restore or Clear data that changed the
key in between is never overwritten by a stale list. The web layer's task
actions keep their API and hand their action to it over a `Tasks` bridge
(`src/lib/taskWriter.ts`), and send no event for it there, since native sends
the events of what it applied. `usePersisted` is read-only for the key on a
device: no setter, and no write of the value read at startup. A web write of
the key still on its way is waited for before the first native one
(`Store.settled`); only a backup restore makes one, and it reloads the page
right after. Backup restore and Clear data stay as they are, by key through
`AppStore`, and native reads the list again on the change. In the browser build
the web store writes as before.

State that is not persisted moves with its screen: the paywall throttle (`usePaywall`, P2-05),
`isPremium` and offerings (`useMonetization`, P2-05), the first-unlock watch (`useFirstUnlockOffer`,
P3-02, after P2-05b; amended by P3-01a), selected date and tab, pending deletes (P3-01).

How both layers agree while both exist:

- **One writer of the bytes.** From S1, `AppStore` is the only code that calls `UserDefaults.set`
  for `CapacitorStorage.tl_*`. Each web `usePersisted(key)` becomes a bridge hook with the same
  `[value, setValue, hydrated]` contract: `Store.get` once on mount, a subscription to `Store`
  change events, and `setValue` calling `Store.set(key, json)`, backed by one per-key external
  store (`useSyncExternalStore`) so two components on one key cannot drift (the concern in
  `useShieldSettings`). Every accepted mutation updates the `@Observable` store and emits
  `change { key, value }`, so an edit on a native screen appears in web tabs and the other way round.
  The eleven keys that bypass `usePersisted` go through the same `Store.get` and `Store.set`:
  the telemetry counters (`telemetry.ts`, `telemetryUsage.ts`, `firstSession.ts`), the page
  session (`pageSession.ts`, written on every tracked action), the P1-17 records
  (`dismissReason.ts`, `revenueAttributes.ts`, `reviewPrompt.ts`) and the three 1.0.0 markers;
  so do the three content keys `backup.ts` writes directly on a restore. `Store.keys` serves the 1.0.0 presence check and `AppStore.reset()`.

  > **Amended by P2-02b (#68) and P2-02c.** `usePersisted` was **not** rewritten on
  > `useSyncExternalStore`: it keeps its per-hook state and write timing, exactly as before,
  > so the web layer's behaviour did not change in the switch. It gains a subscription to
  > `Store` change events, which are sent only for native writes, and it never writes a
  > native change back (P2-02c: an echo could land after a newer native write). Two hooks
  > on one key still hold their own state, as they always did. The per-key external store
  > can come later if a screen needs it.
- **Lenient read, canonical write.** Every key has a Swift `Codable` model that decodes what the
  web writes today and tolerates what the web already tolerates: absent optional fields
  (`completedDates`, `time`, `barcode`), an unknown `tl_locale` (English), an unknown theme id
  (`ember`), and the stored text `null` for an empty `tl_focus`, `tl_emergency_pass` or
  `tl_last_backup` (read back as `null`, not the default). Item and object models keep fields
  they do not know and write them back (the web spreads objects when it updates them), and the
  list keys (`tl_tasks`, `tl_dailies`, `tl_habits`, `tl_schedules`) are read element by element:
  an element that does not decode is kept unchanged in its place and counted, so a list is never
  hidden or shortened by one bad item, and a writer can refuse to replace a list it did not fully
  read. A number out of `Int`'s range never traps. Writes go through the model, encoded
  with `.sortedKeys` and `.withoutEscapingSlashes`. The web parses JSON, so semantic equality is
  what matters; a round-trip test pins it per key. `AppStore.init` reads every key synchronously
  before accepting any mutation, so no default can overwrite real data (hydrate before write).

  > **Amended by P2-02b (#68).** The store (`PersistedStore`) keeps **no copy**: every read goes
  > to `UserDefaults`, which the system already caches. With no copy, there is nothing to hydrate
  > and nothing to go stale, so the hydrate-before-write rule holds by construction. Text from
  > the web layer is stored as it is, without being parsed or re-encoded. Only native typed
  > writes go through the models, and they refuse to replace a list or value they could not
  > fully read.
- **Clear data.** `ErrorBoundary.clearAppData` removes every `tl_` key through `Preferences.keys()`.
  From S1 it calls `AppStore.reset()`, which removes exactly the `CapacitorStorage.tl_` keys
  (Capacitor's own `KeyValueStore` is file-based, not in `UserDefaults`).

  > **Amended after P3-08 (the follow-ups of the final migration audit).** The error screen went with
  > the web layer. Its "Clear data" is **Settings › About › Reset app data**: a destructive row, a
  > confirmation that says what goes, and `PersistedStore.shared.reset(origin: .native)`, which
  > removes exactly the `tl_` keys, as `clearAppData` did, and nothing else — not the Screen Time
  > app selection (the App Group's), not the purchase, not a file. Every observer follows the empty
  > store as after a restore; the app then stands where a fresh launch of an empty install stands
  > (the onboarding, through `FirstRunLaunch`). The screen's first job, a way out of a list this
  > build cannot edit, is the alert every tab shows for a refused save (`SaveRefusal` in the kit):
  > it names the two ways out and opens Settings. Its second job, a crash at launch, has no native
  > counterpart: nothing in the launch path can fail on stored data (every read is lenient), and a
  > crash that repeats at every launch leaves the user the app's deletion, as before P1-13.
- **Notification ids.** Pending reminders live in the OS, not in `tl_*`. The web resync cancels
  everything pending and reschedules; from P2-05 it cancels only ids below 2,100,000,000 (its
  scheme: `hashId(id) * 10 + weekday`, plus the fixed ids 2,000,000,000 and 2,000,000,001). Native
  reminders (the day-5 trial note) use ids of 3,000,000,000 and up.

  > **Amended by P2-04a2 (#76).** P2-04 does not move `tl_onboarded` and `tl_starter_done`
  > to native. Native onboarding sends commands over the bridge, and the web layer
  > keeps writing those flags, `tl_tasks`, `tl_dailies`, the focus session and
  > `tl_rc_attributes`. A single writer per key rules out the three write orderings
  > found in the #69 reviews. The flags move with the store in P3-01 (P3-02
  > since P3-01a), through an explicit handoff. See the
  > [onboarding plan](../research/native-onboarding-plan.md#one-writer-per-key).

## 3. On-disk format of Capacitor Preferences on iOS (for P2-02)

Established from `node_modules/@capacitor/preferences@8.0.1`
(`ios/Sources/PreferencesPlugin/Preferences.swift`, `PreferencesPlugin.swift`, `dist/esm/web.js`):

- The store is **`UserDefaults.standard`**: the app's own defaults domain
  (`Library/Preferences/com.celikj.tasklock.plist` in the sandbox). Not the App Group, not the
  keychain, not `localStorage`.
- The default group is `.named("CapacitorStorage")` and the app never calls `Preferences.configure`
  (no such call in `src/`), so every key is stored as **`CapacitorStorage.` + key**:
  `CapacitorStorage.tl_tasks`, `CapacitorStorage.tl_onboarded`, and so on.
- Values are **plist strings** holding the web layer's `JSON.stringify` output: `[]`, `[{"id":…}]`,
  `true`, `0`, `"en"`, `"2026-12"`, `null`. Reads use `UserDefaults.string(forKey:)`, writes
  `defaults.set(_, forKey:)`.
- `Preferences.keys()` lists the prefixed keys with the prefix stripped; `remove` deletes one key.
  `migrate` and `removeOld` concern the Capacitor 2 `_cap_` prefix and are never called by this app.
- Value shapes, pinned by fixtures from `src/types.ts`, `src/lib/focusSessions.ts` and `useStore.ts`:
  ISO 8601 timestamps with milliseconds (`Date.toISOString()`), local `YYYY-MM-DD` dates, `HH:MM`
  times, epoch milliseconds for `EmergencyPass.expiresAt`, `YYYY-MM` for `tl_freeze_month`, a JSON
  array of event names for `tl_telemetry_once`. Optional fields are absent, never `undefined`.

So P2-02 reads `UserDefaults.standard.string(forKey: "CapacitorStorage." + key)` and writes the same
key with a string.

Still to verify on a device or in Xcode (not establishable from source here):

- A debug TestFlight build logs `UserDefaults.standard.dictionaryRepresentation()` filtered to
  `CapacitorStorage.`, on a fresh install and on an upgrade from the App Store build, to confirm the
  keys and that every value is a string (and that no `_cap_tl_*` leftovers exist; not expected).
- The RevenueCat anonymous app user ID. The plugin calls `Purchases.configure(apiKey:appUserID:…)`
  with `appUserID` nil, through `purchases-hybrid-common` 18.21.0 and `purchases-ios`. A native
  `Purchases.configure(apiKey:)` in the same process is expected to reuse the cached ID, but the
  SDK's storage is not in this repository. P2-05 logs `Purchases.shared.appUserID` before and after
  the switch on one device and compares, then runs a sandbox restore.

## 4. Navigation between native and web

- **Web to native (S2):** `Shell.present(screen, payload)` returns a promise
  resolving `{ outcome, … }` when the native screen dismisses. `usePaywall.show`
  becomes `present('paywall', { source, trigger, itemType, withoutLocking })`;
  a resolution of `{ outcome: 'dismissed' }` feeds the throttle as
  `close('dismissed')` does today. Also used for the onboarding replay from
  Settings and the weekly report. Closing a cover returns to the web view
  underneath, so native to web needs no message in Phase 2.
- **Shell (S3):** `Shell.navigate(tab)` from native; the web listens with
  `Shell.addListener('navigate', …)` and sets `activeTab`. At boot the web asks
  `Shell.getInfo()`; `{ embedded: true }` makes `App.tsx` render without
  `BottomNav` and route migrated tabs through `Shell.navigate`.
- **Inside native screens:** one SwiftUI `NavigationStack` per screen; no
  navigation state shared with the web. From P3-01 a tapped reminder opens
  the native Tasks tab (today nothing routes on taps beyond Capacitor's proxy).

## 5. State management

- `@Observable` (Observation, iOS 17) on `@MainActor` classes. No
  `ObservableObject`/`@Published`, no Combine store, no TCA, no SwiftData.

  > **Amended by P2-02b (#68) and P2-02c.** The persistence layer is `PersistedStore` in
  > `TaskLockKit` (so the simulator tests reach it), not App-target glue. It is a **lock-based
  > class**, not an `@Observable @MainActor` one, because the `Store` plugin calls it on
  > Capacitor's serial bridge queue and writes must stay synchronous and in call order there.
  > Its `observe` reports each change and its origin. The `@Observable` main-actor store
  > described below, holding the domain state and the mutation API, is built **on top of it in
  > P2-04**, with the first native screen. Closures given to `update` and `updateList` run under
  > the lock: they must not block on another thread or call back into the store.
- `AppStore` (App target glue over TaskLockKit): one instance, created at
  launch, holding the domain state (tasks, habits, dailies, schedules, focus
  session, strict, emergency pass, freezes, settings, first-run flags,
  `isPremium`) and the mutation API `useStore` exposes today (`addTask`,
  `toggleDaily`, `applyFreeze`, `startFocus`, …). Mutations are synchronous on
  the main actor and persist synchronously, as `usePersisted` did. Telemetry
  is emitted from the mutation API, never from view bodies, so an event fires
  once per action (P1-11 moves the web layer to the same rule).
- Derived values (lock state, streaks, pending lock dates, strict state,
  weekly stats) are TaskLockKit functions ported from `src/lib/storeLogic.ts`
  and `streakInsurance.ts`, cached by the store per content change.
- Screen Time state that lives in the OS (authorization, which stores shield,
  which schedules are registered) is **not** in `AppStore`; it is read on
  demand through the existing Swift functions, which stay the API.

## 6. Module layout

| Location | Contents | Compiled into | pbxproj |
| --- | --- | --- | --- |
| `ios/App/Shared/*.swift` (exists) | `AppBrand`, `TaskLockShared` (App Group keys, helpers), `ShieldSnapshot` (Foundation), `TaskLockShield` (Screen Time half) | App and extensions by membership, as today | When a file is added |
| `ios/App/TaskLockKit/` (new, P2-02; local Swift package, tools 5.9, `platforms: [.iOS(.v17)]`) | `Codable` models for every `tl_*` key; `PreferencesStore` (the `CapacitorStorage.` layer over an injectable `UserDefaults`); ported pure logic: `storeLogic`, `paywallTiming`, `introEligibility`, `subscriptionCopy`, purchase result mapping, `shieldSnapshot`, `shieldSync`, `focusSessions`, `monthlyStats`, `streakInsurance`, telemetry event names and prop sanitising, `uid`; fixtures under `Tests/` | App target and the test bundle only. **Never imports a Screen Time framework**, so it builds and tests on the simulator | One edit: add the product to App |
| `ios/App/App/` (exists) | `AppDelegate`, `MainViewController`, `ScreenTimePlugin`, `ShieldStateBridge`; new: `AppStore`, `NativeRouter`, `StorePlugin`, `ShellPlugin`, `ShieldCoordinator` (single driver for shields and schedules once moved), `PurchaseService`, one folder per native screen | App | Per file |
| `ShieldConfig`, `TaskMonitor`, `TaskLockWidget` (exist) | Unchanged | Unchanged | Unchanged in Phase 2 |

Rules:

- **Extensions do not link `TaskLockKit`.** They keep compiling the files they need from `Shared/`,
  so each target's imports stay visible to the entitlements check and nothing about extension
  signing changes.

  > **Amended by P2-06b (#94), the working protocol of the two agent sessions, after P3-02 (#93)
  > and P3-03 (#95) had begun it.** Only one task at a time may edit `project.pbxproj`, so new
  > SwiftUI views and their view models go into `TaskLockKit`, which may import SwiftUI (never
  > Capacitor, never a Screen Time framework), and only the wiring goes into existing App-target
  > files. The Dailies and Habits screens (P3-02), the stats screens (P3-03) and the weekly
  > report (P2-06b, `WeeklyReportView`) live there. A view there looks its strings up by catalog
  > key in the app's catalog, since the catalog stays with the App target (`scripts/sync-native-strings.mjs`
  > reads the package's Swift files, and a templates file for a view that fills its values
  > itself). The "one folder per native screen" of the table above is therefore not what the
  > App target holds.
- **New XCTest classes go at the end of an existing registered test file** in
  `ios/App/TaskLockTests/`, never into a new one, for the same reason (P2-06b).
- **The entitlements check gains one rule in P2-02:** no file under `ios/App/TaskLockKit/Sources`
  may import FamilyControls, ManagedSettings, ManagedSettingsUI or DeviceActivity. The check
  parses the pbxproj and cannot see package sources; without the rule it is blind to them.
- **`TaskLockKit` does not depend on Capacitor**, so its tests build without the bridge. New Swift
  files go into existing groups (rule 8). `CapApp-SPM/Package.swift` stays Capacitor-managed;
  native dependencies (Aptabase Swift in P2-08; RevenueCat is already linked through the plugin's
  product) are added to the **App target's** `packageReferences`.

## 7. Screen Time entitlements and the extensions stay untouched

- Bundle IDs, the App Group, every `.entitlements` file, signing settings and the three
  `NSExtensionPointIdentifier`s do not change in Phase 2 or 3.
- `ShieldContext`, the named stores, every `DeviceActivityName` and every App Group key stay
  byte-identical; the monitor and shield extensions read them, and older-snapshot mismatches are
  already covered by `ShieldSnapshot`'s versioning (`v`, all-optional fields). The widget never
  links a Screen Time framework, `TaskLockShared.swift` stays free of Screen Time imports, and
  `check:entitlements` and `verify-ipa-entitlements.sh` keep running unchanged.
- In P3-04 the bodies of `ScreenTimePlugin`'s shield and schedule methods move into
  `ShieldCoordinator` as they are, with `planShieldSync`, `desiredShields` and
  `shouldSyncNativeSchedules` ported verbatim, and the web effects in `App.tsx` are deleted in the
  same PR. No other behaviour change there.
  (Amended by P3-04a (#97).) The web effects are taken out **on a device** in the
  same commit each effect moves, by the platform guard P3-02 gave the freeze effect, and deleted
  with the web layer in P3-08, as P3-01b decided for the React `TasksView`. And a plugin method
  that stays registered is an effect the web can still drive, so each method leaves the device
  plugin (`pluginMethods`) in the commit its effect moves, while `src/native/screenTime.ts` keeps
  it for the browser build and its e2e mock. The handover is three commits, not one: the
  snapshots, the schedules, then every writer of a shield store with the screen, since two
  layers reconciling one store from inputs a moment apart can re-apply a shield the user just
  lifted. The Blocker plan's section 3 has each step with its test.
- P1-05's interactive "mark done" goes through the P2-02 contract. It is built (PR #55): the
  widget's `AppIntent` queues the tap in the App Group under the versioned key
  `tasklock.widgetCompletions` and opens the app; it never completes an item itself, because only
  the app process or a DeviceActivity schedule can lift a shield, and the stored items have one
  writer. So the key and its format are settled, and nothing is left for P1-05 and P2-02 to
  agree on: from P2-02 on, `AppStore` owns who drains that queue (the web layer until the dailies
  are native in P3-02), and keeps the key as it is.

## 8. Testing strategy

| Layer | Tool | What | Runs |
| --- | --- | --- | --- |
| Web pure logic, `src/lib` | Vitest (exists) | Stays the spec until each module's Swift port has its own tests | Web job |
| Web UI | Playwright (exists, `e2e/`) | The React screens that still ship | Web job until P3-08 |
| TaskLockKit and the pure `Shared/` files | XCTest (P2-01 for the `Shared/` files; `TaskLockKit` links in with P2-02) | One bundle, `TaskLockTests`, in `App.xcodeproj`, compiling `TaskLockShared.swift`, `ShieldSnapshot.swift`, `WidgetMarkDone.swift`, `ShieldContent.swift` and `ShieldTheme.swift` by reference and, from P2-02, linking `TaskLockKit`. Built in P2-01 without a host app, since the App scheme cannot build for the simulator. Fixtures for every `tl_*` key (decode, encode, decode: equal); `src/lib/__fixtures__/shield-snapshot.v1.json` read by both suites; parity ports of the Vitest cases (`storeLogic`, `shieldSync`, `paywallTiming`, `introEligibility`, `purchases`, `focusSessions`, `streakInsurance`, `nativeLockParity`); Swift event-name and error-code lists compared with the TypeScript lists (the `screenTimeAuth.test.ts` pattern, reversed) | iOS job: `xcodebuild test -project App.xcodeproj -scheme TaskLockTests -destination 'id=<UDID>'` after `cap sync`; `scripts/pick-ios-simulator.mjs` picks an iPhone on the image's newest iOS 17 or later runtime |
| Screen Time glue: `ScreenTimePlugin`, `TaskLockShield`, the monitor | `-sdk iphoneos` unsigned build (exists) | Compile only. The simulator lacks the frameworks, and the test bundle must not import them or `check:entitlements` fails | iOS job |
| SwiftUI screens | XCTest on view models and formatters; screenshots in the PR | Layout reviewed by eye; no view-introspection library | iOS job and manual |

Not testable in a simulator: everything FamilyControls, ManagedSettings and
DeviceActivity (authorization, the picker, shields, monitor callbacks), the
shield extension, StoreKit through RevenueCat (sandbox only), camera and
VisionKit scanning, haptics, real notification prompts and deliveries,
WidgetKit on a home screen, background relaunch, App Review's scan. Each task
lists these under "Needs device verification"; nothing is claimed verified
unless it was. CI: P2-01 adds the `xcodebuild test` step to the macOS job; the
web job's build and e2e steps stay until P3-08 removes them with the web layer;
no forbidden workflow is touched.

## 9. Stages, mapped to roadmap tasks

Dependency rules: a task starts only when every dependency's PR is merged into
its base branch (AGENTS.md). Phase 2 and 3 base on `swiftui-migration`; merge
`main` into it at the start of each session. One pbxproj task at a time. Every
stage is a TestFlight build Ali checks on a device before the next stage
starts. (Recorded after the fact, by the final audit: the per-stage builds
were **not** made. The TestFlight workflow still built the web app, so no
stage of this migration shipped to a device; the stages merged on CI, review
and the owner's go-ahead alone. What that leaves open is said with each
criterion in section 10.) A TypeScript module is deleted only in the PR that
lands its Swift port with the ported tests, never earlier.

| # | Task | What moves | Native effects after |
| --- | --- | --- | --- |
| 0 | **P2-00** (this ADR) | Decisions; `swiftui-migration` branch | Web, unchanged |
| 1 | **P2-01** XCTest in CI | `TaskLockTests` bundle, a scheme of its own, CI step | Web |
| 2a | **P2-02a** Data layer, the package | `TaskLockKit` (a model for every key, `PreferencesStore`, fixtures) with the entitlements rule for package sources; linked into the `TaskLockTests` bundle only | Web, unchanged |
| 2b | **P2-02b** Data layer, the switch | `AppStore`, `StorePlugin`, the web `usePersisted` replaced by the bridge hook for its 23 keys and the direct `Preferences` calls in `telemetry.ts`, `telemetryUsage.ts`, `pageSession.ts`, `firstSession.ts`, `dismissReason.ts`, `revenueAttributes.ts`, `reviewPrompt.ts` and `backup.ts` routed through `Store` (34 keys in all), `clearAppData` through native. The plugin writes the same App Group keys as before | Web, on the same data |
| 3 | **P2-03** Teardown (research, parallel) | – | – |
| 4 | **P2-04** Onboarding | Native cover presented after the web layer's iCloud backup check (`Documents/tasklock_auto_backup.json`, D7) resolves; sends commands over an `Onboarding` bridge so the web store keeps writing `tl_onboarded`, `tl_starter_done`, the first item, the Try Now lock and `tl_rc_attributes` until P3-01 (P2-04a2; the flags: P3-02 since P3-01a); deletes React `Onboarding`. `StarterSetup` stays a React screen until P3-02 | Web |
| 5 | **P2-05** Paywall and trial reminder | `PurchaseService` configures RevenueCat **natively from now on** (same key, `appUserID` nil, AdServices attribution on per D15); the web `configure` call goes in the same commit; the web reads `isPremium` and offerings through `Store`; `tl_trial_reminder`; the day-5 notification in the native id range | Web, except purchases |
| 6 | **P2-06** Weekly report | Native cover; reads P1-04's App Group counter | Web |
| 7 | **P2-08** Native telemetry | Swift `telemetry.track()` (Aptabase Swift or its HTTP API), same names and privacy rules; the web `telemetry.ts` keeps `sanitizeProps` and forwards `track` and `trackOnce` to native, its Aptabase provider removed so there is one SDK and one session; `appLaunched` emitted natively once per process, the web's `init()` stops emitting it | Web, except telemetry |
| 8 | **P2-07** Localization | String Catalogs for all native strings (en, tr, de, es, fr); App Store metadata drafts | – |
| 9 | **P3-01** Tasks tab | The shell: `RootViewController`, `ShellView`, Capacitor as child VC, `Shell` plugin (`getInfo`, `navigate`), web `BottomNav` hidden when embedded; Tasks screen with parity from `TasksView.tsx` and `e2e/smoke.spec.ts`; `tl_tasks` written natively (amended by P3-01a: the first-unlock watch and the quickstart, onboarding and notification-prompt flags move in P3-02) | Web (shields, schedules, snapshots, notifications) |
| 10 | **P3-02** Dailies, habits, streaks, emergency pass UI | Dailies and habits screens; the freeze planner; `tl_dailies` and `tl_habits` written natively (read-modify-write, as `tl_tasks` in P3-01); the widget completion drain; the first-unlock watch (after P2-05b); `tl_onboarded`, `tl_starter_done`, `tl_notif_prompted` and the quickstart flags with the starter builder; lock state computed natively; ~~**widget snapshot and shield snapshot drivers move to `ShieldCoordinator`** (same bytes; `ShieldSnapshot.swift` unchanged)~~ (amended by P3-04a (#97): left the web's by P3-02; stage 12 takes them) | Web (amended by P3-04a (#97): the snapshots too, until P3-04b) |
| 11 | **P3-03** Calendar strip, heatmap, stats | Screens | As 10 |
| 12 | **P3-04** Blocker tab | Blocker screen; **shield sync, scheduled blocks, midnight and timed schedules, focus and emergency pass drivers move to `ShieldCoordinator`**; web effects in `App.tsx` deleted (amended by P3-04a (#97): deleted on a device, kept for the browser build until P3-08; the **widget and shield snapshot drivers** move here too, from stage 10; delivered as P3-04a, the plan, and P3-04b, the build in three handovers) | Native: all Screen Time effects and both snapshots |
| 13 | **P3-05** Barcode proof | Data scanner (VisionKit or AVFoundation); `NSCameraUsageDescription` unchanged. Built (#99) as VisionKit's `DataScannerViewController` under the kit's `BarcodeScannerScreen`, with `BarcodeRules` so that a code the web layer stored as 12 digits (a UPC-A) verifies with the same bars read as a 13-digit EAN-13; the web relay's `scan` kind is gone, `reminders` being its only kind | As 12 |
| 14 | **P3-06** Settings, notifications, backup and restore | Settings screen; **notification scheduling moves to `UNUserNotificationCenter`** (cancel its own ids, reschedule, same deterministic ids); auto-backup; share-sheet export and file restore (Share and Filesystem plugins dropped here). Built (#102) as `SettingsScreen` and `ShieldSettingsScreen` in the kit over `SettingsModel`, `ReminderRules` and `ReminderScheduler` over `UNUserNotificationCenter` (same identifiers, cancel rule through `TrialReminder.isWebReminderId`, a notification delegate), `BackupArchive`, `AutoBackup` and `FirstRunBackupCheck`; the first run's entry stays `OnboardingFlow.firstRunEntry`; the web relay is gone and no tab is the web layer's | Native: everything |
| 15 | **P3-07** Motion and feel | Springs, `UIImpactFeedbackGenerator`, SF Pro Rounded, transitions. Built (#103) as the kit's `Motion` (`Motion.swift`: the press spring for the celebration's appearance, the slide spring for what the web slid, the durations named for the behaviour that ran at them, and `Motion.adjusted(_:reduceMotion:)`, the one Reduce Motion gate each screen feeds `@Environment(\.accessibilityReduceMotion)` into), the haptics unified behind `UIKitHaptics` (`TasksHaptics.success()` for the web's `hapticSuccess`; the scanner cover's own generator gone), and `.fontDesign(.rounded)` at the shell's root and every cover's root (the scanner's typed code field excepted) | – |
| 16 | **P3-08** Remove Capacitor and React | Built (#105) in three commits: the web tree gone but for the frozen fixtures, CI macOS-only (the script suites, the metadata and entitlement checks, XCTest, the unsigned Release compile); the Capacitor bridges, `MainViewController`, the CapApp-SPM package and the build-info plugin deleted — `ScreenTimeAccess` and `NativeRouter` keep what native code calls, `RevenueAttributes` is the `tl_rc_attributes` writer, `AppDelegate` configures Telemetry and RevenueCat from `Info.plist` keys, the onboarding's first item and Try Now run through the same native writers, and the shell loses the web front; the metadata for the four missing locales and the docs. Needs `Verdict: APPROVE` **and** Ali's explicit go-ahead | Native |
| 17 | **P3-09** Regression QA and release notes | Built (#106) as `docs/qa/regression.md` — one device checklist over everything `swiftui-migration` changed since it left `main`, ordered by what a user does (first run, items, blocking, reminders and backup, settings, purchases, telemetry, upgrades), every row citing the merged PR whose body lists it, with the bodies' "Findings not fixed" as tester-observable known gaps, the two checks no body lists in its own section, the fourteen ended e2e specs mapped to the rows that carry them (seven by #106, the other seven by #107), and the web-era rows removed with #105 (completed by #107, which found five that still described the web build) — and as the What's New drafts for the five locales under `docs/app-store/whats-new/`, each bullet mapped to its PR in the folder's README | – |

P2-02 is delivered as two pull requests: the package first (P2-02a), which
changes nothing the app stores, then the switch (P2-02b). Pure logic is
ported into `TaskLockKit` by the screen tasks that need it, never ahead of them.
Ordering: P2-04 and P2-05 may run in parallel after P2-02b and P2-03 (both
touch the pbxproj: serialize them, or let one add the files). If P2-02 has to
be split, flags and read-only keys move first and the content keys last; a key
is never owned by both layers. P2-08 starts after P2-02 and should land before
P3-01 so native screens have telemetry from their first build. P2-07 lands
before P3-01. P3-03 and P3-05 run after P3-02, in parallel with P3-04, subject
to the pbxproj rule.

## 10. Exit criteria for removing Capacitor and React (P3-08)

After P3-08 (#105), read from what GitHub holds rather than from the plan:
criteria 3, 5, 6, 7 and 8 hold; 1 (its device half), 2 and 4 are **open**,
each below with what closes it (the final audit's F14).

1. Every component under `src/components/` has a native replacement that
   shipped in a TestFlight build Ali tested, and no TypeScript reads or
   writes persisted state (`Preferences.` and `tl_` literals gone from `src/`).
   `ErrorBoundary.tsx`'s replacement is Settings › About › Reset app data
   (`PersistedStore.reset`, the same `tl_` keys its "Clear data" removed) and
   the alert every tab shows for a list this build cannot read (`SaveRefusal`);
   its crash screen has no counterpart (section 2, "Clear data").
   **Open, the device half:** every component has its replacement and no
   TypeScript reads or writes state, but none has shipped in a TestFlight
   build Ali tested, because the per-stage builds of section 9 were not made.
   Closes with: one TestFlight build of this code, once the TestFlight
   workflow is repaired, tested by Ali on a device.
2. Every native effect has a native driver, each with its task's device
   checklist ticked: shields, scheduled blocks, midnight and timed schedules,
   focus, emergency pass, widget snapshot, shield snapshot, notifications.
   **Open:** every effect has its driver, but no task's device checklist is
   ticked. The 43 merged pull requests into `swiftui-migration` from #61 to
   #107 hold 70 checkbox lines in 13 bodies, all open (62 lines in 12 bodies
   up to #105; #106 holds none; #107 holds 8), and the bodies of #90, #91,
   #98, #99 and #102 say that nothing was verified on a device. That is
   GitHub's record; if Ali ran a build on a device outside it, this is where
   it should say what and when.
   Closes with: the rows of `docs/qa/regression.md` ticked (they carry PR
   #105's 13 items), and the device lists of
   `docs/research/native-blocker-plan.md` section 10 and
   `docs/research/native-paywall-plan.md` section 9.
3. Telemetry parity: the Swift event list equals `FUNNEL_EVENTS` plus the
   legacy and shield events, with equal property names. The Aptabase key is a
   literal `Info.plist` entry, written when a build is made and read at
   launch, not a `VITE_` variable; an empty entry switches the provider off
   (a build setting would not be read).
4. Purchases verified in sandbox through the native integration: start a
   trial, cancel, Ask to Buy pending, restore, eligibility on a second
   account; the app user ID comparison from section 3 recorded in the PR.
   **Open:** none of these has been run on the native integration, since no
   build of it has reached a device. Closes with: the same five sandbox checks
   and the ID comparison on the TestFlight build, recorded in a PR.
5. Every native string is in a String Catalog (P2-07); App Store metadata is
   drafted per locale, with the new name "Hasp" (D6, decided 2026-12-09; P2-07b).
6. Project: the `Main.storyboard` root is the native shell with no Capacitor
   child; `CapApp-SPM`, `ios/App/App/public`, `config.xml`,
   `capacitor.config.json` and `capacitor.config.ts` are gone; the App target's
   package dependencies are `RevenueCat` and the local `TaskLockKit` only
   (there is no Aptabase package: the kit has its own HTTP client);
   `check:entitlements`
   passes with the same entitlements files. `package.json` keeps only what CI
   still needs; `ci.yml` drops the web build, e2e and `cap sync` steps;
   README's Architecture section is rewritten; `docs/app-store-review.md` is
   still accurate.
7. Data: `PreferencesStore` still loads the P2-02 fixtures; a fixture of every
   key as written by the last React build (1.1.x) loads unchanged; backup
   export and restore still handle the React-era file format (`version: 1`).
8. `Verdict: APPROVE` from a fresh reviewer and Ali's explicit go-ahead in
   the PR (roadmap). Merging `swiftui-migration` into `main` is Ali's call.

## 11. Risks and mitigations

| Risk | Why it bites here | Mitigation |
| --- | --- | --- |
| Two drivers fight over the shields (web sync and native both call `setShields`) | A user ends up locked out, or unlocked | Decision 6: one driver per effect, moved in a PR that deletes the web effect; `planShieldSync` ported verbatim with parity tests; the P3-04 device checklist covers lock and unlock, focus inside a block, emergency pass, midnight, force-quit during each (amended by P3-04a (#97): `docs/research/native-blocker-plan.md`, sections 3 and 10; the five writers of a shield store move in one commit, since two layers reconciling one store from inputs a moment apart can re-apply a shield the user just lifted) |
| Screen Time behaviour changes by accident | High tier by definition | Phase 2 touches no Screen Time code; the plugin's methods keep names and payloads (amended by P3-04a (#97): until an effect moves; then its method leaves the device plugin, so the web cannot drive it, while the browser build keeps it for its mock); P3-04 is the only task that moves a driver |
| App Review: entitlement per binary, 3.1.2 paywall disclosures, 2.5.1 | `docs/app-store-review.md` records a prior rejection | Test bundle and package never import Screen Time frameworks; `check:entitlements` extended to package sources; the native paywall reuses the `subscriptionCopy.ts` text; no new privacy-sensitive API beyond the camera already declared |
| Purchases: double configure, lost anonymous ID, `platformFlavor` change, AdServices (D15) | Mis-billing, or a split RevenueCat history | One configure, moved in P2-05 with the web call removed in the same commit; the ID logged before and after; the `platformFlavor` difference put to Ali; AdServices collection kept on |
| Data migration | A lost streak or task list is unacceptable | Formats never change; lenient read and canonical write; a fixture per key including `"null"`; hydrate before write; `clearAppData` parity; backup file name unchanged (D7) |
| Widgets | The widget reads the App Group; P1-05 adds an interactive one | `TaskLockWidgetState` and its key unchanged; the writer moves as a unit in P3-02 with a before-and-after byte test. P1-05's "mark done" intent only queues the tap in the App Group (`tasklock.widgetCompletions`) and opens the app; the web layer drains the queue and applies it, so `tl_tasks` and `tl_dailies` keep their one writer, and that drain moves with the dailies in P3-02 |
| Web view lifecycle: content-process terminations (P1-13) and timer throttling under a cover | Sync effects stay in the web until P3-04 | Time-critical enforcement already lives in DeviceActivity and works with the app closed; web timers only serve the visible UI; P1-13's detection stays until P3-08; once a screen is native its timers are native |
| Two telemetry paths double-count | Dashboards break mid-migration | P2-08 makes the web a forwarder to the native SDK; the `trackOnce` set is shared through `tl_telemetry_once`; a parity test on names |
| pbxproj conflicts | Rule 8 | A package holds most new files; one pbxproj task at a time; files go into existing groups |
| Memory: `WKWebView` and SwiftUI resident together | Older devices | Acceptable during the migration (SwiftUI already coexists with the web view in the picker); the web view is released in P3-08 |
| Strings diverge between React and SwiftUI | Mixed-language UI during Phase 3 | P2-07 before P3-01; the same glossary (P1-08a) and keys for shared concepts |

## 12. Open questions for Ali

One list, each with what closes it (the final audit's F18). Questions 1, 3,
4, 5 and 7 are answered (3, 5 and 7 by Ali on 2026-12-09); 6 waits for Ali,
and 2 has no subject left.

1. Keep the `CapacitorStorage.tl_*` key names after Capacitor is gone? Recommended: yes; no user
   sees them, and a rename is a migration with nothing to gain.
   **Resolved: yes, keep them (roadmap D16).**
2. From P3-01 on, users see a native bottom bar while some tabs are still web. Acceptable, or
   should Phase 3 wait until every tab is native?
   **Past its subject:** every tab has been native since P3-08, so the situation
   is over whichever way it would have been answered. It stays as asked;
   nothing closes it but Ali's word or its removal.
3. P2-05 configures RevenueCat natively, which changes `platformFlavor` from `capacitor` to the
   SDK's iOS default in RevenueCat's reporting. Acceptable?
   **Answered by Ali (2026-12-09): accepted.** Every RevenueCat chart split
   by platform flavour splits at the update; the split is accepted, and its
   date is to be noted in the dashboards. Recorded in
   `docs/research/native-paywall-plan.md` section 10 too.
4. The CI simulator destination. Answered in P2-01: none is named.
   `scripts/pick-ios-simulator.mjs` reads the image's simulators and takes an iPhone on the
   newest iOS 17 or later runtime.
5. Release cadence: one TestFlight build per stage for your device checklist (recommended), or
   several stages per build?
   No per-stage build was made (section 9), so what was left to decide is
   the builds the one device pass of `docs/qa/regression.md` runs on.
   **Answered by Ali (2026-12-09): one TestFlight build of this code for the
   whole device pass.**
6. The App's privacy manifest declares three collected data types, User ID,
   Product Interaction and Purchase History, each linked to the user and none
   used for tracking, as the "App Privacy" section of `docs/telemetry.md` says
   Ali declares in App Store Connect (the final audit's F15).
   **Open.** Closes with: Ali's confirmation of the mapping against App Store
   Connect, or his correction, applied to the manifest and that section
   together.
7. The appearance: the app was dark-only, kept from the web build by the
   coordinator's decision (Consequences); a light theme was a design task of
   its own (the final audit's F16).
   **Answered** (Ali, 2026-12-09): a light theme ships in this release, P3-10.
   The app follows the system's Light or Dark Mode by default, for new
   installs and upgrades alike, and Settings › Appearance offers System,
   Light and Dark (`tl_appearance`).

## Consequences

- Positive: every stage ships; Screen Time code and the extensions are untouched for all of
  Phase 2; data formats never change; the persistence layer has tests before any native screen
  edits it.
- Costs: two UI toolkits in one binary until P3-08; two presentation mechanisms over time (cover,
  then shell), hidden behind `NativeRouter`; a bridge hop for every web write; more
  pbxproj-touching tasks than a rewrite. Not decided here: visual design (P2-03, P3-07), the
  onboarding questions (P2-04), the new app name (D6, since decided: "Hasp"), and whether P3-08 adopts the SwiftUI `App`
  lifecycle.
- Kept from the web build, and recorded because no plan said so (the final audit's F16): the app
  is **dark-only**. The web build was (`color-scheme: dark`), and nothing in the migration decided
  otherwise; the native shell had followed the system, which put a white app on a phone in Light
  Mode under a dark launch screen. `UIUserInterfaceStyle` is `Dark` in the App's `Info.plist` from
  PR #107 on: Apple's own switch, covering the launch screen, the shell, the sheets and every
  cover in the app's window. A light theme is a design task of its own (a light palette, a light
  launch screen, new screenshots); the decision is the coordinator's and reverts with that one
  line.
- Superseded by P3-10 (§12 Q7): the app has a light theme. One palette in `TaskLockKit`
  (`Palette.swift`) holds every colour with a dark value (exactly what the screens drew before,
  so dark mode is unchanged) and a light value; the screens name tokens, not literals. The
  `UIUserInterfaceStyle` entry is gone from `Info.plist` (`scripts/info-plist.test.mjs` holds it
  absent); the App applies the Appearance setting (`tl_appearance`: `system`, `light`, `dark`;
  absent or unreadable reads as `system`) to its window, so every sheet, cover and alert follows,
  and a change applies at once. The default is System. Kept dark in every mode: the barcode scanner
  (white over the camera) and the block screen (the shield draws its own themes). New screenshots
  for the light look are a store task of their own.
- Since P3-10b (#113): the launch screen follows the system's Light or Dark Mode, a named colour
  (`#F4F3F0` / `#0A0A0F`) and a centred padlock with light and dark variants in the App's asset
  catalog; iOS draws it before any app code runs, so it cannot follow the setting, only the system
  (the default). The old splash, one dark image with the old name in it, is gone. The widget
  follows the setting: the app mirrors it into the App Group (`WidgetAppearance`,
  `tasklock.appearance`; System is no value, and absent or unreadable reads as System) at launch
  and at every change, a reset included, and reloads the timelines when it changed. The widget
  forces Light or Dark only on the home screen in full colour; on the Lock Screen and in the tinted
  and clear styles the system renders it, as before.
