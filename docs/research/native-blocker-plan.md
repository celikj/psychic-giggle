# Native Blocker tab: plan (P3-04a)

P3-04 moves the last web-driven part of TaskLock to native: the Blocker tab,
and with it every driver of Apple's Screen Time effects (which apps are
shielded, when, for how long). It is the riskiest task of the roadmap (ADR
0001, section 11, first row): today the web layer drives every effect
through the `ScreenTime` plugin, and a plan that is wrong here can lock a
user out of their apps or leave them unblocked. This plan fixes what P3-04b
builds and how each step is checked. It is written from the code, and where
the code and the architecture record disagree, the code wins and the record
is amended here (section 11).

The React code is the spec: [`BlockerView.tsx`](../../src/components/BlockerView.tsx),
[`FocusCard.tsx`](../../src/components/FocusCard.tsx),
[`ScheduledBlocksCard.tsx`](../../src/components/ScheduledBlocksCard.tsx),
the effects of [`App.tsx`](../../src/App.tsx), [`useScreenTime.ts`](../../src/hooks/useScreenTime.ts),
the focus, schedule and Strict Mode actions of [`useStore.ts`](../../src/hooks/useStore.ts),
and the pure modules [`shieldSync.ts`](../../src/lib/shieldSync.ts),
[`focusSessions.ts`](../../src/lib/focusSessions.ts),
[`shieldSnapshot.ts`](../../src/lib/shieldSnapshot.ts) and the lock-state
and pending-date helpers of [`storeLogic.ts`](../../src/lib/storeLogic.ts).
The specs that describe them: the `locking to-dos`, `emergency pass` and
`strict mode` tests of [`e2e/smoke.spec.ts`](../../e2e/smoke.spec.ts), the
focus, schedule and Strict Mode events of [`e2e/telemetry.spec.ts`](../../e2e/telemetry.spec.ts)
and the scripted device of [`e2e/first-session.spec.ts`](../../e2e/first-session.spec.ts).

The pattern is the one of P3-01 to P3-03 ([native-tasks-plan.md](native-tasks-plan.md),
[native-dailies-habits-plan.md](native-dailies-habits-plan.md),
[native-stats-plan.md](native-stats-plan.md)): the pure rules are ported
into `TaskLockKit` and held with XCTest to a fixture the TypeScript writes;
the SwiftUI view and its model live in the kit; the App target hosts them
and keeps the glue that imports a Screen Time framework. What is new here is
that the glue moves too: the bodies of `ScreenTimePlugin`'s shield and
schedule methods become `ShieldCoordinator`, the one driver (ADR 0001,
section 7 and stage 12).

## Contents

1. What P3-04 covers and what it leaves
2. The effects and their drivers today
3. The handover, in commit order
4. The pure decisions and their ports
5. The Blocker screen, for parity
6. Keys and formats
7. The bridge
8. Telemetry
9. What P3-04b builds, in commit order
10. Needs device verification
11. Where the code differs from the record, and the amendments
12. Risks and what bounds them
13. Questions for Ali

## 1. What P3-04 covers and what it leaves

P3-04 is the twelfth stage of ADR 0001 and the last one that moves a
driver. In scope, per the roadmap row:

- **The Blocker tab**, native: the lock status, the emergency pass, the
  Screen Time setup card (access, the app picker, "Lock until tasks done"),
  focus sessions, and Advanced (Strict Mode, scheduled blocks).
- **Focus sessions**: start, cancel, the end with the app open, the
  once-only `focus_ended` report, and the Try Now lock of the first run.
- **Scheduled blocks** and **Strict Mode**: their settings, their events,
  and the DeviceActivity schedules the blocks are registered as.
- **The drivers**, all of them: the shield sync, the switch-off, the
  midnight and timed re-arm schedules, the scheduled blocks' schedules,
  focus start and end, the emergency pass and the re-lock, the
  first-selection auto-enable, and (see section 11) the widget and shield
  snapshots, which the record says moved in P3-02 and did not.
- **The keys** of the record's row: `tl_schedules`, `tl_focus`,
  `tl_focus_telemetry`, `tl_strict`, `tl_screentime_enabled` (and
  `tl_emergency_pass`, whose writer P3-02 already moved; its driver moves
  here). The App Group keys `tasklock.blockingEnabled`,
  `tasklock.pendingLockDates`, `tasklock.pendingTimedLockDates`,
  `tasklock.widgetState` and `tasklock.shieldState`.

