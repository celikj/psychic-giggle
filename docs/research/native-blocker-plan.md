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
`strict mode` tests of `e2e/smoke.spec.ts`, the
focus, schedule and Strict Mode events of `e2e/telemetry.spec.ts`
and the scripted device of `e2e/first-session.spec.ts` — the e2e tree and the
browser build they drove went with the web layer in P3-08.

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
- **The React intro's browser copy and the web Blocker tab** stayed for the
  browser build (dev, e2e) until P3-08 removed the web layer, as the Tasks,
  Dailies and Habits views did.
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
| **Shield sync** (apply and lift the task lock, the block shield, the focus shield; also lifts what a closed app left) | `App.tsx`'s effect, on any change of the lock state, a pass, a session, a block window, the switch, the ready flags or the status → `st.sync(inputs)` (`useScreenTime.ts`): waits for the stored switch, `planShieldSync(desiredShields(inputs), status)`, `setShields(plan)`; `first_shield_applied` when the plan newly shields the main selection | `setShields` | `TaskLockShared.setShield(.tasks/.schedule, …, selection: main)` and `.focus` with the focus selection (`TaskLockShield.swift`): each store set or cleared on its own | iOS shields an app while any store shields it; `getStatus` reads `isShielding` per store, and since #96 the native first-unlock watch reads the three stores the same way (`TasksEnvironment.swift`) |
| **Switch-off** ("Lock until tasks done" off) | `BlockerView`'s toggle → `st.setEnabled(false, 'toggle')`: writes `tl_screentime_enabled`, `blocking_disabled`, then `stopBlocking()` | `stopBlocking` | Clears the tasks and schedule stores; the focus store is left (a session keeps its shield) | as above |
| **First-selection auto-enable** | `useScreenTime.chooseApps`: after `selectApps` returned `count > 0` with no selection before, and the switch off → `setEnabled(true, 'auto')`; the sync effect then applies the lock. The native onboarding asks the same through the bridge's `apps_chosen` | `selectApps`, then the switch write | `ScreenTimeAccess.presentPicker`: Done with a change saves the selection and re-applies it to the tasks and schedule stores **while they shield**; Cancel and a swipe discard | the stored selections; the stores |
| **Authorization and the app picker** | `st.requestPermission(source)` (`BlockerView`, the React intro); `st.chooseApps(type, source)` from the Blocker tab, the Focus card, the Scheduled Blocks card, the React intro. The native onboarding does both itself (`NativeOnboarding.swift`, P2-04b3) | `requestAuthorization`, `selectApps` | `AuthorizationCenter.shared.requestAuthorization(for: .individual)`; the picker is a `FamilyActivityPicker` in our own sheet | the status |
| **Status refresh** | `useScreenTime`: at mount (and once more after 1.5 s if `notDetermined`), at `resume`, after every action | `getStatus` | reads the OS | the UI, the sync, `shouldSyncNativeSchedules` |
| **Midnight re-lock** (all-day locking items) | `App.tsx`'s effect, gated by `shouldSyncNativeSchedules`, on the pending dates, the switch and the status → `st.updateSchedule(dates, timedDates)` | `updateSchedule` | writes App Group `tasklock.pendingLockDates`, `tasklock.pendingTimedLockDates`, `tasklock.blockingEnabled`; registers `tasklock.daily` (00:00–23:59, repeating) when armed (switch on, approved, a selection, dates), else stops it | `DeviceActivityMonitorExtension.intervalDidStart` (`tasklock.daily` → tasks store follows `tasksLockShouldHold`), `intervalDidEnd` (23:59, judged at the coming midnight) |
| **Timed re-locks** (one per distinct start time of timed locking dailies) | the same effect and call | `updateSchedule` | one repeating schedule `tasklock.time.HHMM` per time with dates pending; stops the rest | the monitor's `intervalDidStart` for a time whose dates hold today → tasks store on |
| **Scheduled blocks** (weekly windows) | `App.tsx`'s effect on the stored blocks and the status → `st.updateScheduledBlocks(true, blocks)` | `updateScheduledBlocks` | one repeating schedule `tasklock.sched.<id>.<weekday>` per selected weekday (end at or before start → the next day) | the monitor: `intervalDidStart` → schedule store on (while `tasklock.blockingEnabled`); `intervalDidEnd` → off unless another block is in its window (`scheduledBlockActive`) |
| **Strict Mode** | `BlockerView`'s switch → `store.setStrictEnabled` (writes `tl_strict`, `strict_mode_changed`); `computeStrictState` gates the toggle, deletes and unmarking | none | nothing in Screen Time: a refused toggle never reaches `stopBlocking` | the snapshot carries `strict` for the block screen's copy |
| **Focus start** | `FocusCard`'s preset → `store.startFocus(mins)` (writes `tl_focus`, `tl_focus_telemetry`, `focus_started`) → `st.startFocus(id, endsAt)`; refused → `store.cancelFocus('start_failed')`. The Try Now lock: the onboarding bridge's `start_focus`, with `seedFromMain` | `startFocus` | seeds the focus selection from the main one when asked and empty; refuses with no focus apps; focus store on; a one-shot `tasklock.focus.<id>` schedule (kept only if ≥ 15 min); stops every other focus schedule; the monitor's `intervalDidStart` for the session sets the focus store again; `first_shield_applied` (`focus`) is sent by the web once its status reads the store on after the start | the monitor: `intervalDidStart` for the session shields the focus selection; `intervalDidEnd` stops it, lifts the focus store unless another session runs (`focusSessionActive`) |
| **Focus end** | (a) ran out with the app open: `App.tsx`'s effect → `st.cancelFocus(id)` and `useStore`'s effect reports `focus_ended` (`completed`) once, by the marker; (b) Cancel: `FocusCard` → `st.cancelFocus`, `store.cancelFocus()` (`focus_ended`, `cancelled`, `elapsed`) | `cancelFocus` | stops every focus schedule, clears the focus store | the UI |
| **Emergency pass** | `BlockerView`'s confirm → `store.startEmergencyPass()` (→ native `Items.apply`, P3-02: `tl_emergency_pass`, `emergency_pass_used`) and `st.startEmergencyPass(15)` | `startEmergencyPass` | clears the tasks and schedule stores at once; a one-shot `tasklock.emergency` schedule (15 min) | the monitor's `intervalDidEnd` (`tasklock.emergency`): tasks store follows `tasksLockShouldHold`, schedule store follows `scheduledBlockActive` |
| **Re-lock** | the pass ends with the app open: `useStore`'s one-second tick flips `emergencyActive`, the sync effect re-runs and applies the shields again; with the app closed: the monitor (above) | `setShields` | as the sync | |
| **Widget snapshot** | `App.tsx`'s effect on `today`, `lockingLeft`, `allLockingDone`, `hasLockingToday` → `st.updateWidgetState(...)` | `updateWidgetState` | `TaskLockWidgetState` into App Group `tasklock.widgetState`; `WidgetCenter.reloadAllTimelines()` | `TaskLockWidget`; the shield, when no snapshot decodes |
| **Shield snapshot** | `useShieldSnapshotSync`: when the content changes (`shieldSnapshotContentKey`) and everything is ready → `updateShieldState({ json })` | `updateShieldState` | stores the JSON as-is if it decodes (`ShieldSnapshot.swift`); reloads the widgets | `ShieldConfigurationProvider` → `ShieldContent.reason/copy`; the widget's next item and "mark done" |
| **Shield content and theme** | the snapshot's `style` (`effectiveShieldStyle` over `tl_shield_theme`, `tl_shield_message`, Premium) and `strict`; Settings edits the two keys | none | `ShieldContent.swift`, `ShieldTheme.swift` and the extension's String Catalog draw the block screen | |
| **Legacy store migration** | none: `ScreenTimePlugin.load()` runs `migrateLegacyShieldIfNeeded` before the web layer touches a shield; the monitor at every callback | (`load`) | hands the pre-P1-06 unnamed store over to the named ones, once | |
| **Reminders** | `App.tsx`'s effect → `notif.resync(dailies, !allLockingDone, passEndsAt)` | (Local Notifications) | none in Screen Time | the OS; native since P3-06 (#102) |

Three facts the handover builds on:

