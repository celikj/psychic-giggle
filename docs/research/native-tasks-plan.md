# Native Tasks tab: plan (P3-01a)

P3-01 is the first Phase 3 task. It brings in the native shell that every later tab lives in. It also moves the first user-data key, `tl_tasks`, to a native writer. This plan fixes what P3-01b builds and how it is checked. The pure decisions live in [`src/lib/taskActions.ts`](../../src/lib/taskActions.ts), held by Vitest. P3-01b ports them into `TaskLockKit` with the same cases as XCTest, through a shared fixture.

The React screen stays the spec: [`TasksView.tsx`](../../src/components/TasksView.tsx), the task actions in [`useStore.ts`](../../src/hooks/useStore.ts), and the `locking to-dos`, `editing`, `task list interactions`, `strict mode` and `paywall` specs in [`e2e/smoke.spec.ts`](../../e2e/smoke.spec.ts). Where this plan and the React code differ, the React code wins unless this plan names the change.

## 1. The shell

ADR 0001 section 1, option B, and its stage 9. The pieces:

- **`RootViewController`**, the storyboard's initial view controller in place of `MainViewController`. This is one `Main.storyboard` edit. It hosts a `UIHostingController` with `ShellView` and embeds `MainViewController` as a child view controller for the tabs that are still web. Capacitor's lifecycle is unchanged: the bridge is still created in `MainViewController.loadView`, and `capacitorDidLoad` still registers the local plugins.
- **`ShellView`**: a native tab bar with the five tabs of `BottomNav.tsx`, in the same order with the same icons and labels (`t(locale, …)` today; the P2-07 String Catalog keys from then on). The Tasks tab is native. Dailies, Habits, Blocker and Settings show the web view.
  - The badge stays where `BottomNav` has it: on the **Blocker** tab, the number of locking items left (its dot and `aria-label`). It is read from the same lock state the web uses (section 4).
- **`Shell` plugin** (`getInfo`, `navigate`). `getInfo` tells the web layer it is embedded, so `App.tsx` hides `BottomNav` and stops reserving its height. `navigate({ tab })` lets either side switch tabs: the web's "Open Blocker" from the setup nudge, and the landing tab after onboarding (`setActiveTab` in App.tsx's `completeFirstRun` and `finishStarter`). `activeTab` becomes the shell's. The web layer keeps a mirror only for the tabs it renders. `useSurviveReload` keeps restoring the tab after a web view reload through `navigate`.
- **`NativeRouter`** presents covers from the shell from now on, not from `bridge.viewController`. The native onboarding (P2-04b4), the paywall (P2-05b) and the weekly report (P2-06b) keep their presenters' contract.
- **Insets:** `ios.contentInset: 'always'` keeps applying inside the web view's container, and the native bar sits outside it. This is a device check (ADR section 1).

Nothing in the shell may wait for the web view: `AppStore` is already read synchronously at launch (ADR section 1), so the Tasks tab renders before the web boots.

**A web sheet is shown over the native Tasks tab.** The native Tasks screen is opaque and covers the web view, and Tasks is the tab the app launches on. Three things the web layer shows inside the web view are not a tab's content: the React intro (when the native onboarding cannot present), the first-run starter questions, and the paywall dismiss-reason question (P1-17), which follows a paywall opened from the native Tasks tab; unseen, the last of them used up its once-per-install flag all the same. From the fix for review 6211070890 the web layer says when one is on screen. `webHasSheet` (`src/lib/shellMirror.ts`, with Vitest) decides from the booleans `App.tsx` already has, and `useWebFront` calls `Shell.setWebFront({ front })` whenever the answer changes and once when the page starts, so a reload never leaves an older sheet standing. Native keeps it as `ShellModel.webFront`, and `ShellRules.content` (in the kit, with XCTest) decides what the content area shows: the Tasks screen while the tab is `tasks` and no sheet is up, the web view otherwise. The web view is already in the hierarchy under the screen, so removing the screen shows it; the native bar stays. The unlock celebration is not one of these sheets (the shell shows its own while the Tasks screen is in front, and none while a sheet is up), and toasts are not: they stay invisible behind the Tasks tab until their screens move to native.

## 2. One writer for `tl_tasks`

ADR section 2 moves `tl_tasks` to "Native" in P3-01: from then on only Swift writes it. Today the web store writes it through `usePersisted`, and so do five other paths. Each one needs a new route.

