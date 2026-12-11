# Native Dailies and Habits tabs: plan (P3-02)

P3-02 moves the Dailies and Habits tabs to SwiftUI, with streaks, streak freezes and the emergency pass. It also takes over what P3-01a left for it (`docs/research/native-tasks-plan.md`, section 3):
- the widget completion drain;
- the first-unlock watch;
- the starter builder and its flags;
- the notification prompt flag;
- the quick-start flags.

ADR 0001 stage 10 adds the widget and shield snapshot drivers moving to `ShieldCoordinator`.

The React screens stay the spec until this lands:
- [`DailiesView.tsx`](../../src/components/DailiesView.tsx), [`HabitsView.tsx`](../../src/components/HabitsView.tsx) and [`StarterSetup.tsx`](../../src/components/StarterSetup.tsx);
- the daily and habit actions in [`useStore.ts`](../../src/hooks/useStore.ts);
- the freeze effect in `App.tsx`;
- the `dailies` specs in [`e2e/smoke.spec.ts`](../../e2e/smoke.spec.ts).

The pure decisions are in [`src/lib/itemActions.ts`](../../src/lib/itemActions.ts) (new here), `storeLogic.ts` (streaks, lock state), `streakInsurance.ts` (freeze inventory and the automatic freeze plan), `widgetCompletion.ts`, `starterPlan.ts`, `templates.ts` and `notificationTimes.ts`. Each one is ported to `TaskLockKit`, and the ported code is held to a fixture generated from the TypeScript, as the tasks rules are (#87).

This PR is built in two phases, like #91 (P3-01b):
- **Phase A:** this plan, the reducers, the kit ports and the fixture. No project file or storyboard edit.
- **Phase B:** the XCTest files, the screens and the switch. Phase B needs the project file lock and the shell from P3-01b.

## 1. One writer for each key

The handover follows P3-01a section 2 in every detail. Native becomes the only writer of a key in one commit. That commit makes the web writer unreachable, waits for its in-flight `Store.set`, and only then lets native write. Every native write reads the key from `AppStore` under its lock and writes back in one step, never from a copy. The three orderings from the #69 review are tested for each key.

| Key | Web writers today | From P3-02 |
| --- | --- | --- |
| `tl_dailies` | `useStore`'s daily actions (add, edit, toggle, complete, delete, undo, freeze); the starter builder's `addDaily`; the onboarding bridge's first daily (P2-04b2); the widget drain's `completeDaily`; backup restore and Clear data | Native screens apply `applyDailyAction`. On iOS, the web store's remaining daily actions forward to native (`Items.apply`), as the task actions do since P3-01b. Restore and Clear data stay key-level `AppStore` writes followed by a reload. |
| `tl_habits` | `useStore`'s habit actions; the quick-start habit templates; restore, Clear data | Native screens apply `applyHabitAction`. The web has no habit writer left on iOS. |
| `tl_freezes_used`, `tl_freeze_month` | `App.tsx`'s once-a-day freeze effect (`planAutoFreezes`, `incrementFreezesUsed`, `resetFreezesForNewMonth`) | A native driver at launch, at every foreground, at a day change while open and when Premium changes, on the same rules, with the same "streak saved" note (`describeAutoFreezes`). It is the only driver: the web effect goes in the same commit. It writes the month when none is stored, so the monthly reset also happens on installs whose month was never written (review 6211499273). |
| `tl_emergency_pass` | `useStore`'s `startEmergencyPass` | The native Blocker tab is P3-04, so the pass is started from the web Blocker tab until then. It forwards to native (`startEmergencyPass` in the kit), and the countdown and the shield follow the key's change event. |
| `tl_onboarded`, `tl_starter_done` | the onboarding bridge's finish, the backup restore, the starter builder | **Not in P3-02: moved to P3-02b.** Native, with the starter builder becoming native; the bridge's `finish` then runs natively. Until then the web layer stays their only writer (`completeFirstRun`, the web `StarterSetup`). |
| `tl_notif_prompted`, `tl_quickstart_dailies_hidden`, `tl_quickstart_habits_hidden` | `DailiesView` and `HabitsView` | Native, with the screens (done in P3-02: the web views are not rendered when embedded). |
| `tl_first_unlock_paywall_shown` | the web first-unlock watch | **Not in P3-02: moved to P3-02b.** Native, after P2-05b's native paywall; the web hook goes in the same commit. Until then the web watch stays the only writer. |

The formats do not change: `Daily` and `Habit` in `TaskLockKit` already read and write them losslessly (P2-02a). The first native write of each key ships with an old-format fixture test, as the first `tl_tasks` write does.

## 2. The screens, for parity

**Dailies.**
- **Header:** done today out of due today (`of.done.today`).
- **List:**
  - the dailies due today, in `orderDailiesForList` order;
  - "not scheduled today" for the rest;
  - each row: emoji, title, the gate time or "locks all day", the lock tag, the streak, check and uncheck (`uncheck.for.today`), edit, delete with the locking warning and the Strict Mode refusal, and stats (`view.stats.for`).
- **Barcode dailies:** check off only with the registered code (`scan.to.check`, `verify`, `scan.barcode.to.check.off`). Registering and removing a code is in the editor.
- **Editor:**
  - title, emoji, weekdays (`repeat.on`), an optional time (`toggle.set.time`, "Locks from"), the locking toggle (`make.this.a.locking.daily`), the barcode;
  - the free limit on locking dailies (`canAddLockingDaily`, `canMakeDailyLocking`, with "add/save without locking" and the paywall).
  - In Strict Mode, an open locking daily can't be unmarked.
- **Quick start:** the templates of `templates.ts`, hidden by `tl_quickstart_dailies_hidden` (`hide.quick.start.suggestions`). A template that hits the limit shows the inline note.
- **Notification prompt:** after the first timed daily, once (`tl_notif_prompted`), as `NotificationPrompt` does.
- **Empty state:** `no.dailies.yet`.

**Habits.** The list with streaks, toggling today or a day in the history, the editor (title, emoji, colour, weekdays), delete with undo, and the quick-start templates with `tl_quickstart_habits_hidden`.

**Streaks and freezes.**
- Ports of `computeDailyStreak`, `computeHabitStreak`, `computeFreezeInventory`, `canApplyFreeze` and `planAutoFreezes`.
- The once-a-day plan runs at the first foreground of a day. Its result is announced by the "streak saved" note, once.

**Starter builder.** `StarterSetup.tsx` becomes native, with `planStarterDailies` and its telemetry (`starterTelemetry.ts`). The builder writes through the daily reducer (`source: builder`).

**Widget completions.**
- The drain moves to native as a whole: `takePendingCompletions`, `newestPerItem`, `planWidgetCompletion`, one `widget_mark_done` per tap, and the landing tab through the shell.
- A to-do completion (forwarded since P3-01b) and a daily completion are applied natively.

**Snapshots.**
- ADR stage 10: the widget snapshot and the shield snapshot are written by `ShieldCoordinator` from the native lock state, as the same bytes (`ShieldSnapshot.swift` unchanged).
- The web stops writing them in the same commit.
- Shields, schedules and notifications stay the web's until P3-04 and P3-06 (both done: #97, #102).

## 3. Telemetry

The native screens send the same events with the same props. `itemActions.ts` returns them, and its tests pin them:
- `addDaily` with `isLocking` (as a string) and `source`;
- `addHabit`;
- `checkoffDaily` with `isLocking`;
- `checkoffHabit`;
- `item_edited`, `item_unchecked`, `item_deleted` and `item_delete_undone`, each with `type` and `is_locking`;
- `applyFreeze` with `type`;
- `emergency_pass_used` with `strict_mode`;
- `first_block_created` once per install, through `trackOnce` and `noteFirstLocking`;
- `widget_mark_done` with its props from `widgetCompletionEventProps`.

No title, emoji or barcode is ever sent.

## 4. Commit order

1. **Phase A (this PR, now):**
   - the reducers and their Vitest;
   - this plan;
   - the kit ports (`ItemRules`, streaks, freezes, widget completion plan, starter plan) and `src/lib/__fixtures__/item-rules.json`.
2. **Phase B, once #91 merges and the lock is free:**
   - the XCTest files;
   - the `Items` plugin and the web forwarding of daily actions;
   - the native screens;
   - the freeze driver, the widget drain and the snapshot drivers;
   - the starter builder and the flags;
   - the first-unlock watch, if P2-05b has merged;
   - the web `DailiesView`, `HabitsView` and `StarterSetup` unreachable on iOS. They were kept for the browser build until P3-08; the browser build went with the web layer there.
3. **As built (App-target wiring):**
   - `ItemsPlugin` (in `TasksPlugin.swift`) over `ItemsBridge`.
   - The shell hosts `DailiesScreen` and `HabitsScreen` (`ShellRules.content` has a case for each); App.tsx skips `DailiesView` and `HabitsView` when embedded. The Tasks and Dailies tabs share one paywall throttle.
   - Until the ports, the scanner, an item's stats and turning the reminders on stayed the web layer's (`BarcodeScanner` until P3-05, `ItemStatsModal` until P3-03, `useNotifications` until P3-06, #102). A native tab asked for them through the `Shell` plugin's `relay` event; the web layer showed the sheet in front of the native tab (`setWebFront`) and answered the scanner with `relayDone`; a request made before the page listened was held until `relayReady`. All three are native now (the scanner from P3-05, #99: `NativeBarcodeScanner` in `ios/App/App/BarcodeScanner.swift`; the relay is gone with the last of them, P3-06, #102).
   - `FreezeDriver` and `WidgetDrain` run natively at launch and at every foreground (the freezes also when Premium changes, the drain also on the widget intent's notification); the shell shows the "streak saved" note. The web effect and `useWidgetCompletion` do nothing on iOS.
   - **Deviation:** the starter builder stays the web `StarterSetup` (a web sheet the shell brings in front), with `tl_starter_done` written by the web layer only. `StarterModel` is ready for a native screen; moving it needs `completeFirstRun` and `useSurviveReload` to hand the decision to native, so it is left for a later task.
   - The snapshot drivers stay the web's (unchanged, ADR stage 10); the first-unlock watch, `tl_onboarded` and `tl_starter_done` are P3-02b (section 6, which also replaces the deviation above: the builder is native from P3-02b).

## 5. Device checks

- Dailies:
  - add, edit, check, uncheck and delete, with and without a time;
  - a timed locking daily gating from its time;
  - a barcode daily checking off only with its code;
  - the free limit;
  - Strict Mode.
- Habits: add, edit, check today, check a past day, delete and undo.
- A missed day rescued by an automatic freeze, with the note shown once, and the monthly reset.
- The emergency pass from the Blocker tab, counted down and locking again.
- Widget "mark done" for a daily and a to-do, with the app closed.
- The starter builder after onboarding without a first item.
- The notification prompt after the first timed daily.
- The widget and the shield showing the same items as the app.
- The scanner, a daily's stats and a habit's stats opened from the native tabs (the web sheet in front, the native tab back after it closes); a widget tap on a barcode daily with the app closed (the scanner opens once the page has loaded).
- From #91's review 6211264528:
  - a limit paywall dismissed on a native tab (Tasks or Dailies), then the reason sheet;
  - onboarding skipped without a first item, then the starter;
  - the React intro fallback (native onboarding unable to present);
  - a web view reload with the starter up;
  - the crash screen reachable while a native tab is in front.
- A fresh install: use a freeze, then the next month's reset (review 6211499273).

## 6. What P3-02b moves (the starter builder, the first-unlock watch, the first-run flags)

P3-02b finishes what section 4 left web. The handover is the one of section 1, in one commit per key group.

| Key | Web writers until P3-02b | From P3-02b on iOS |
| --- | --- | --- |
| `tl_onboarded` | `completeFirstRun` (the onboarding bridge's `finish`, the React intro), the backup restore | `FirstRunFlags` in the kit, from the native finish (`FirstRunCompletion`). The web hook is read-only. The React intro, the fallback when the native onboarding cannot present, hands its result to native (`Onboarding.complete`). The backup restore stays a key-level write followed by a reload, as restore and Clear data are for every key (section 1). |
| `tl_starter_done` | `completeFirstRun` (a first item of the user's own), the web `StarterSetup` | `FirstRunFlags`, from the native finish and the native routine builder (`StarterScreen` over `StarterModel`). The web hook is read-only and the web `StarterSetup` is the browser build's only. |
| `tl_first_unlock_paywall_shown` | `useFirstUnlockOffer` | `FirstUnlockWatch` in the kit, written once the native paywall is on screen. `useFirstUnlockOffer` does nothing on iOS (one driver, one writer). |
| `tl_onboarding_paywall_shown` | none (read only) | read only, natively too |

**The finish.** The native onboarding's finish is carried out natively: `onboarding_completed` with the same props (`screen_time`, `apps_selected`, `blocking_on` read at the end, and `first_item`, `user_set`, `try_now`), `tl_onboarded`, and then either the landing tab (a first item: `tl_starter_done` too) or the routine builder (no first item, the builder not done, no dailies yet). `tl_rc_attributes` stays the web layer's (`revenueAttributes`, the one writer of the record and its PostHog mirror): native sends the milestones over the onboarding channel (the `finish` message, which `recordMilestones` answers in `onboardingBridge.ts`; a replay records none), acknowledged once `setOnce` has recorded them, so a reload redelivers them and the first value still wins.

**The routine builder.** A SwiftUI cover in the kit (`StarterScreen`), presented after the onboarding cover closes, while the native onboarding is still reported visible to the web layer (the review prompt holds back). "Add" writes through the daily writer (`source: builder`) and sends `starter_setup_completed`; "Skip for now" sends `starter_setup_skipped`. Both write `tl_starter_done` and land on the Dailies tab when the builder filled it and To-Dos is empty for today (`finishStarter`). It survives a web view reload, being native; a kill drops it, as before (the web never showed it again after a relaunch).

**The first-unlock watch.** `stepUnlockWatch`, `shouldOfferAfterUnlock` and `countCompletedLocking` are ported to the kit (`FirstUnlockRules`), held to `src/lib/__fixtures__/first-unlock.json`. The driver steps on every change of `tl_tasks` or `tl_dailies`, every shield change the Screen Time plugin makes, every foreground and the clock tick, and offers the paywall (`first_unlock`, `proactive`) 3.4 s after an unlock, through the shared throttle, once the celebration is over. It holds back while the native onboarding or the builder is up, or while the web layer has a sheet in front (the React intro fallback among them). D11 was unchanged here: no paywall at the end of setup. Since #127 (Ali, 2026-12-11) the end of a first run offers it once as well.