Out of scope, left to their tasks:

- **Settings** (P3-06): the shield theme and message (`tl_shield_theme`,
  `tl_shield_message`, the writer of the snapshot's `style` input), the
  block screen preview, the notifications switch, the backup. The native
  driver reads the two shield keys; it never writes them.
- **Reminders** (P3-06): `useNotifications` keeps scheduling the lead
  reminders, the evening nudge and the "emergency pass ended" note; it
  reads `tl_emergency_pass` and the lock state through the store's change
  events, as it does today.
- **The extensions** (`ShieldConfig`, `TaskMonitor`, `TaskLockWidget`):
  no code change. They read the App Group and the named stores, whose keys,
  names and formats stay byte-identical (ADR section 7).
- **The React intro's browser copy and the web Blocker tab** stay for the
  browser build (dev, e2e) until P3-08, as the Tasks, Dailies and Habits
  views do.
- **The review prompt and the dismiss-reason question** stay in the web
  layer (their tasks); they keep *reading* the shield status (section 7).
- **The barcode scanner** (P3-05) and everything P3-02b (#96) owns.

Two pull requests, as every native screen had: **P3-04a** (this one) is the
plan, its pure decisions in TypeScript and the parity fixture; it writes no
Swift and touches no project file. **P3-04b** builds it (section 9).

## 2. The effects and their drivers today

Read from the code on `swiftui-migration` at `66a5b9c`, not from the
record. "Status" is what `ScreenTime.getStatus` reports
(`authorization`, `selectionCount`, `blocking`, `tasksBlocking`,
`scheduleBlocking`, `focusBlocking`), read from `AuthorizationCenter`, the
stored selections and the three named `ManagedSettingsStore`s.

| Effect | Who triggers it today (web) | Plugin method | What native runs | What reads the result |
| --- | --- | --- | --- | --- |
| **Shield sync** (apply and lift the task lock, the block shield, the focus shield; also lifts what a closed app left) | `App.tsx`'s effect, on any change of the lock state, a pass, a session, a block window, the switch, the ready flags or the status → `st.sync(inputs)` (`useScreenTime.ts`): waits for the stored switch, `planShieldSync(desiredShields(inputs), status)`, `setShields(plan)`; `first_shield_applied` when the plan newly shields the main selection | `setShields` | `TaskLockShared.setShield(.tasks/.schedule, …, selection: main)` and `.focus` with the focus selection (`TaskLockShield.swift`): each store set or cleared on its own | iOS shields an app while any store shields it; `getStatus` reads `isShielding` per store |
| **Switch-off** ("Lock until tasks done" off) | `BlockerView`'s toggle → `st.setEnabled(false, 'toggle')`: writes `tl_screentime_enabled`, `blocking_disabled`, then `stopBlocking()` | `stopBlocking` | Clears the tasks and schedule stores; the focus store is left (a session keeps its shield) | as above |
| **First-selection auto-enable** | `useScreenTime.chooseApps`: after `selectApps` returned `count > 0` with no selection before, and the switch off → `setEnabled(true, 'auto')`; the sync effect then applies the lock. The native onboarding asks the same through the bridge's `apps_chosen` | `selectApps`, then the switch write | `ScreenTimeAccess.presentPicker`: Done with a change saves the selection and re-applies it to the tasks and schedule stores **while they shield**; Cancel and a swipe discard | the stored selections; the stores |
| **Authorization and the app picker** | `st.requestPermission(source)` (`BlockerView`, the React intro); `st.chooseApps(type, source)` from the Blocker tab, the Focus card, the Scheduled Blocks card, the React intro. The native onboarding does both itself (`NativeOnboarding.swift`, P2-04b3) | `requestAuthorization`, `selectApps` | `AuthorizationCenter.shared.requestAuthorization(for: .individual)`; the picker is a `FamilyActivityPicker` in our own sheet | the status |
| **Status refresh** | `useScreenTime`: at mount (and once more after 1.5 s if `notDetermined`), at `resume`, after every action | `getStatus` | reads the OS | the UI, the sync, `shouldSyncNativeSchedules` |
| **Midnight re-lock** (all-day locking items) | `App.tsx`'s effect, gated by `shouldSyncNativeSchedules`, on the pending dates, the switch and the status → `st.updateSchedule(dates, timedDates)` | `updateSchedule` | writes App Group `tasklock.pendingLockDates`, `tasklock.pendingTimedLockDates`, `tasklock.blockingEnabled`; registers `tasklock.daily` (00:00–23:59, repeating) when armed (switch on, approved, a selection, dates), else stops it | `DeviceActivityMonitorExtension.intervalDidStart` (`tasklock.daily` → tasks store follows `tasksLockShouldHold`), `intervalDidEnd` (23:59, judged at the coming midnight) |
| **Timed re-locks** (one per distinct start time of timed locking dailies) | the same effect and call | `updateSchedule` | one repeating schedule `tasklock.time.HHMM` per time with dates pending; stops the rest | the monitor's `intervalDidStart` for a time whose dates hold today → tasks store on |
| **Scheduled blocks** (weekly windows) | `App.tsx`'s effect on the stored blocks and the status → `st.updateScheduledBlocks(true, blocks)` | `updateScheduledBlocks` | one repeating schedule `tasklock.sched.<id>.<weekday>` per selected weekday (end at or before start → the next day) | the monitor: `intervalDidStart` → schedule store on (while `tasklock.blockingEnabled`); `intervalDidEnd` → off unless another block is in its window (`scheduledBlockActive`) |
| **Strict Mode** | `BlockerView`'s switch → `store.setStrictEnabled` (writes `tl_strict`, `strict_mode_changed`); `computeStrictState` gates the toggle, deletes and unmarking | none | nothing in Screen Time: a refused toggle never reaches `stopBlocking` | the snapshot carries `strict` for the block screen's copy |
| **Focus start** | `FocusCard`'s preset → `store.startFocus(mins)` (writes `tl_focus`, `tl_focus_telemetry`, `focus_started`) → `st.startFocus(id, endsAt)`; refused → `store.cancelFocus('start_failed')`. The Try Now lock: the onboarding bridge's `start_focus`, with `seedFromMain` | `startFocus` | seeds the focus selection from the main one when asked and empty; refuses with no focus apps; focus store on; a one-shot `tasklock.focus.<id>` schedule (kept only if ≥ 15 min); stops every other focus schedule; `first_shield_applied` (`focus`) when the store was off | the monitor's `intervalDidEnd` for the session: stops it, lifts the focus store unless another session runs (`focusSessionActive`) |
| **Focus end** | (a) ran out with the app open: `App.tsx`'s effect → `st.cancelFocus(id)` and `useStore`'s effect reports `focus_ended` (`completed`) once, by the marker; (b) Cancel: `FocusCard` → `st.cancelFocus`, `store.cancelFocus()` (`focus_ended`, `cancelled`, `elapsed`) | `cancelFocus` | stops every focus schedule, clears the focus store | the UI |
| **Emergency pass** | `BlockerView`'s confirm → `store.startEmergencyPass()` (→ native `Items.apply`, P3-02: `tl_emergency_pass`, `emergency_pass_used`) and `st.startEmergencyPass(15)` | `startEmergencyPass` | clears the tasks and schedule stores at once; a one-shot `tasklock.emergency` schedule (15 min) | the monitor's `intervalDidEnd` (`tasklock.emergency`): tasks store follows `tasksLockShouldHold`, schedule store follows `scheduledBlockActive` |
| **Re-lock** | the pass ends with the app open: `useStore`'s one-second tick flips `emergencyActive`, the sync effect re-runs and applies the shields again; with the app closed: the monitor (above) | `setShields` | as the sync | |
| **Widget snapshot** | `App.tsx`'s effect on `today`, `lockingLeft`, `allLockingDone`, `hasLockingToday` → `st.updateWidgetState(...)` | `updateWidgetState` | `TaskLockWidgetState` into App Group `tasklock.widgetState`; `WidgetCenter.reloadAllTimelines()` | `TaskLockWidget`; the shield, when no snapshot decodes |
| **Shield snapshot** | `useShieldSnapshotSync`: when the content changes (`shieldSnapshotContentKey`) and everything is ready → `updateShieldState({ json })` | `updateShieldState` | stores the JSON as-is if it decodes (`ShieldSnapshot.swift`); reloads the widgets | `ShieldConfigurationProvider` → `ShieldContent.reason/copy`; the widget's next item and "mark done" |
| **Shield content and theme** | the snapshot's `style` (`effectiveShieldStyle` over `tl_shield_theme`, `tl_shield_message`, Premium) and `strict`; Settings edits the two keys | none | `ShieldContent.swift`, `ShieldTheme.swift` and the extension's String Catalog draw the block screen | |
| **Legacy store migration** | none: `ScreenTimePlugin.load()` runs `migrateLegacyShieldIfNeeded` before the web layer touches a shield; the monitor at every callback | (`load`) | hands the pre-P1-06 unnamed store over to the named ones, once | |
| **Reminders** | `App.tsx`'s effect → `notif.resync(dailies, !allLockingDone, passEndsAt)` | (Local Notifications) | none in Screen Time | the OS; **stays web until P3-06** |

Three facts the handover builds on:

1. **Every store has one *sync* and several *direct* writers today**, all
   in the web layer: the sync, the switch-off, a focus start and end, a
   pass. They agree because they read the same inputs; the danger the
   record names appears only when two layers read *different* inputs for
   the same store. So the five effects that write a store move in one
   commit (section 3, step 5).
2. **The scheduled blocks' shield has two writers by design**: the web sync
   sets the schedule store while the app is open (`computeActiveSchedules`),
   and the monitor sets it from the registrations while the app is closed.
   P3-04 keeps both, the native sync in the web sync's place.
3. **The snapshots are still the web's.** `App.tsx` calls
   `st.updateWidgetState` and `useShieldSnapshotSync` unconditionally, and
   no Swift code builds a snapshot (section 11). They move here, first,
   because they are the gentlest way to prove the coordinator's plumbing:
   they write two App Group keys and nothing in Screen Time.

## 3. The handover, in commit order

ADR 0001 decision 6: each effect has exactly one driving layer at a time,
and moves in a commit in which the web effect is taken out. The browser
build keeps its web drivers until P3-08, as it keeps the React screens; on
a device a web effect is taken out by the same guard the freeze effect has
since P3-02 (`if (!ready || itemsWrittenNatively) return;`): a platform
flag, true on iOS, that makes the effect a no-op there. The order below is
`HANDOVER` in [`src/lib/nativeBlockerPlan.ts`](../../src/lib/nativeBlockerPlan.ts),
and `handoverViolations` holds it to its rules (Vitest,
`nativeBlockerPlan.test.ts`): every effect moves once; the writers of a
shield store move together, with the screen; that step is the last one
that moves anything; the preparation steps come first.

Five commits. The first two move nothing; each of the last three is one
handover and could ship alone.

### Step 1: the kit ports and the fixture (no project file)

`ShieldSync.swift`, `BlockerRules.swift`, `BlockerWriters.swift` and
`BlockerBridge.swift` in `TaskLockKit`, with XCTest in the existing test
files, held to `src/lib/__fixtures__/blocker-rules.json` (section 4).
Nothing runs: the kit is linked, the tests run on the simulator, the app
behaves as before. The proof of one driver here is that nothing has
changed: the browser build's specs and the Vitest suites pass as before.

### Step 2: `ShieldCoordinator`, the bodies moved (the short project-file commit)

One new App-target file, `ios/App/App/ShieldCoordinator.swift`, needs one
project-file entry: the short, logged commit AGENTS.md rule 8 allows, taken
alone, adding the file to the existing App group next to
`ScreenTimePlugin.swift`. The bodies of the plugin's `setShields`,
`stopBlocking`, `updateSchedule`, `updateWidgetState`, `startFocus`,
`cancelFocus`, `updateScheduledBlocks`, `startEmergencyPass` (and
`updateShieldState` from `ShieldStateBridge.swift`) move into it **as they
are**, methods of a `@MainActor final class ShieldCoordinator` over
`TaskLockShared`; each plugin method becomes a one-line call to it. The
legacy store migration stays in the plugin's `load()` for now. The web
layer is still the driver: nothing changes for the user, and CI's
`-sdk iphoneos` compile is the check. Kept apart from the switch so the
move can be read as a move: `git diff` shows cut and paste, nothing else.

### Step 3: the snapshots

**Native starts.** `ShieldCoordinator.start()`, called from
`RootViewController.viewDidLoad` next to `drivers.start()` (P3-02), keeps
the widget state and the shield snapshot current: at start, on every
change of a key they read (`tl_tasks`, `tl_dailies`, `tl_habits`,
`tl_focus`, `tl_schedules`, `tl_strict`, `tl_shield_theme`,
`tl_shield_message`), when Premium changes, at every foreground, and at a
day change while open (the agenda starts at today). The rules are the web's:
the widget state from the lock state over the store; the snapshot from
`BlockerRules.snapshot(...)` (a port of `buildShieldSnapshot`) with the
style from `effectiveShieldStyle`, written only when its content changed
(`shieldSnapshotContentKey`), never before the store is read (natively
that is at once, synchronously); each write reloads the timelines.

**The web stops** in the same commit: `App.tsx`'s `updateWidgetState`
effect and `useShieldSnapshotSync` return early on iOS
(`blockerDrivenNatively`, a platform flag beside `itemsWrittenNatively`),
and `updateWidgetState` and `updateShieldState` leave the plugin's
`pluginMethods`, so no page can write either key on a device.

**The test that proves one driver:** the Vitest of the guard (the hooks
call nothing on iOS; the browser build still does), and the XCTest of the
builder against the golden `shield-snapshot.v1.json` and the widget state
against the web's four values; on the device, completing an item on any
tab redraws the widget and changes the block screen's copy.

**In the wrong order.** Native first and the web left running: two writers
of two App Group keys, harmless only because they would write the same
bytes, until a web view reload made the web write an older state. The web
off first: the widget and the block screen go stale until the app is
opened and closed again (nothing would write them). The order avoids both
by switching in one commit; and because the snapshots write nothing in
Screen Time, a mistake here can lock nobody out.

### Step 4: the schedules

**Native starts.** The coordinator, on the same events, registers and
stops the DeviceActivity schedules: `tasklock.daily`, `tasklock.time.*`
and `tasklock.sched.*`, from `pendingLockSchedules` and the stored blocks,
gated by `shouldSyncNativeSchedules` with `storeReady` and `enabledReady`
true (the store is read synchronously) and the authorization read **fresh**
from `AuthorizationCenter`; a `notDetermined` reading at launch is
re-read after 1.5 s and once more at the next foreground, and until then
nothing is registered or stopped, as the web waits today. It writes the
App Group keys `tasklock.pendingLockDates`, `tasklock.pendingTimedLockDates`
and `tasklock.blockingEnabled` exactly as the plugin does now, so the
monitor reads the same data whether the last writer was the old build or
the new.

**The web stops** in the same commit: `App.tsx`'s two schedule effects
return early on iOS; `updateSchedule` and `updateScheduledBlocks` leave the
plugin. `computeActiveSchedules` for the *sync* stays the web's until step
5 (it only feeds the sync).

**The test that proves one driver:** the XCTest of `shouldSyncNativeSchedules`
and the pending dates against the fixture, of the name builders
(`tasklock.time.2100` from "21:00", `tasklock.sched.<id>.<day>`, the
cross-midnight end weekday) and of the App Group writes against the bytes
the plugin writes today (a before-and-after test in the simulator, with
`UserDefaults(suiteName:)` of the test); the Vitest of the guards.

**In the wrong order.** Native first and the web left running: two
registrars of the same activities, which agree until they do not: a
`stopMonitoring` from one while the other's `startMonitoring` is in flight
leaves a midnight unscheduled, and iOS limits the activities an app may
monitor, so a duplicate of every block schedule could fill that budget and
make the next registration fail silently (the P1-10 finding). The web off
first: nothing registers the midnight, so a day with all-day locking items
starts unlocked if the app is not opened that morning. One commit avoids
both, and the monitor's own logic is untouched, so a wrong registration is
seen on the device as "did not re-lock at midnight", never as locked out.

### Step 5: the switch

One commit, the only one that can lock somebody out or leave them
unblocked. In it:

- **The keys' handover** (section 6): on iOS `usePersisted` is read-only
  for `tl_schedules`, `tl_focus`, `tl_focus_telemetry`, `tl_strict` and
  `tl_screentime_enabled` (`blockerWrittenNatively`); the web store's
  actions that remain reachable on a device (the React intro's fallback:
  `startFocus`, `cancelFocus`, `setEnabled` through the onboarding bridge's
  `apps_chosen`) forward to the `Blocker` bridge (section 7) and write
  nothing and send nothing, as `forwardItemAction` does.
- **The native Blocker screen** replaces the web tab (section 5):
  `ShellRules.content(.blocker)` gains a `.blockerScreen` case, `ShellView`
  hosts `BlockerScreen`, `App.tsx` skips `BlockerView` when embedded.
- **The coordinator becomes the driver** of everything that writes a
  store: the shield sync, run on every change of its inputs' keys
  (`tl_tasks`, `tl_dailies`, `tl_focus`, `tl_schedules`, `tl_strict`,
  `tl_emergency_pass`, `tl_screentime_enabled`), at every foreground, at
  a minute tick while a block window, a session or a pass could turn, and
  after each of its own actions; the switch-off; focus start and end
  (from the screen's actions, from the bridge's forwarders, and from the
  clock when a session runs out with the app open); the emergency pass
  (the screen's confirm calls `ItemsBridge.carryOut(.emergencyPass)` for
  the key and the coordinator for the shields); the first-selection rule
  after the picker; the legacy store migration before its first sync.
- **The web stops** in the same commit: `App.tsx`'s sync effect and the
  focus-runout effect return early on iOS; `useStore`'s focus-end report
  effect does nothing on iOS; `useScreenTime`'s `setEnabled`,
  `startFocus`, `cancelFocus`, `startEmergencyPass`, `chooseApps`'s
  auto-enable and `sync` are removed (the hook keeps `status`, `refresh`,
  `requestPermission` and `chooseApps` for the browser build and the
  status reads); `setShields`, `stopBlocking`, `startFocus`,
  `cancelFocus` and `startEmergencyPass` leave the plugin. The onboarding
  bridge's `start_focus`, `end_focus` and `apps_chosen` keep their
  contract; their web handlers become forwarders.
- **The tests that prove one driver:** per key, the three orderings of
  P2-04a2 in `usePersisted.test.ts` and a `createBlockerWriter` test in the
  pattern of `taskWriter.test.ts` (a forwarded request is applied once, in
  order, after the key's in-flight web writes, never written by the web);
  per web action, "sends nothing on iOS" (Vitest); per native action,
  exactly one event with the plan's props (XCTest, `BlockerModelTests`);
  `handoverViolations` says the switch is one step. On the device: the
  whole list of section 10.

**In the wrong order.** Native first, the web still driving: the two
reconcile the same stores from inputs that are a moment apart. The web
layer's status is a React state refreshed after each call; the coordinator
reads the OS. Between the web's `stopBlocking` (the switch turned off) and
the landing of its `tl_screentime_enabled` write, the coordinator could
sync for another reason, read the switch still on and **re-apply the shield
the user just lifted**, then clear it again when the write lands: a
flicker, or worse, the lock the user wanted off. The same gap exists
around the emergency pass (the stores cleared, the key not yet written)
and there the flicker re-locks apps during a pass the user needs open.
The web off first: nothing drives the stores at all until native starts,
so a task completed stays locked, and a focus session started from the new
screen has no native end (the end schedule was the web `FocusCard`'s
call): with the app killed mid-session the focus apps stay shielded until
the next open. One commit avoids all of it, which is why the five store
writers and the screen are one step and the plan's test refuses to split
them.

### Three moments the order has to survive

**A web view reload** (P1-13). After P3-04 nothing on a device depends on
the page for a Screen Time effect: the coordinator lives in
`RootViewController`'s process and observes `PersistedStore` directly. A
reload re-reads the keys read-only, asks `getStatus` again, and redelivers
the onboarding channel's unanswered messages; the forwarders are
idempotent as the handlers were (`start_focus` for a running session
answers `started: true`; a `set_enabled` of the value already stored
writes nothing new). The crash-loop guard and the reload report stay.

**An app relaunch.** `RootViewController.viewDidLoad` runs
`coordinator.start()` before the web boots: the migration, a status read,
the sync (once the authorization is definite), the schedules, the
snapshots, the clock and the foreground observer. A session or a pass that
ran while the app was closed is judged from the stored `endsAt` and
`expiresAt`: a session still running keeps its shield (the monitor's
schedule is still registered); one that ended is cleaned up (`cancelFocus`
stops its leftover schedule and lifts the focus store, as the web's "also
lifts shields left over from while the app was closed"), its end reported
once through the marker.

**The upgrade itself**, a user who updates while a block is on. The
shields, the selections and every registered DeviceActivity schedule are
OS state: they survive the update untouched, and the monitor extension's
code is unchanged, so midnight, a timed daily, a block window, a focus end
and a pass's end keep working between the update and the first launch,
reading the App Group keys the old build wrote. The first launch of the
new build rewrites those keys from the same stored items with the same
formats, so the monitor sees no change. The only new step at that first
launch is the migration, which the plugin ran at `load()` and the
coordinator runs before its first sync; the monitor runs it at its next
callback either way (it is idempotent). A **downgrade** (a TestFlight
build of the older release) brings the web drivers back: they read the
keys native wrote in the formats they always had (section 6) and drive
again. Nothing in P3-04 changes a format, so both directions are safe.