1. **Every store has one *sync* and several *direct* writers.** The web
   layer asks for all of them today, through the plugin: the sync, the
   switch-off, a focus start and end, a pass. Two native paths write a
   store without the web asking, and P3-04 leaves both as they are: the
   monitor extension, when its schedules tick (the focus store at a
   session's start and end; the tasks store at midnight, at a timed start
   and when a pass ends; the schedule store at a block's start and end and
   when a pass ends), and the app picker
   (`ScreenTimeAccess.presentPicker`), which re-applies a changed main
   selection to the tasks and schedule stores while they shield. They
   agree because they read the same inputs: the web's effect and the
   monitor both judge the lock from the stored items (the monitor through
   the App Group keys the web's effect writes). The danger the record
   names appears only when two layers read *different* inputs for the
   same store. So the five effects that write a store move in one commit
   (section 3, step 5).
2. **Two stores have a writer on each side by design**: the schedule store
   is set by the web sync while the app is open (`computeActiveSchedules`)
   and by the monitor from the registrations while the app is closed; the
   focus store by a focus start and, at the session's start, by the
   monitor. P3-04 keeps both pairs, the native sync in the web sync's
   place.
3. **The snapshots are still the web's.** `App.tsx` calls
   `st.updateWidgetState` and `useShieldSnapshotSync` unconditionally, and
   no Swift code builds a snapshot (section 11). They move here, first,
   because they are the gentlest way to prove the coordinator's plumbing:
   they write two App Group keys and nothing in Screen Time.

## 3. The handover, in commit order

ADR 0001 decision 6: each effect has exactly one driving layer at a time,
and moves in a commit in which the web effect is taken out. The browser
build kept its web drivers until P3-08 removed them with the React screens; on
a device a web effect is taken out by the same guard the freeze effect has
since P3-02 (`if (!ready || itemsWrittenNatively) return;`): a platform
flag, true on iOS, that makes the effect a no-op there. The order below is
`HANDOVER` in [`src/lib/nativeBlockerPlan.ts`](../../src/lib/nativeBlockerPlan.ts),
and `handoverViolations` holds it to its rules (Vitest,
`nativeBlockerPlan.test.ts`): every effect moves once; the writers of a
shield store move together, with the screen, and so do the writers of one
key (`keys`) and of the keys the store writers read (`SWITCH_KEYS`: the
first-selection rule writes the switch's key); that step is the last one
that moves anything; the preparation steps come first. The rules read what
each effect declares it writes; a declaration that is false is not seen.

Five commits. The first two move nothing; each of the last three is one
handover and could ship alone.

### Step 1: the kit ports and the fixture (no project file)

`ShieldSync.swift`, `BlockerRules.swift`, `ShieldSnapshotBuilder.swift`,
`BlockerWriters.swift`, `BlockerBridge.swift`, `BlockerModel.swift`,
`BlockerScreen.swift` and `BlockerSupport.swift` in `TaskLockKit`, with
XCTest in the existing test files, held to `src/lib/__fixtures__/blocker-rules.json` (section 4).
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
`ShieldSnapshotBuilder.build(...)` (a port of `buildShieldSnapshot`) with the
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

**Native starts.** The coordinator registers and stops the DeviceActivity
schedules: `tasklock.daily`, `tasklock.time.*` and `tasklock.sched.*`, from
`pendingLockSchedules` and the stored blocks. It runs on the events the
web's two effects run on (`App.tsx`), and on nothing else: at start, once
the store is read (synchronously, so at once); on every change of
`tl_tasks`, `tl_dailies` and of the day (the pending dates and times), of
`tl_schedules` (the blocks), of `tl_screentime_enabled` (the switch) and
of the selection (`ScreenTimeAccess.presentPicker` tells the coordinator
when it saves one, which covers the Blocker tab's pickers and the native
onboarding's); after `requestAuthorization`; and at every foreground. It
reads the authorization **fresh** from `AuthorizationCenter` each time it
runs, so the web's status refresh after each of its actions has no
counterpart. The switch and the selection are not optional triggers: in
this step's build the switch is still the web tab's, and a switch-off must
reach the coordinator through its key, or `tasklock.blockingEnabled` stays
true with the midnight and timed schedules armed, and the monitor re-locks
at the next midnight or timed start with the switch off.

Two families are gated and one is not, as in the web: `tasklock.daily` and
`tasklock.time.*` only under `shouldSyncNativeSchedules`, with `storeReady`
and `enabledReady` true (the store is read synchronously), then armed with
the switch on, an approval, a selection and pending dates;
`tasklock.sched.*` whenever the store is ready, whatever the switch and
the authorization say, as the web registers them (`updateScheduledBlocks`
is passed `enabled: true` and the plugin checks neither), because the
monitor itself holds a block back while `tasklock.blockingEnabled` is
false. A `notDetermined` reading at launch is re-read after 1.5 s and
once more at the next foreground, and, with the switch on, until the
answer is definite nothing of the gated families is registered or
stopped, as the web waits today. A switch-off goes through whatever the
reading is (`shouldSyncNativeSchedules` lets it pass, and the plugin's
own early return is `enabled && notDetermined`); the App Group keys are
written before either gate. (Wording corrected in P3-04b, review
6216022617.)
It writes the App Group keys `tasklock.pendingLockDates`,
`tasklock.pendingTimedLockDates` and `tasklock.blockingEnabled` exactly as
the plugin does now, so the monitor reads the same data whether the last
writer was the old build or the new.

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
  `tl_screentime_enabled` (`blockerDrivenNatively`, the flag of step 3, as
  `itemsWrittenNatively` serves both the freeze guard and the read-only item
  keys); the web store's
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
  a day change while open (the web re-syncs when `today` rolls over), at
  a minute tick while a block window, a session or a pass could turn, and
  after each of its own actions; the switch-off, its key written first
  and the stores cleared after (a kill between the two heals toward off:
  the next sync reads the switch off and lifts what is left; the web
  wrote the key in an effect after `stopBlocking`, the gap described
  below); focus start and end (from the screen's actions, from the
  bridge's forwarders, and from the clock when a session runs out with
  the app open: a runout calls the coordinator's `cancelFocus`, the old
  plugin body, and leaves the stored session as the web's effect left
  it, so that the end report sends `focus_ended` with `completed` once
  through the marker; a cancel stores the session as `completed: true`,
  the field the web hook sets (`useStore.cancelFocus`: no `cancelled`
  field exists, and the port adds none), and sends `cancelled`); the
  emergency pass
  (the screen's confirm calls `ItemsBridge.carryOut(.emergencyPass)` for
  the key and the coordinator for the shields); the first-selection rule
  after the picker; the legacy store migration before its first sync.
- **The web stops** in the same commit: `App.tsx`'s sync effect and the
  focus-runout effect return early on iOS; `useStore`'s focus-end report
  effect does nothing on iOS; on a device `useScreenTime`'s `setEnabled`,
  `startFocus`, `cancelFocus`, `startEmergencyPass`, `chooseApps`'s
  auto-enable and `sync` are gone (the hook keeps them for the browser
  build; on a device it keeps `status`, `refresh`, `requestPermission`
  and a `chooseApps` that opens the picker and refreshes, the
  first-selection rule being the bridge's, section 7); `setShields`,
  `stopBlocking`, `startFocus`,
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
answers `started: true`; an `apps_chosen` that finds nothing to change,
because the switch is on or the selection is not the first, writes
nothing). The crash-loop guard and the reload report stay.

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

## 4. The pure decisions and their ports

The kit never imports Capacitor or a Screen Time framework (its README;
`scripts/check-screentime-entitlements.mjs` fails on it). So the split is:
everything that *decides* is ported into `TaskLockKit` and tested on the
simulator against a fixture the TypeScript writes; everything that *asks
iOS* stays in files that may link FamilyControls, ManagedSettings or
DeviceActivity, thin enough to be read in one sitting and checked on a
device. The TypeScript references and the Swift files P3-04b adds:

| TypeScript (the reference) | Swift, in `TaskLockKit/Sources/TaskLockKit` | What it holds | Held by |
| --- | --- | --- | --- |
| [`shieldSync.ts`](../../src/lib/shieldSync.ts): `desiredShields`, `planShieldSync`, `appliesMainShield`, `shouldSyncNativeSchedules` | `ShieldSync.swift` | **Ported verbatim**, as ADR section 7 asks: the same three questions in the same order, `nil` for "nothing to send" where the web returns `null` | `blocker-rules.json`: every one of the 8 target combinations against each of the 40 statuses the plugin can report (320 plans, with `appliesMainShield` and the `first_shield_applied` context), and all 32 schedule gates |
| [`focusSessions.ts`](../../src/lib/focusSessions.ts): `createFocusSession`, `isFocusActive`, `focusTimeRemaining`, `computeActiveSchedules` | `BlockerRules.swift` | the session, whether it runs, the seconds left, and the blocks in their window (the cross-midnight rule that a block ending at or before its start runs into the next day) | the fixture's 45 block windows (three block sets at fifteen times, across the November change, in its repeated hour too, and either side of the March gap, in a fixed zone) |
| [`storeLogic.ts`](../../src/lib/storeLogic.ts): `computePendingLockDates`, `computePendingTimedLockDates` | `BlockerRules.swift` | the dates and times the midnight and timed schedules are registered for | the fixture's 3 pending-date sets (a Monday noon, New Year, a leap February's end) |
| [`blockerActions.ts`](../../src/lib/blockerActions.ts) (new, this PR) | `BlockerRules.swift` | the scheduled-block reducer with its event, Strict Mode's and the switch's events, the first-selection rule, the picker's events, the focus session's events and the once-only end report, `blockerInputs` (what the sync is planned from), `mainShieldContext`, `pendingLockSchedules`, `activeScheduleIds` | the fixture's `events` (the first-selection rule over both types, counts 0, 1 and 3, with and without a selection and with the switch on and off; the switch by the toggle, by itself and written silently; Strict Mode for a change and for the same value; the picker for each source and type at counts 0, 1 and 5; the marker), its schedule actions, focus events and report decisions, and its 10 driver inputs |
| [`shieldSnapshot.ts`](../../src/lib/shieldSnapshot.ts): `buildShieldSnapshot`, `serializeShieldSnapshot`, `shieldSnapshotContentKey`, `bestCurrentStreak`, `shieldItemsForDate`; [`shieldThemes.ts`](../../src/lib/shieldThemes.ts): `effectiveShieldStyle`, `normalizeShieldMessage` | `ShieldSnapshotBuilder.swift` | the block screen's view of the app, built in Swift for the first time (P3-02 did not get to it, section 11), and the D4 gate on the look | the golden `shield-snapshot.v1.json` must decode to the same value and the builder must produce what the reader decodes identically; P3-04b extends `gen-fixtures.mjs` with the builder's cases before it writes the port |
| [`nativeBlockerPlan.ts`](../../src/lib/nativeBlockerPlan.ts) (new, this PR): `headerLine`, `lockingItemsToday`, `lockingProgress`, `switchLines`, `advancedOpenByDefault`, `authProblemKind` | `BlockerModel.swift` | what the screen derives from the store for display | the fixture's `screen` cases, in `BlockerModelTests` |
| [`screenTimeAuth.ts`](../../src/lib/screenTimeAuth.ts) | `ScreenTimeAuthClassifier.swift` (P2-04b3, exists) | the authorization outcome and its message | `screen-time-auth.json` (exists) |
| [`notificationTimes.ts`](../../src/lib/notificationTimes.ts) | none | native with the reminders (P3-06, #102) | |
| [`firstSession.ts`](../../src/lib/firstSession.ts): `tryNowState`, `firstShieldProps` | `FirstRun.swift` (#96) and `Telemetry.swift` (exist) | the Try Now eligibility and the `first_shield_applied` props | `first-unlock.json` (#96) |
| the writers: `useStore`'s focus and schedule actions, `useScreenTime`'s `setEnabled` | `BlockerWriters.swift` | the one native writers of `tl_schedules` (`updateList`), `tl_focus`, `tl_focus_telemetry`, `tl_strict` and `tl_screentime_enabled` (`update`), in the pattern of `TaskRules.apply(_:to:)`; they return the events, the caller sends them | the old-format fixtures of each key under `Tests/Fixtures/` (all exist), the three orderings |
| [`itemActions.ts`](../../src/lib/itemActions.ts): `startEmergencyPass` | `ItemWriters.swift` (P3-02, exists) | the pass record; P3-04b adds the shield work next to it in the App target, not here | `item-rules.json` (exists) |
| the request shapes of the `Blocker` bridge (section 7) | `BlockerBridge.swift` | everything of the bridge but the Capacitor glue, as `ItemsBridge` is for `Items` | XCTest of the decoder's refusals |
| `HANDOVER`, `handoverViolations` | none | the plan's own check; it stays TypeScript | `nativeBlockerPlan.test.ts` |

**What can never be in the package**, because it imports a Screen Time
framework, and where it lives instead:

| Code | Frameworks | Where | Project file |
| --- | --- | --- | --- |
| `loadSelection`, `saveSelection`, `applyShield`, `setShield`, `clearShield`, `isShielding`, the named stores, `tasksLockShouldHold`, `weeklyWindowContains`, `scheduledBlockActive`, `stopFocusActivities`, `focusSessionActive`, `migrateLegacyShieldIfNeeded` | FamilyControls, ManagedSettings, DeviceActivity | `ios/App/Shared/TaskLockShield.swift`, compiled into the App target and the monitor, as today. **Unchanged.** | none |
| The moved bodies: the sync's `setShields`, the switch-off, `updateSchedule` (the registrations and the App Group writes), `startFocus` (seed, store, schedule), `cancelFocus`, `updateScheduledBlocks`, `startEmergencyPass`, the two snapshot writes; `start()`, the observers and the clock around them | FamilyControls, ManagedSettings, DeviceActivity, WidgetKit | `ios/App/App/ShieldCoordinator.swift`, **new**, App target | **one entry**, in the short commit of step 2 |
| `ScreenTimeAccess` (the status, the picker and its sheet), `FamilyActivityPickerHost`, `PickerSheetDelegate`, `authorizationErrorCode`, `dateFromJS` | FamilyControls, ManagedSettingsUI, UIKit | `ios/App/App/ScreenTimePlugin.swift`, where they are. The coordinator and the native onboarding call them; the Tasks environment already does | none |
| `ScreenTimePlugin` itself: `getStatus`, `requestAuthorization`, `selectApps`, `requestReview`, the `Store`-era bridge methods of `ShieldStateBridge.swift`, `load()` | Capacitor, FamilyControls, StoreKit | unchanged files; the driver methods leave in steps 3 to 5 | none |
| `ShieldConfigurationProvider` | ManagedSettings, ManagedSettingsUI | `ShieldConfig`, unchanged | none |
| `DeviceActivityMonitorExtension` | DeviceActivity, ManagedSettings | `TaskMonitor`, unchanged | none |

**What the fixture holds the port to.** `blocker-rules.json` is the
TypeScript's own answer. Its plans, gates, windows and pending dates are
generated from the modules the web app runs (`shieldSync.ts`,
`focusSessions.ts`, `storeLogic.ts`). Its actions, events and driver
inputs are generated from `blockerActions.ts`, the restatement, whose
equality with the React code was checked by reading, function for
function, in this plan's review: the port is held to the restatement, and
the restatement to that reading.

The coordinator is the one place in the app, besides the onboarding's
picker, the onboarding's finish (`FirstRunFinish.liveStatus`, #96, which
reads the authorization and the selection count itself) and the Tasks
environment's status read (which the first-unlock watch shares), that
touches the Screen Time frameworks for the blocker, and the one driver of
every effect. It
has no logic of its own: every decision is a kit function it calls with
what it reads (the store, the status, the clock), which is what makes the
device checklist finite (section 10): the decisions are tested on the
simulator, and only the calls are checked on the device.

## 5. The Blocker screen, for parity

From top to bottom, as [`BlockerView.tsx`](../../src/components/BlockerView.tsx)
renders it, with `FocusCard.tsx` and `ScheduledBlocksCard.tsx` inside it.
Where this plan and the React code differ, the React code wins unless this
plan names the change.

1. **Header.**
   - The icon: a lock on red while something locks, a padlock open on green
     once everything is done, each with its pulse.
   - The title: "Apps Locked" or "Apps Unlocked" (`apps.locked`,
     `apps.unlocked.2`) by `allLockingDone` of the lock state over
     **today's** items (never the calendar's selected date, which the
     Tasks tab owns).
   - The line under it, the first that applies
     (`headerLine`, Vitest): while locking, "Finish N item(s) to unlock"
     (`pluralMessage('finish.item.to.unlock', lockingLeft)`, so 1 reads
     "Finish 1 item to unlock", the smoke spec's text); else, when the
     next timed locking daily of today has not started, "Apps lock again at
     {time} — {title}" (`formatTime`); else, when today had locking items,
     "Great job, your apps are open"; else "No locking items today…".
   - **Progress toward unlock** while locking: a bar and a percentage
     (`lockingProgress`: done over all gating items today, `Math.round`;
     the gradient orange below 100, green at 100), with "x/y to-dos done
     today" (today's to-dos, locking or not) on the left and "x/y locking"
     on the right.
   - **The emergency pass** while locking: a countdown "Emergency pass
     active — apps lock again in m:ss" while it runs (`emergencySecondsLeft`,
     a one-second clock only while a pass runs); "Emergency pass used today,
     back tomorrow" once used; else the button "Emergency pass (15 min)",
     which asks first (`ConfirmSheet`: "Use your emergency pass?", "Unlocks
     your apps for 15 minutes…", "Unlock"). Unlock: a warning haptic, the
     pass record through `ItemsBridge.carryOut(.emergencyPass)` (once a
     day, `emergency_pass_used` with `strict_mode`), and the coordinator's
     `startEmergencyPass(15)`, armed exactly once, as today.
2. **Locking items today**: one merged list (`lockingItemsToday`): today's
   locking to-dos in stored order, then the locking dailies due today; a
   done one struck through with a green check, an open one with a red
   circle; a daily's time as a small "HH:MM" tag while it is open. The rows
   are not tappable: the Tasks and Dailies tabs complete them.
3. **The App Blocker card** (the native Screen Time part; on a device
   always, since the card's web-only sibling is the browser build's).
   - Title "App Blocker", "Blocks real apps with Apple Screen Time", a
     spinner while busy.
   - **Not approved**: "Allow Screen Time access to block apps…" , the
     warning box when there is something to explain (`authProblemKind`: the
     last tap's own message when it was not granted, else the denied
     message when the status reads denied), the button "Allow Screen Time
     access" or "Try again", and the privacy line with the app's name from
     the single source. Tapping asks through `ScreenTimeAccess`
     (`requestAuthorization`), classifies with `ScreenTimeAuthClassifier`,
     and sends `screen_time_auth_requested` and its outcome with
     `source: blocker`.
   - **Approved**: the picker button: "Choose apps to block" (accent) or
     "N apps/categories selected — Change", through `ScreenTimeAccess.presentPicker`
     with the main selection key; its close sends `screen_time_apps_selected`
     (`source: blocker`, `type: tasks`, `count`) or
     `screen_time_apps_picker_dismissed`; the first selection turns the
     switch on (`firstSelectionEnablesBlocking`, `blocking_enabled` with
     `source: auto`).
   - With a selection: **"Lock until tasks done"**, the switch and its line
     (`switchLines`): "Off", "Selected apps are locked right now" or
     "Unlocked — all tasks done", read from the stored switch and the real
     status (`blocking`). Tapping: refused with an alert while Strict Mode
     is active (`strictState.reason`; the switch dimmed but tappable, as
     the Tasks tab's delete is), else `blocking_enabled`/`blocking_disabled`
     (`source: toggle`), the key, and on off the coordinator's
     `stopBlocking()`.
   - While the switch is on, the pill: red "Locked — finish N item(s)"
     (`pluralMessage('locked.finish.item', lockingLeft)`) when the main
     selection is shielded, else green "Unlocked".
   - Under the card, the instruction line about the lock label
     (`mark.locking.instructions`, split around the word "locking").
4. **Focus session card** (`FocusCard.tsx`): title, "Lock distractions for a
   set time"; "Choose focus apps — Pick" (through the picker with the focus
   selection key, `type: focus`, `source: focus`), shown when approved and
   disabled while a session runs; the error line "Choose your focus apps
   first…" after a refused start; the three presets 25 / 50 / 90 min, each
   `focus_started` (`duration_min`, no `source`), the session written,
   then the coordinator's `startFocus(id, endsAt)`; refused (no focus
   apps): the session is marked completed, `focus_ended` with
   `start_failed` and `elapsed`, the error shown. The presets are disabled
   while a session runs, and on a device until access is approved.
   Running: "mm:ss" counting down every second (`focusTimeRemaining`) and
   **Cancel** (red): the coordinator's `cancelFocus`, the session marked
   completed, `focus_ended` with `cancelled` and `elapsed`. When the
   session runs out by itself, the coordinator's clock ends it and reports
   `completed` once (`shouldReportFocusEnd` over `tl_focus_telemetry`).
5. **Advanced**, a disclosure (a tick haptic on toggle) that is **open by
   default once Strict Mode is on or a block exists**
   (`advancedOpenByDefault`; otherwise closed, so a first-run user sees the
   three things that matter). Inside:
   - **Strict Mode**: its icon (red while active, amber when armed, dim
     when off), the line under the name ("Active — controls locked until
     tasks done", "Armed — activates when locking items are pending",
     "Prevents disabling the blocker or deleting locking…"), the switch.
     Turning on asks first (`ConfirmSheet`: "Enable Strict Mode?" with the
     three bullets and "This resets at midnight", "Enable"); turning off
     while active is refused with the reason. `strict_mode_changed` with
     `enabled` only when the value changes. While active, the red line
     "Blocker controls are locked until all locking…".
   - **Scheduled blocks** (`ScheduledBlocksCard.tsx`): title and line;
     "Uses main app blocker list — Change" (the picker, `type: tasks`,
     `source: scheduled`) when approved; a row per block: its label (or
     "Block"), the blue "Active" tag while in its window
     (`activeScheduleIds`), "09:00 - 17:00 • Mon, Tue, …" or "Every day"
     (`weekdayLabels('short')`, Sunday first), its switch (on/off:
     `scheduled_block_changed` with `enabled`/`disabled` and the count
     after) and delete (`deleted`). **Add Schedule** opens the form: the
     label ("Label (e.g. Work hours)"), start and end (`09:00`, `17:00`),
     the seven day buttons (Mon to Fri selected), Cancel and Save (Save
     disabled with no day). Save: the block with a new id
     (`scheduled_block_changed`, `added`). The editor is **native in
     P3-04**: there is no web editor left to keep, as the plan of P3-02
     kept the starter builder.
6. **What native needs from UIKit that the package cannot hold**, behind
   small protocols the App target implements in `TasksEnvironment.swift`
   (the pattern of `TasksPaywall`, `DailiesScanner`):
   - `BlockerScreenTime`: `status()` (authorization, the selection count,
     the three stores), `requestAccess()`, `chooseApps(type:)`, and the
     forwarders of the screen's own actions to the coordinator
     (`setEnabled`, `startFocus`, `cancelFocus`, `startEmergencyPass`), so
     the model never names a Screen Time type. The implementation is a few
     lines over `ScreenTimeAccess` and `ShieldCoordinator`.
   - `BlockerAlerts`: Strict Mode's refusals and the emergency-pass and
     Strict Mode confirmations, as `ConfirmSheet` is on the web (icon,
     accent, title, body, confirm label). The kit has a view for it; the
     App target presents it, or the view is in the kit like the Tasks
     tab's dialogs (`TasksScreen.swift` has its own alerts).
   - `BlockerHaptics`: `hapticTick` (the disclosure) and `hapticWarning`
     (Unlock) as UIKit impact generators; `UIKitHaptics` gains the second.
   - The picker itself (ManagedSettingsUI) stays `ScreenTimeAccess.presentPicker`
     from the existing file; the model gets its result as a count.
7. **The badge and the tab colour** (`ShellView.swift`) stay the shell's:
   the lock state over the same store, the Blocker tab red while locking
   and green once done. Nothing in the screen depends on the web view.

**Details P3-04b must keep** (each in `BlockerView.tsx`,
`FocusCard.tsx`, `ScheduledBlocksCard.tsx` or the smoke specs):

- `showAdvanced` is screen state, reset per visit as the web's `useState`
  is: it opens by default when Strict Mode or a block is in use, every time.
- The "Active" tag follows `computeActiveSchedules`, so a block that
  crosses midnight reads Active the next morning until its end.
- The presets are disabled until access is approved, and the start error
  is cleared at the next start tap; it hides while a session runs.
- A session's `duration` is the preset; `startedAt` and `endsAt` are
  `Date.toISOString()` strings (ISO 8601 with milliseconds), the format
  `tl_focus` has always had and `focusSessions.test.ts` pins.
- The switch is dimmed but still tappable under Strict Mode, and says why
  (`window.alert` on the web; an alert natively).
- The emergency pass button shows only while something locks; it is one
  per day with no exceptions (`ItemRules.startEmergencyPass`), and the
  countdown flips to the re-lock at `expiresAt` exactly
  (`emergencyActive`: `expiresAt > now`).
- "To-dos done today" counts today's to-dos whatever their locking flag;
  "locking" counts the merged list.
- Every user-facing string goes through `String(localized:)` with the web's
  message key as the catalog key and the web's English verbatim as the
  default, in en, tr, de, es, fr through `scripts/sync-native-strings.mjs`
  (the web messages are the translations, as for P3-02). The app's name
  only from `AppBrand.displayName`.

## 6. Keys and formats

The handover of each key follows P2-04a2 ("If a later task moves one of
these keys to a native writer…") in every detail, as `tl_tasks` (P3-01b)
and the item keys (P3-02) did:

1. **The web setter becomes unreachable.** `usePersisted` is read-only for
   the key on iOS (`{ readOnly: blockerDrivenNatively }`), so no page can
   write it, not even the value it read at startup.
2. **In-flight web writes are waited for.** A forwarded request waits for
   `Store.settled(key)` before native applies it, in one chain per key so
   requests land in the order made (`createBlockerWriter`, the shape of
   `createItemWriter`).
3. **Only then does native write**, from the store under its lock, never
   from a copy: `updateList` for `tl_schedules`, `update` for the others.

The three orderings of the #69 review are tested per key (an echo from an
earlier setter in the same flush; a `Store.set` in the bridge landing after
a native write; a native change event between a web render and its write
effect): `usePersisted.test.ts` and the writer's Vitest.

| Key | Web writers today | From P3-04b | No data loss |
| --- | --- | --- | --- |
| `tl_screentime_enabled` | `useScreenTime.setEnabled`: the Blocker tab's switch (`toggle`), the first selection (`auto`), the onboarding bridge's `apps_chosen` | `BlockerWriters.setEnabled`; the bridge's `apps_chosen` and the React intro forward to it | a boolean, written `true`/`false` as before. The fixture `tl_screentime_enabled.json` loads; absent reads `false`, the web default |
| `tl_strict` | `useStore.setStrictEnabled` (the Blocker tab only) | `BlockerWriters.setStrict` | a boolean; `tl_strict.json` |
| `tl_schedules` | `useStore`'s `addSchedule`, `editSchedule`, `deleteSchedule`, `toggleSchedule` (the Blocker tab only) | `BlockerRules.apply(_:to:)` through `updateList`: a list holding an element this build cannot read is never replaced | `ScheduledBlock` (P2-02a) reads and writes the six fields and keeps unknown ones; `tl_schedules.json` |
| `tl_focus` | `useStore.startFocus`, `cancelFocus`: the Blocker tab, the React intro, the onboarding bridge's `start_focus`/`end_focus` | `BlockerWriters.startFocus` (a new session, the marker) and `cancelFocus` (the stored session marked `completed`, its unknown fields kept); the bridge's and the React intro's calls forward | `FocusSession` keeps unknown fields; `tl_focus.json` and the stored `null` of an empty key (`tl_focus.null.json`), written `null` as the web writes it |
| `tl_focus_telemetry` | `useStore`: `setFocusMarker` at a start, at an early end and at the reported end | with the session, in the same `update` steps | `tl_focus_telemetry.json`, `tl_focus_telemetry.null.json`; a marker of a session this build does not know is kept as stored |
| `tl_emergency_pass` | native since P3-02 (`ItemRules.startEmergencyPass`); the record says P3-04 (section 11) | unchanged; only its *driver* moves (the shield work next to it) | as P3-02 |
| `tl_shield_theme`, `tl_shield_message` | Settings (native since P3-06, #102) | unchanged; read by the snapshot builder | as today |
| App Group `tasklock.blockingEnabled`, `tasklock.pendingLockDates`, `tasklock.pendingTimedLockDates` | the plugin's `updateSchedule` | the coordinator's, the same calls: a boolean, a `[String]`, and `[String: [String]]` as JSON data via `JSONEncoder`, as today | the monitor reads them unchanged; a before-and-after XCTest holds the bytes |
| App Group `tasklock.widgetState`, `tasklock.shieldState` | the plugin, from the web's JSON | the coordinator: the widget state through the existing `saveWidgetState` (same encoder), the shield snapshot built and encoded in Swift | the readers (`ShieldSnapshot.decode`, the widget) decode any key order; the golden fixture must decode to the same value both ways (step 1's test) |

**Nothing is rewritten that an older build could not read.** Every key
keeps its name (D16) and its JSON shape; the native writes produce the text
the web layer produced (`StoredJSON.encode` of the same models, `null` for
an empty value), so a downgrade to the current release finds what it
expects, as the earlier handovers promised.

**Two flags and a corrupt value.** `tl_strict` and `tl_screentime_enabled`
are app state with nothing of the user's in them. A stored value that does
not read as a boolean is replaced by the write (`replacingUnreadable`, as
#96 does for `tl_onboarded` and the flags, on Ali's decision there):
refusing would leave Strict Mode's switch dead. The lists and the session
are never replaced unreadable, as before.

**Clear data and a backup restore** stay what they are since P3-02: key
level, through the `Store` plugin, followed by a reload or a relaunch; the
coordinator re-reads on the change event, and the first sync after a Clear
data lifts every shield, as the web's did with the switch gone. A restore
writes only the three item lists, so a session or a pass survives it.

## 7. The bridge

While Settings and the reminders were web (until P3-06) and the review
prompt and the dismiss-reason question stayed web (until P3-08 removed
them with the web layer), the two layers talked over the existing plugins;
nothing new was needed of the `Shell` relay.

**What the web layer still needs on a device.**

- **The status.** `ScreenTime.getStatus` stays, with its payload, read by
  the review prompt (`shieldOn`), the web first-run completion's
  `onboarding_completed` props (the browser build's, and the React intro's
  fallback on iOS; the native onboarding's completion reads them natively
  since #96), and `tryNowState`. Read-only; no change.
- **The keys, read-only.** `usePersisted` keeps serving `tl_focus`,
  `tl_schedules`, `tl_strict`, `tl_screentime_enabled` and
  `tl_emergency_pass` as values with no setter: the reminders resync
  (`store.emergencyPassExpiresAt`, `!store.allLockingDone`), the review
  prompt, and the onboarding bridge's `tryNowState` and `focusEndsAt`
  read them, and native writes reach them through the `Store` change
  events, as since P2-02b.
- **The `Blocker` bridge** (`BlockerPlugin`, App target; in
  `TasksPlugin.swift`'s file beside `ItemsPlugin`, so no project-file
  entry), one method `apply({ kind, … })`, for the two web callers a
  device still has:
  - the onboarding bridge's handlers of `start_focus`, `end_focus` and
    `apps_chosen` (`App.tsx`'s `useOnboardingBridge` deps), which keep
    their contract with the native onboarding (#96 changed `finish`, not
    these) and become forwarders: `start_focus` →
    `apply({ kind: 'start_focus', minutes, tryNow: true })` → `{ started }`;
    `end_focus` → `apply({ kind: 'cancel_focus', reason: 'cancelled' })`;
    `apps_chosen` → `apply({ kind: 'apps_chosen', count, hadSelection })`:
    the bridge reads the switch from the store under its lock and applies
    `firstSelectionEnablesBlocking` itself, so the web handler passes the
    two values the native onboarding sent and decides nothing (it read the
    switch from its mirror before). The reply the native
    onboarding waits for (`started`) comes from native's own result.
  - the React intro's fallback on iOS (the browser build's intro, run
    when the native onboarding cannot present): its Try Now start and end
    and its first selection call the same three requests through
    `src/lib/blockerWriter.ts` (`forwardBlocker`), as `taskWriter.ts` and
    `itemWriter.ts` do; its `requestAuthorization` and `selectApps` keep
    calling the plugin, which stays.
  - `apply` is `BlockerBridge` in the kit (the decoder, the one writer,
    the events) behind the Capacitor glue, as `Items.apply` is
    `ItemsBridge`. It rejects with nothing written on an unknown kind or
    an unreadable value (`INVALID_REQUEST`, `BLOCKER_UNREADABLE`), and the
    web drops the call, as it does for items.
- **`tl_first_shield`.** The coordinator sends `first_shield_applied`
  through `Telemetry` (section 8) and asks the web layer to record the
  RevenueCat milestone, since `src/lib/revenueAttributes.ts` stays the one
  writer of `tl_rc_attributes` and of its PostHog mirror (as #96 keeps it
  for the onboarding milestones). The first context native applied is
  kept, one value per install, where the web layer can take it: the
  `Blocker` plugin's `takeFirstShield()` answers `{ context }` or
  nothing, and the web layer calls it when it is ready, after a reload,
  and on the plugin's `firstShield` event. Taking clears the kept
  context, so a value is handed over once: a Clear data removes only the
  `tl_` keys, and a context kept past it would be taken by the new
  once-set and recorded as the new install's first shield. The event is
  only the nudge:
  Capacitor delivers an event to the listeners registered at that moment,
  and the coordinator's first sync at a launch runs before the web boots,
  so an event alone could drop the milestone. The web layer answers with
  `revenueAttributes.setOnce({ tl_first_shield: context })`; first value
  wins, so taking it again is harmless. The value lives in the app's own
  defaults, which no extension reads: the App Group is not touched.
- **Nothing else.** The Strict Mode switch, the schedule editor and the
  app picker are native from P3-04b, so the web has no setter left to
  reach: `BlockerView.tsx`, `FocusCard.tsx` and `ScheduledBlocksCard.tsx`
  were the browser build's until P3-08 removed them, rendered only when not embedded.

**What the native screen needs from the web: nothing.** The
authorization and the picker are `ScreenTimeAccess`; the confirmations and
refusals are native alerts; the tab is opaque, so `ShellRules.content`
shows the web view in its place while the web layer has a sheet up
(`webFront`: the crash screen, the dismiss-reason question), as for the
Tasks, Dailies and Habits tabs. The Blocker tab opens no paywall and asks
for no scanner.

**What leaves the `ScreenTime` plugin on a device**, per step (section 3):
`updateWidgetState`, `updateShieldState` (step 3); `updateSchedule`,
`updateScheduledBlocks` (step 4); `setShields`, `stopBlocking`,
`startFocus`, `cancelFocus`, `startEmergencyPass` (step 5). Removing a
method from `pluginMethods` makes Capacitor reject a call to it as
`UNIMPLEMENTED`, so a stale page cannot drive anything. What stays:
`isSupported`, `getStatus`, `requestAuthorization`, `selectApps`,
`requestReview`, `getBlockedAttempts`, `takePendingCompletions`, the
`widgetCompletion` event. The TypeScript interface
(`src/native/screenTime.ts`) kept every method for the browser build, until P3-08 removed both;
its e2e mock; the methods that left the device plugin are marked there as
web-only.

## 8. Telemetry

The same events, names and properties, through `Telemetry` in the package.
On a device native sends them from the model's actions and the
coordinator's effects, never from a view body; the web layer's hooks send
nothing for a forwarded action, as since P3-01b and P3-02. The rules of
`docs/telemetry.md` hold: no title, no label, no app name, no identifier.

| Event | Props | Owner on a device, before | After | Proof it is sent once |
| --- | --- | --- | --- | --- |
| `screen_time_auth_requested` | `source` | web (`useScreenTime.requestPermission`; the native onboarding sends its own) | `BlockerModel` (source `blocker`); the React intro fallback kept the plugin call and its event | the web hook's `requestPermission` was the browser build's after step 5; the model sends in its action, tested. The browser build went with P3-08 |
| `screen_time_auth_granted` / `_denied` / `_failed` | `source`, `code` | web, from `classifyAuthResult` | `BlockerModel`, from `ScreenTimeAuthClassifier` (P2-04b3) | as above; the classifier is held to `screen-time-auth.json` |
| `screen_time_apps_selected` / `_apps_picker_dismissed` | `source`, `type`, `count` | web (`chooseApps`) | `BlockerModel` for `blocker`, `focus` and `scheduled`; the React intro's fallback keeps `onboarding` | `appsPickerEvent` in the fixture; one event per picker close |
| `blocking_enabled` / `blocking_disabled` | `source` (`toggle`, `auto`) | web (`setEnabled`) | `BlockerWriters.setEnabled` returns it; the bridge's `apps_chosen` forwarder reaches the same writer | `blockingSwitchEvent` in the fixture; the forwarder sends nothing |
| `first_shield_applied` | `context`, `try_now`, `user_set` | web (`trackFirstShield`, once per install through `trackOnce`) | the coordinator, after a plan that newly shields the main selection (`mainShieldContext`) and after a focus start that did; `trackOnce` over the shared `tl_telemetry_once` | `mainShieldContext` in the fixture; the once-set is shared, so a milestone a React screen sent is not sent again |
| `focus_started` | `duration_min`, `source` (`try_now`) | web (`useStore.startFocus`) | `BlockerWriters.startFocus` | `focusStartedEvent` in the fixture |
| `focus_ended` | `reason`, `duration_min`, `elapsed` | web (`cancelFocus`, the end-report effect) | `BlockerWriters.cancelFocus` (early ends) and the coordinator's end report (completed, once by the marker) | the fixture's early ends, the completed event and the report decisions |
| `scheduled_block_changed` | `action`, `blocks` | web (`trackScheduleChange`) | `BlockerRules.apply(_:to:)` returns it | the fixture's schedule actions |
| `strict_mode_changed` | `enabled` | web (`setStrictEnabled`) | `BlockerWriters.setStrict` | `strictModeEvent`; the web hook's was the browser build's, which went with P3-08 |
| `emergency_pass_used` | `strict_mode` | native since P3-02 (`ItemsBridge`) | unchanged; the screen calls the same `carryOut` | as P3-02 |
| `onboarding_completed` | `screen_time`, `apps_selected`, `blocking_on`, … | web (`completeFirstRun`, reading the status and the switch) | #96 makes it native, reading the status natively and the switch from the store | as #96; P3-04 changes no prop |
| `review_prompt_requested` | `trigger` | web, from `shieldOn` over `st.status` | unchanged: the status read stays | n/a |
| `widget_mark_done` | `item_type`, `outcome` | native since P3-02 | unchanged | as P3-02 |

No event is renamed and no property changes. The shield's own copy and the
block screen's counter (`recordBlockedAttempt`) are the extensions' and
are untouched.

## 9. What P3-04b builds, in commit order

P3-04b is one pull request into `swiftui-migration`, based on this plan
merged and on #96 (P3-02b) merged: both change `NativeOnboarding.swift`,
`ScreenTimePlugin.swift`, `App.tsx` and `onboardingBridge.ts`, and the
roadmap serialises them (#96 first). Five commits, each buildable and
green on its own, in the order of section 3. Steps 3 and 4 ship as one
TestFlight build for Ali's checklist, step 5 as the next.

**When the code is not as this plan expects, the code wins.** The builder
stops at that point, records the difference in the pull request (under
"Findings not fixed", and in the commit that follows it) and amends the
plan in the same pull request, as the Dailies plan's "As built" section
does. It does not decide alone a question this plan answers differently.

**Commit 1, the kit** (no project file):
- `ShieldSync.swift`, `BlockerRules.swift`, `ShieldSnapshotBuilder.swift`,
  `BlockerWriters.swift`, `BlockerBridge.swift`, `BlockerModel.swift`,
  `BlockerScreen.swift` and `BlockerSupport.swift` (the protocols of
  section 5.6), all in `ios/App/TaskLockKit/Sources/TaskLockKit/`;
- the snapshot builder's cases added to `scripts/gen-fixtures.mjs`
  (regenerating leaves every other fixture as committed), and
  `BlockerModel`'s screen cases are already in `blocker-rules.json`;
- the XCTest, appended to existing files: `ShieldSyncTests` and
  `BlockerRulesTests` (the fixture, in `TaskRulesTests.swift` or
  `TaskLockKitTests.swift`), `BlockerWriterTests` (the per-key fixtures,
  the unknown fields kept, `null` written as `null`; in
  `TaskWriterTests.swift` beside `FirstRunFlagsTests`),
  `BlockerModelTests` (in `TasksModelTests.swift`), and the snapshot
  builder against `shield-snapshot.v1.json` (in `ShieldSnapshotTests.swift`).
- The model's strings are catalog keys; `scripts/sync-native-strings.mjs`
  gets the new files in `SOURCES` with a `blocker.json` of `{ "web": … }`
  references, and the catalog gains them in en, tr, de, es, fr.

**Commit 2, `ShieldCoordinator.swift`** (the short project-file commit,
logged in the PR and the roadmap's `pbxproj` column): the bodies moved as
they are, the plugin methods calling them, `check:entitlements` green (the
App target carries Family Controls), the `-sdk iphoneos` compile green.

**Commit 3, the snapshots**: `start()` with the snapshot observers, the
clock and the foreground; `RootViewController` calls it; the platform flag
`blockerDrivenNatively` in `src/lib/blockerWriter.ts` (new, the flag alone
until commit 5 adds the forwarders); `App.tsx`'s two effects and
`useShieldSnapshotSync` guarded by it; the two plugin methods removed and
marked web-only in `src/native/screenTime.ts`; the Vitest of the guards.

**Commit 4, the schedules**: the registrations and the App Group writes in
the coordinator, on the triggers and with the gating of section 3 (the
switch key and a selection close are triggers; only the midnight and
timed families are gated); `ScreenTimeAccess.presentPicker` (for the web's
`selectApps` and the onboarding's `chooseApps` alike) and the plugin's
`requestAuthorization` tell the coordinator; `App.tsx`'s two effects
guarded; two plugin methods removed;
the Vitest of the guards; the XCTest of a switch-off reaching the
coordinator (`tasklock.blockingEnabled` false, the midnight and timed
families stopped, the blocks' registrations kept), of the name builders
and of the App Group bytes.

**Commit 5, the switch**:
- the shell: `ShellRules.content` has a `.blockerScreen` case (XCTest in
  `TasksModelTests.swift`, where the shell rules are),
  `ShellView` hosts `BlockerScreen`, `App.tsx` skips `BlockerView` when
  embedded;
- the keys: the forwarders in `src/lib/blockerWriter.ts`
  (`createBlockerWriter`, `forwardBlocker`); `usePersisted` read-only for
  the five keys on iOS; the three orderings
  per key in `usePersisted.test.ts`; `createBlockerWriter`'s tests;
- the bridge: `BlockerPlugin` in `TasksPlugin.swift`, registered in
  `MainViewController.capacitorDidLoad()`; `takeFirstShield()`, the
  `firstShield` event and the web layer's take (section 7); `App.tsx`'s
  `useOnboardingBridge` deps and the React
  intro's Try Now forward;
- the coordinator drives (section 3, step 5): the sync, the switch-off,
  focus start and end, the pass, the first-selection rule, the migration
  at start, `.tasklockShieldsChanged` after every shield change it makes
  (the notification #96's first-unlock watch steps on);
- the web stops: the guards on the sync and focus-runout effects and on
  the focus-end report; the five plugin methods removed; `useScreenTime`
  loses the actions a device no longer needs; `useStore`'s focus and
  schedule actions forward or become the browser build's;
- `TasksEnvironment.swift`: the `BlockerScreenTime`, `BlockerAlerts` and
  `BlockerHaptics` implementations; `UIKitHaptics.warning`.

**What P3-04b must not touch**: the bundle IDs, the App Group, every
`.entitlements` file, the signing settings and team IDs, the three
extension points and their targets (`ShieldConfig`, `TaskMonitor`,
`TaskLockWidget`), `TaskLockShield.swift` and `ShieldSnapshot.swift`'s
formats, `ShieldContent.swift`, the workflows named in AGENTS.md rule 2,
`scripts/asc-*.rb`, the RevenueCat IDs and keys. No new target, no
entitlement, no `NSExtension*` key. The one project-file edit is the
coordinator's entry. Nothing in the extension targets changes, so nothing
new needs the device's extension signing.

**After P3-04b**, what the record's exit criteria still waited for: the
notifications (P3-06), Settings and backup (P3-06), the barcode (P3-05),
and the removal of the web layer (P3-08, done). Every *Screen Time* effect will
have its native driver from step 5 on.

## 10. Needs device verification

Screen Time code can only be compile-checked in CI; everything below is
Ali's checklist, on a TestFlight build of steps 3 and 4 and one of step 5.
The record asks for lock and unlock, focus inside a block, the emergency
pass, midnight, and force-quit during each; this is that list, complete.
`ios/App/Shared/TaskLockShared.swift` gained two pure functions
(`saveScheduleInputs`, `blockEndWeekday`; no reader changed) and is
compiled into the three extensions, so the extension binaries change with
these builds: the TestFlight builds must run the shield, the monitor and
the widget on a device, not only the app.

**Setup and the basics** (step 5):
- **Lock and unlock.** With access approved and apps chosen, add a locking
  to-do: the chosen app is shielded (the block screen appears) at once,
  from any tab; complete it: the app opens at once. A failure looks like
  the block screen staying after the last item, or never appearing: the
  sync is not running, or runs on stale inputs. A lift that is due at
  launch: every locking item done from the lock-screen widget just before
  the app is opened, and the chosen app opens at that launch without the
  app being backgrounded first (the coordinator reads the shields again
  1.5 s after a `notDetermined` reading).
- **The switch.** With a task lock, a block and a session on, turn "Lock
  until tasks done" off: the first two lift at once and the session keeps
  its shield; turn it on again: they come back. Force-quit right after a
  switch-off and reopen: still off, nothing shielded but a session. A
  failure: a lock that survives the switch-off, or one that comes back
  after it.
- **The app picker's first selection.** A fresh install, no apps chosen,
  the switch off: choose apps on the Blocker tab, tap Done: the switch is
  on by itself and the apps are locked (a locking item pending). Cancel
  and a swipe down: nothing saved, nothing locked. Change the selection
  while a lock is on: the new list is what is shielded, at once. A failure:
  the switch stays off, or the old list stays shielded.
- **Authorization.** "Allow Screen Time access": the prompt, granted, the
  card moves to the picker; Don't Allow: the denial message and "Try
  again"; a device without a passcode: its message. Reopen the app after
  allowing in iOS Settings: the card is right without a relaunch.
- **The web view reload.** Complete a locking item and reload the page
  (the crash screen's button): the shield follows the item, not the
  reload; nothing flickers; the Blocker tab shows the same status as
  before. A failure: a shield lifted or re-applied around the reload.
- **Strict Mode refusing.** Strict Mode on, a locking item pending: the
  switch is dimmed, tapping it says "Strict Mode is active…", and the
  switch does not move; the pass still works once; after the last item the
  controls return ("Armed — activates when locking items are pending").
  A failure: the switch moves, or Strict Mode stays active with nothing
  pending.
- **The emergency pass.** With a lock on, Unlock: the apps open at once,
  the countdown runs; after 15 minutes the apps lock again (with the app
  open: at the second, from the coordinator's own one-shot timer, the
  monitor's callback as the second line; with the app force-quit right
  after: the monitor re-locks at the end, and the "pass ended" note
  arrives); a second pass
  the same day is refused; the next day it is offered again. A failure:
  the apps stay open after the pass, or never open during it.

**Time** (steps 4 and 5):
- **A timed schedule.** A locking daily at a time a few minutes ahead,
  with the app closed: at that time the apps lock; check off the daily
  with the app reopened: they open. A failure: the lock comes only when
  the app is opened, or never.
- **Midnight.** A locking to-do dated tomorrow, the app closed at 23:59:
  after midnight the apps lock for the new day (iOS delivers the callback
  at the first use of the device); today's lock ends at 23:59, not the
  next morning. A failure: the next day starts unlocked, or yesterday's
  lock carries into the morning (the P1-06 finding).
- **The switch in the step-4 build**, where it is still the web tab's:
  switch it off and leave the app closed past a timed start or midnight:
  nothing re-locks (the coordinator wrote `tasklock.blockingEnabled` false
  and disarmed the midnight and timed schedules through the switch's key);
  a first selection, then the app closed: the schedules are armed without
  a reopen. A failure: apps locked with the switch off. A scheduled block
  is still registered with the switch off, as today: it does not shield,
  because the monitor holds it back.
- **Midnight with the app open:** the lock for the new day comes on by
  itself at 00:00 while the app is open on any tab, with all-day locking
  items dated the new day; yesterday's ends. A failure: the first screen
  of the day shows yesterday's state until the next foreground.
- **A scheduled block.** A block over the next minutes, weekdays as
  today: the apps lock at its start with the app closed, open at its end
  while no task is pending; inside the window the row reads "Active"; a
  block crossing midnight (22:00–06:00) locks from 22:00 and opens at
  06:00; disable it: its schedule goes; delete it: the same. A failure:
  the window ignored, or a block disabled on the native screen still
  locking (the old registration left behind).
- **After a relaunch.** Force-quit during each: a focus session (the apps
  open at its end), a pass (re-locked at its end), a block (opens at its
  end), a lock (still locked at the next open, with the right items).
  Reopen after each: the coordinator judges the stored session and pass
  correctly (a session that ended while closed is gone, not counting).

**Focus** (step 5):
- **Focus inside a block.** A scheduled block on, tasks pending, start a
  focus session: nothing changes for the apps; cancel it: still locked by
  the block and the tasks; finish the tasks inside the block: still
  locked; let the block end: open. Start a session with no focus apps
  chosen: the error line, no timer running, `focus_ended` with
  `start_failed`. Choose focus apps: the picker with the focus list.
- **The Try Now lock.** A fresh install with a first item and no focus
  apps: Try Now starts with the task-lock apps (`seedFromMain`), the
  countdown runs on the onboarding, the apps are locked; the session ends
  with the app closed at its time.
- **A session running out with the app open:** the apps open at 00:00 of
  the countdown and `focus_ended` (`completed`) is in the debug view at
  that second, both from the coordinator's own one-shot timer (the
  monitor's callback is the second line), not two, also when a new session
  is started right after the runout; the Blocker tab shows the presets
  again.

**The widgets and the shield** (step 3):
- **The widget** after the upgrade, before opening the app: it shows
  yesterday's state (nothing rewrote the snapshot yet, correctly); after
  the first open: today's. Completing an item on any tab: the widget
  redraws; renaming a routine that has not started: it redraws.
- **The shield's own screen**: the reason is right in each case (tasks
  with the count and the next item, focus with the time left, a block
  with its end), the streak when there is one, the rotating line, and the
  Premium theme and message for a subscriber, the default for a free user
  (a lapse shows the default). In every language (de, es, fr, tr, en):
  no truncation, no missing string, the placeholders filled.
- **The block count**: a block screen shows, and the weekly report counts
  it about once (P1-04's approximation).

**The upgrade with a block on:**
- Update from the current release while a task lock, a block and a focus
  session are all on: after the update, before opening the app, each ends
  at its time (the monitor); at the first open, the Blocker tab shows
  them right, and nothing lifts or re-applies a shield visibly (watch the
  block screen on a blocked app during the first launch).
- Update during an emergency pass: the re-lock comes at the pass's end.
- **A downgrade** (an older TestFlight build): the web drivers take over
  from the keys native wrote: the lock state, the session and the blocks
  are right, nothing is lost.

**Telemetry** (the debug view): each event of section 8 once per action,
with its props, and no `focus_ended` twice for one session.

## 11. Where the code differs from the record, and the amendments

The code wins for what happens today. This PR amends
[`docs/adr/0001-swiftui-migration.md`](../adr/0001-swiftui-migration.md)
where the record said otherwise, each amendment marked "amended by P3-04a
(#97)":

1. **The snapshot drivers did not move in P3-02.** The record's key table
   (the App Group row) and stage 10 say `ShieldCoordinator` writes the
   widget and shield snapshots from P3-02 on. In the code, `App.tsx` still
   calls `st.updateWidgetState` and `useShieldSnapshotSync`
   unconditionally, `updateWidgetState` and `updateShieldState`
   are still plugin methods, and no Swift builds a snapshot; P3-02's own
   plan says so under "As built" ("The snapshot drivers stay the web's").
   **P3-04 takes them** (section 3, step 3), which is also what makes the
   shield snapshot able to react to `tl_focus`, `tl_schedules` and
   `tl_strict` without the web. Amended: the key table's App Group row,
   stage 10 and stage 12.
2. **`tl_emergency_pass`'s writer moved in P3-02**, not P3-04 as the key
   table's row says. Only its *driver* is left (the native re-lock is
   still armed by the web Blocker tab's `st.startEmergencyPass`, right
   after `Items.apply` writes the key). Amended: the row.
3. **The plugin's methods do not all keep their names.** Section 7 and the
   risk table say the plugin's methods keep names and payloads and that
   P3-04 moves the bodies with no other behaviour change. A method that is
   still registered is an effect the web can still drive, so decision 6
   needs the driver methods to leave the device plugin as each effect
   moves (section 7); the browser build's TypeScript interface keeps them
   for its mock. Amended: section 7's third bullet and the risk row.
4. **"The web effects in `App.tsx` are deleted in the same PR."** As
   P3-01b amended the Tasks plan's step 5, the web layer stayed for the
   browser build (dev, e2e) until P3-08; the effects were *taken out on a
   device* in the same commit, by the platform guard, and deleted with the
   web layer (P3-08). Amended: section 7 and stage 12.
5. **`tl_screentime_enabled` is web-written until P3-04.** The key table's
   S2 column says the native onboarding sets it; it asks the web layer to
   (`apps_chosen`, P2-04b2's one-writer rule), and the web's
   `useScreenTime.setEnabled` writes it. Amended: the row's wording.
6. **The web layer keeps reading `tl_tasks` after P3-04.** The Tasks plan
   (section 2) says the web reads it "until P3-04, because the shield
   sync, the scheduled-lock dates, the widget and shield snapshots,
   notifications and the weekly stats need it". After P3-04 the drivers
   no longer do, but the reminders (P3-06, #102) and the review prompt still
   do. A note is added to that plan; the record itself is not wrong here.
7. **The roadmap row said `pbxproj: yes` for P3-04.** It is one entry, in
   P3-04b (section 9); P3-04a touches no project file. The row is split.

**Amended by the review of this plan** (#97, review 6215752206). Step 4's
triggers and gating are the web's (section 3): the switch key and a
selection close are triggers, and only the midnight and timed families
are gated. The fixture holds the first-selection rule and the switch,
Strict Mode and picker events (section 4), and its block windows cross
both clock changes. `handoverViolations` reads the keys each effect
writes (section 3). Section 2's two facts name the monitor and the app
picker as writers of the stores. The runout of a session, the order of a
switch-off, the day change and `takeFirstShield` are written where
P3-04b builds them (sections 3, 7, 9 and 10).

**As built in P3-04b.** Each commit notes here what the code decided
where this plan left a choice or expected otherwise.

- *Commit 1, the kit.* Three differences. (1) There is no `BlockerAlerts`
  protocol: section 5.6 allowed either, and Strict Mode's refusals and the
  two confirmations are `BlockerScreen`'s own alert and dialogs, as
  `TasksScreen`'s are. (2) `BlockerModel.confirmEmergencyPass` calls the
  coordinator's `startEmergencyPass` only when the pass record was written
  now, where `BlockerView`'s Unlock calls `st.startEmergencyPass`
  unconditionally. On the web that second call is unreachable (the button
  hides once the pass is used), and a native path that lifted shields with
  nothing recorded would let the pass be used again and again, the reason
  `ItemRules.startEmergencyPass` refuses a second one (#93). (3) The
  model's fixture cases are held through `BlockerScreenRules`, the model's
  pure half (`BlockerModelTests`, at the end of `TasksModelTests.swift`);
  the snapshot builder's tests are a second class behind
  `ShieldSnapshotTests.swift`'s existing one.
- *Commit 4, the schedules.* Three differences. (1) The plugin's three App
  Group writes are one call, `TaskLockShared.saveScheduleInputs(dates:
  timedDates: enabled: store:)`, with a `store` parameter the test fills:
  the before-and-after XCTest needs the coordinator's write in a callable
  form, and the App target has no test target. The bytes are the plugin's,
  statement for statement. (2) The cross-midnight end weekday left
  `updateScheduledBlocks`' body for `TaskLockShared.blockEndWeekday`, for
  the same reason. (3) The native onboarding's own access request
  (`NativeOnboardingModel.requestAccess`) tells the coordinator too, where
  step 4 names the plugin's only: before, the web layer's status refresh at
  its mount ran the schedule effect after it, and from this commit that
  refresh runs nothing on a device.
- *Commit 5, the switch.* Seven differences. (1) `forwardBlocker` answers a
  promise with what native did (`{ started }`, `{}`, or nothing when the
  request was dropped), where `forwardTaskAction` and `forwardItemAction`
  answer a boolean at once: the native onboarding waits for `started`, which
  is native's own answer to the start. The writer, the wait for the key's
  web writes and the order are the item writer's. (2) The React intro's
  Try Now calls `forwardBlocker` itself on iOS, not `store.startFocus`:
  `useStore`'s focus actions forward too, but return no answer, and the
  intro needs `started`. (3) `useScreenTime`'s `setEnabled`, `startFocus`,
  `cancelFocus`, `startEmergencyPass` and `sync` stay in the hook's answer
  and do nothing on a device, where the plan says they are gone from it: the
  web components that take the hook as a prop keep one type. (4) The kept
  context of the first shield is dropped at `start()` when the shared
  once-set no longer names `first_shield_applied`: the `tl_` keys were
  cleared, and a context kept from before is not the new install's first
  shield, the gap section 7 closes by taking once. (5) `start()` runs in
  `RootViewController.viewDidLoad` right after the web controller's
  `loadViewIfNeeded`, which only begins loading the page: the
  coordinator's first sync still runs before the page's script does, as
  section 3's relaunch moment needs, but not before the web view exists.
  (6) After an authorization request and after a saved main selection the
  coordinator runs the shield sync next to the schedule sync
  (`authorizationAnswered()`, `selectionSaved()`): the web's status refresh
  ran both effects there, and a shield held back for an empty selection
  comes on at the picker, as it did. (7) A `start_focus` that reaches the
  bridge while its session still runs answers `started: true` and writes
  nothing, where the web handler overwrote the session and sent
  `focus_started` again: the better behaviour, and what section 3's reload
  moment describes as idempotent ("as the handlers were" overstated them).
- *The fix round after the first review of #98 (6232531375).* Five
  differences from the record above, each in a new commit on the branch.
  (1) A session or a pass that ends with the app open is acted on by a
  one-shot timer of the coordinator, at the second: `BlockerRules.nextDeadline`
  (XCTest) answers the earlier end of a running session and a running pass,
  and the coordinator arms a timer for it at start, at the foreground, when
  `tl_focus` or `tl_emergency_pass` changes, at a day change and after it
  fires. Until then only the 30-second tick settled a runout, so
  `focus_ended` with `completed` was up to 30 s late; the web layer's own
  `setTimeout(report, left)` and one-second tick were the record section 3
  step 5 describes as "from the clock". (2) A stored session that ran out
  is reported by `BlockerRules.startFocus` before the new one is written
  over it, once through the marker, whatever the timer did: a start inside
  the tick's window used to lose that end. (3) One retry work item reads
  both syncs 1.5 s after a `notDetermined` reading, once per wait; the
  schedules' retry used to re-arm itself every 1.5 s for as long as the
  reading lasted, and the shields had none, so a lift due at launch could
  wait for the next foreground. (4) The block screen's snapshot is written
  only once RevenueCat has answered in the process
  (`PurchaseService.shared.answered`), as the web's hook waited for the
  monetization to be ready; at every launch it was written from the free
  tier first. (5) Advanced is
  reset per visit (`BlockerModel.appear()`, from `BlockerScreen.onAppear`),
  as section 5 asks; it lived as long as the process.

## 12. Risks and what bounds them

| Risk | Why it bites here | What bounds it |
| --- | --- | --- |
| Two drivers fight over the shields | A user is locked out, or left unblocked | Decision 6 kept literally: each effect moves in one commit, the web effect off by the platform guard and the plugin method removed in it; the five store writers and the screen are one step, and `handoverViolations` refuses to split them (Vitest); the device list of section 10 is run on a TestFlight build of the switch before it is called done |
| A sync on stale inputs re-applies a shield the user lifted | The flicker of section 3 | The coordinator reads the OS status and the store at the moment it plans, never a cached copy; a native write of a key lands before the change event that triggers the sync, so the sync sees the switch already off |
| The upgrade's first launch unlocks or locks by mistake | A paying user's apps open, or stay closed, after an update | The first sync follows `planShieldSync`'s rule (nothing on a `notDetermined` reading) and the stored inputs; the OS state, the schedules and the App Group keys are the old build's until rewritten with the same data; the migration runs first; the checklist has the upgrade with a lock on and the downgrade |
| The focus store's double writer (the app and the monitor's end callback) | P1-10's finding | Unchanged: the session registers before older ones are stopped; the monitor's end leaves the store while another session runs; the coordinator's clock does what the web effect did |
| A DeviceActivity registration fails silently (the activity budget) | A midnight or a block never locks | Native stops what it does not want before starting what it does, as the plugin does; no duplicates, because one registrar exists from step 4 on; the checklist's midnight, timed and block cases with the app closed |
| The snapshot's bytes differ from the web's | The block screen or the widget shows nothing | The reader is lenient by design; the builder is held to the golden fixture through the reader, and the content-key rule keeps a bad write from replacing a good one (`saveShieldSnapshot` refuses what does not decode) |
| Strings diverge (React and SwiftUI) | A mixed-language Blocker tab | The web's message keys as catalog keys, the web's translations, `sync-native-strings.mjs --check` in CI; the shield in every language on the checklist |
| The pbxproj commit conflicts with another task | Rule 8 | One entry, alone, early (step 2); P3-04b is the only pbxproj task while it runs; it bases on #96, the other task touching the same files |
| The React intro's fallback loses its Try Now on iOS | A first run with no native onboarding never blocks | The forwarders keep the bridge's contract; `useOnboardingBridge.test.ts` runs the handlers as on a device with a stand-in for the bridge; on the checklist: the fallback with a Try Now |
| Telemetry double-counted or lost in the switch | Funnels break for one build | Native sends from the writers and the coordinator, the web forwarders send nothing; the once-set is shared; the fixture pins the props; the debug view on the checklist |

## 13. Questions for Ali

**Answered by Ali (2026-12-09): the plan's recommendations are accepted.**
1: no setting. 2 and 5: past their subject (the web layer is gone, and
`tl_first_shield` is recorded natively since the final audit's F10, #107).
3: yes, the rule covers `tl_strict` and `tl_screentime_enabled`. 4:
superseded by the one TestFlight build of this code for the whole device
pass (ADR section 12, question 5).

1. **Behind a setting?** Should the handover ship behind a setting that
   falls back to the web drivers for one release? **Recommended: no.** A
   setting means two code paths that can each drive, which is the
   two-driver risk by construction, and the web effects would have to stay
   live in the device build to be the fallback. The plan instead moves the
   gentle effects first (snapshots, schedules: one TestFlight build each
   checked), keeps every format unchanged so a revert or a downgrade is
   safe, and finds its mistakes on the device before release. Say if you
   want the setting anyway.
2. **`tl_first_shield`'s record.** The plan keeps `src/lib/revenueAttributes.ts`
   as the single writer of `tl_rc_attributes` and asks the web layer to
   record the milestone (as #96 does for the onboarding's; the first
   context native applied is kept until the web layer takes it, section
   7). The
   alternative, porting the record natively, is a key handover of its own
   with nothing to gain now. Agree?
3. **Two corrupt flags.** `tl_strict` and `tl_screentime_enabled`, when
   stored unreadable, are replaced by the write, as #96 does the
   first-run flags on your decision there. Confirm it covers these two.
4. **The step-5 build.** Steps 3 and 4 are one TestFlight build; step 5
   another. Or would you rather have every step as its own build?
5. **The fallback.** The React intro ran on iOS when the native onboarding
   could not present, kept working through the forwarders until P3-08
   removed it with the web layer. From then on a refused onboarding
   presentation is retried at the next foreground (`FirstRunLaunch`), and
   there is no React intro behind it.