| Writer today | From P3-01b |
| --- | --- |
| `useStore` task actions (add, edit, toggle, delete, undo, move, reorder) | The native Tasks screen applies `applyTaskAction` and writes through `AppStore`. On iOS the web store's task actions stay as an API but no longer call `setTasks`: each one sends the matching `TaskAction` to native over the `Tasks` plugin (`apply({ action })`), and native sends the events. A web caller sees its forwarded write later, through the `Store` change event, not in its own render; the three callers below don't depend on seeing it at once. Everything below that still calls them (the React intro, the bridge, the widget drain) therefore reaches the one writer. In the browser build (dev, e2e) they keep writing as today: there is no native side. |
| The React intro's first-item step (`Onboarding.tsx`, `store.addTask`), which still runs on iOS when native can't present (P2-04b4) | Through the forwarding `addTask` above. |
| `usePersisted`'s write-back of the value it read at startup | Removed for `tl_tasks`: the web hook becomes read-only for this key (a `useStoreValue` variant with no setter and no initial write). |
| The onboarding bridge's `createItem` for a first to-do (P2-04b2) | Through the forwarding `addTask`. A to-do id already present is a no-op (`add` refuses a duplicate id), so a redelivered message stays idempotent. |
| Widget "mark done" (`useWidgetCompletion`: `takePendingCompletions`, `newestPerItem`, `planWidgetCompletion`, `widget_mark_done`, `completeTask`, the landing tab) | Unchanged until P3-02: the web drain keeps the one shared queue (tasks and dailies), its stale and other-day rules, the one `widget_mark_done` per tap and the tab switch; only its `completeTask` now forwards `complete` to native. P3-02 moves the whole drain to native, when dailies move too. |
| Backup restore (`restoreBackup`, which writes `tl_tasks` before a reload) and Clear data | Restore and Clear data go through `AppStore` already since P2-02b, by key. They stay as they are, because they reload or relaunch the web view right after. Native re-reads `tl_tasks` on that change event. |

**Native writes from the store, never from a copy.** Every native task write reads `tl_tasks` from `AppStore` under its lock, applies the action and writes back in one step, so a backup restore or Clear data that changed the key in between is never overwritten by a stale in-memory list. The screen's list is a view of `AppStore`, refreshed on its change events.

The web layer still read `tl_tasks` until P3-04, because the shield sync, the scheduled-lock dates, the widget and shield snapshots, notifications and the weekly stats needed it (the web layer itself is gone since P3-08). It receives native writes as `Store` change events, as since P2-02b. Every web consumer of `store.tasks` keeps working unchanged.

> **Amended by P3-04a (#97).** P3-04 (its build, P3-04b) takes the *drivers* out of the web layer on a device: the shield sync, the schedules and, since P3-02 left them the web's, both snapshots. The web layer kept *reading* `tl_tasks` for what was still its own until P3-06 and P3-08: the reminders' resync (native from P3-06) and the review prompt's lock state (the review prompt went with the web layer in P3-08; its native port is an open question, see PR #105). See [the Blocker plan](native-blocker-plan.md), section 11.

The handover follows the plan of P2-04a2 ("If a later task moves one of these keys to a native writer…"):
1. Make the web setter for `tl_tasks` unreachable.
2. Wait for its in-flight `Store.set`.
3. Only then let native write.

P3-01b tests the three orderings for `tl_tasks`:
- an echo from an earlier setter in the same passive flush;
- a `Store.set` already in the bridge that lands after a native write;
- a native change event between a web render and its write effect.

The `tl_tasks` format does not change: `ToDo` in `TaskLockKit` already reads and writes it losslessly, unknown fields included (P2-02a). No migration is needed. P3-01b adds an old-format fixture test for the native writer anyway, because it is the first native write of user data.

## 3. The Tasks screen, for parity

From top to bottom, as `TasksView.tsx` renders it:

1. **Header.**
   - The lock status line: a dot, then "Apps unlocked" or "N left to unlock" (`appsUnlocked`, `leftToUnlock`).
   - The date title: "Today", or the selected date written short.
   - "x / y tasks complete".
   - The progress ring: the percentage of the selected day's to-dos that are done. It is green when all locking items are done, orange otherwise. Tapping it opens the stats (P3-03 makes stats native; until then it navigates to the web stats).
2. **Setup nudge.**
   - Shown on device while Screen Time is not approved or no apps are chosen. The text: "Finish setup to start blocking", then "Allow Screen Time access on the Blocker tab" or "Choose which apps lock on the Blocker tab".
   - Tapping it opens the Blocker tab (`Shell.navigate`).
   - Dismissing it hides it for this visit only. There is no persisted flag: it comes back while setup is unfinished.
3. **Calendar strip.**
   - Selecting a date changes the list.
   - Days with to-dos and days fully done are marked (`computeCompletedDates`).
   - The selected date is screen state, not persisted (ADR section 2).
4. **Overdue section** (today only).
   - "Overdue · N", oldest first (`computeOverdueTasks`). Each row shows the title and its date, a "Today" button and delete.
   - "Move all to today" appears when there is more than one overdue to-do.
5. **Empty state.** "No tasks yet", "Tap + to add your first task". Hidden while the form is open or overdue to-dos show.
6. **List** in `orderTasksForList` order: open locking to-dos, then the other open ones, then completed ones. Each row has:
   - **Grip** (open rows only), tinted by the stored priority (D12 keeps the field). Dragging reorders within the row's own group, locking or not, and commits with a haptic tick (`reorder`).
   - **Checkbox and swipe right:** `toggle`, with a haptic tick.
   - **Title:** tap to edit in place. The editor replaces the row instead of opening at the bottom (smoke spec "the editor opens where the item is").
   - **Lock tag** on open locking rows.
   - **Delete and swipe left.**
     - An open locking to-do asks first.
     - In Strict Mode, deleting an open locking to-do is refused, with the Strict Mode text.
     - A delete shows the undo toast (`deleted`, then `undo_delete`).
7. **Editor** (add and edit).
   - The title field gets focus on open. Return saves and Escape cancels; on iOS, the keyboard's Return key saves.
   - The locking toggle reads "Make this a locking task" or "Locking task — blocks apps until done". In Strict Mode an open locking to-do cannot be unmarked while editing (the alert text).
   - **The free limit** (`canAddLockingTask`, `canMakeTaskLocking`):
     - Saving a locking to-do over the limit opens the paywall (`trigger: limit`, source `locking`), offering "Add without locking" or "Save without locking".
     - If the paywall throttle holds it back, the inline `LimitNotice` shows instead, with the same two choices and See Premium.
     - The paywall is the native one from P2-05b once that merges. Before that it is the web paywall over the shell.
   - There is no priority selector (D12). New to-dos are `medium`; edits keep the stored priority.
8. **Add Task** button below the list while the form is closed.

**Unlock celebration.** When the last locking item is done, the "Apps Unlocked!" celebration plays (smoke spec "gate the blocker, unlock, and celebrate"). It also goes away when the item is unchecked right after. It is the web's today (App.tsx) and stays the web's in P3-01b, over the shell: a daily can also be the last item, and dailies are web until P3-02.

> **Amended by P3-01b (#91).** The web's overlay is drawn inside the web view, which the native Tasks tab covers, so "over the shell" cannot be read literally. The rule is ported (`TasksModel.celebrating`, the same rising edge and the same three seconds), and the shell shows the same two lines while, and only while, the native tab is in front; on a web tab the web's own shows, as before. The haptic and `review.noteUnlock` stay the web's.

> **Amended by P3-01b (#91), the paywall.** A paywall the native Tasks tab opens (the free limit) is announced to the web layer as `Shell` events (`paywall`: `open`, then `close` with the resolution of `present`), because the dismiss-reason question (P1-17) and the review prompt's "never right after a paywall" live in the web layer until their screens move. The throttle that holds a second paywall back for five minutes is ported (`TasksPaywallThrottle`), source `locking`.

**The first-unlock watch stays web in P3-01b.** `useFirstUnlockOffer` (D11) reads the real shield status, `isPremium`, the legacy `tl_onboarding_paywall_shown`, the web-owned intro and starter visibility, and whether the web paywall opened; all of those are still the web's, and the shield and the paywall move later (P3-04, P2-05b). It keeps reading `tl_tasks` (now written natively) and `tl_dailies`, and stays the only writer of `tl_first_unlock_paywall_shown`. It moves to native in P3-02, after P2-05b, in one commit that deletes the web hook, so there is one driver and one writer throughout. This amends ADR section 2's "the first-unlock watch (P3-01)".

**`tl_onboarded`, `tl_starter_done` and `tl_notif_prompted` stay web-written in P3-01b.** The starter builder (`StarterSetup.tsx`) and the notification prompt live on the Dailies side and stay React until P3-02, and the onboarding bridge keeps writing `tl_onboarded` through the web store (P2-04a2). All three move to native in P3-02 with those screens. This amends ADR section 2's rows that name P3-01 for them; this PR updates the ADR.

**The quickstart flags.** ADR section 2 lists `tl_quickstart_dailies_hidden` and `tl_quickstart_habits_hidden` under P3-01/P3-02. The Tasks screen has no quick-start templates. Both flags move with their screens in P3-02, and P3-01b leaves them alone.

**Details P3-01b must keep** (each is in `TasksView.tsx` or `useStore.ts` today):
- `selectedDate` follows midnight when the user was on today (`useStore`), so the list rolls over.
- Overdue rows carry the priority-coloured bar; their delete has no locking warning and no Strict Mode refusal (they are past days and don't gate).
- `hapticTick` on check and reorder, `hapticDelete` on delete (`ConfirmDeleteButton`).
- The separate pencil Edit button next to the title, besides tapping the title.
- The Strict Mode-blocked delete button is dimmed but still tappable, and says why.
- Dates and the percentage use the device locale: the header's short date, the overdue rows' weekday-month-day.
- Strict Mode state comes from `computeStrictState`, with its inputs (the setting, the lock state, the emergency pass), ported with its cases.
- The undo toast: native shows its own for task deletes; the web keeps its toast for dailies and habits. Each toast only undoes its own layer's deletes.
- `first_block_created`'s `trackOnce` result also goes to `noteFirstLocking` (P1-14), which records the first locking item for the try-now funnel; the native port keeps that call.

## 4. Lock state

The header, the badge, the shield sync and the widget all read one lock state. Until P3-04 the shield sync is the web's (`computeLockState` in `storeLogic.ts`, over tasks and dailies). The native screen computes the same state for display from `AppStore`, with a port of `computeLockState`, `computeOverdueTasks`, `orderTasksForList`, `reorderByIds`, `computeCompletedDates`, `openLockingTasksOn`, `canAddLockingTask` and `canMakeTaskLocking`, held to their Vitest cases. It never drives a shield: one driver per effect (ADR decision 6).

## 5. Telemetry

The native screen sends the same events with the same props, through `Telemetry.shared`. `applyTaskAction` returns them, and its tests pin the props.

| User action | Event | Props |
| --- | --- | --- |
| Add | `addTask` | `isLocking` (`'true'`/`'false'`), `source` |
| Add a locking to-do | `first_block_created` (once per install, `trackOnce`) | `type: task`, `source`, `user_set` |
| Edit | `item_edited` | `type: task`, `is_locking`, `locking_changed` |
| Done | `completeTask` | `isLocking` |
| Not done again | `item_unchecked` | `type: task`, `is_locking` |
| Delete | `item_deleted` | `type: task`, `is_locking` |
| Undo | `item_delete_undone` | `type: task`, `is_locking` |
| Paywall from the limit or the notice | `paywall_viewed` | as today (`source: locking`) |

Move to today and reorder send nothing, as today. No title or other typed text is ever sent.

## 6. English source copy

The strings above, verbatim from `TasksView.tsx` and `i18n.ts`, become String Catalog keys under `tasks.*`. P2-07 translates them.

## 7. P3-01b, in commit order

1. **`TaskLockKit`:**
   - the `applyTaskAction` port, `computeStrictState` and the list helpers of section 4;
   - `src/lib/__fixtures__/task-actions.json`, generated from the TS reducer by the fixture generator (`scripts/gen-onboarding-fixture.mjs`, renamed to `scripts/gen-fixtures.mjs` in that commit, which names every output it writes), and XCTests over it.
2. **The `Tasks` plugin** (`apply`) and the web layer's read-only `tl_tasks`: the web task actions forward to native on iOS (the React intro, the onboarding bridge and the widget drain with them). Includes the three ordering tests of section 2.
3. **The shell** (pbxproj and storyboard; take the board's lock): `RootViewController`, `ShellView`, the `Shell` plugin, `BottomNav` hidden when embedded, `NativeRouter` on the shell.
4. **The native Tasks screen** per section 3. Not the first-unlock watch: it stays the web's until P3-02 (section 3).
5. **The web `TasksView` removed.** The Playwright specs that drive it move to a device checklist or to XCTest.

> **Amended by P3-01b (#91).** Step 5 was P3-08's, as for the React intro (P2-04b4): from #91 on a device never rendered the React `TasksView` (the shell answers `embedded`, and `App.tsx` skips it), so the Tasks tab was the native screen; the file stayed for the browser build (dev, e2e), with the Playwright specs that drove it, until P3-08 removed the web layer. The model rules those specs probe are XCTest (`TasksModelTests`); the drag reorder, the in-place editor and the dialogs are on the device checklist of #91, since ADR 0001 (section 9) deletes a TypeScript module only in the pull request that lands its ported tests.

## 8. Device checks for P3-01b

- **Launch:** cold launch, launch from a widget tap and launch after a web view reload all land on the right tab, with no flash of the web `BottomNav`. Safe areas look right on a notched device and on an SE.
- **The Tasks tab:**
  - add, edit, done, undo, delete with its warning;
  - Strict Mode refusing a delete and an unmark;
  - an overdue to-do moved to today, one and all;
  - drag to reorder;
  - a locking to-do over the free limit (paywall, then "without locking").
- **Lock state:**
  - Completing the last locking to-do lifts the shield. The web drives it, so check the shield on a real app.
  - The celebration plays, and the first-unlock offer comes after it once, also when the last locking item is a to-do checked on the native screen (the web watch sees it through the change event).
- **Widget:** marking a to-do done in the widget with the app closed shows it done at the next open, and nothing reopens it.
- **Onboarding:** the native onboarding's first to-do appears on the Tasks tab, and it is created once after a reload.
- **Backup restore and Clear data:** tasks come back, or are gone, on the Tasks tab without a relaunch.
- **Telemetry:** the events of section 5 appear with their props in the debug view.
