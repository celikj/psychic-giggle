# Native Tasks tab: plan (P3-01a)

P3-01 is the first Phase 3 task. It brings in the native shell that every later tab lives in. It also moves the first user-data key, `tl_tasks`, to a native writer. This plan fixes what P3-01b builds and how it is checked. The pure decisions live in [`src/lib/taskActions.ts`](../../src/lib/taskActions.ts), held by Vitest. P3-01b ports them into `TaskLockKit` with the same cases as XCTest, through a shared fixture.

The React screen stays the spec: [`TasksView.tsx`](../../src/components/TasksView.tsx), the task actions in [`useStore.ts`](../../src/hooks/useStore.ts), and the `locking to-dos`, `editing`, `task list interactions`, `strict mode` and `paywall` specs in [`e2e/smoke.spec.ts`](../../e2e/smoke.spec.ts). Where this plan and the React code differ, the React code wins unless this plan names the change.

## 1. The shell

ADR 0001 section 1, option B, and its stage 9. The pieces:

- **`RootViewController`**, the storyboard's initial view controller in place of `MainViewController`. This is one `Main.storyboard` edit. It hosts a `UIHostingController` with `ShellView` and embeds `MainViewController` as a child view controller for the tabs that are still web. Capacitor's lifecycle is unchanged: the bridge is still created in `MainViewController.loadView`, and `capacitorDidLoad` still registers the local plugins.
- **`ShellView`**: a native tab bar with the five tabs of `BottomNav.tsx`, in the same order with the same icons and labels (`t(locale, …)` today; the P2-07 String Catalog keys from then on). The Tasks tab is native. Dailies, Habits, Blocker and Settings show the web view.
  - The Tasks tab's badge is the number of locking items left, as `BottomNav`'s `aria-label` and dot report it. It is read from the same lock state the web uses (section 4).
- **`Shell` plugin** (`getInfo`, `navigate`). `getInfo` tells the web layer it is embedded, so `App.tsx` hides `BottomNav` and stops reserving its height. `navigate({ tab })` lets either side switch tabs: the web's "Open Blocker" from the setup nudge, and the landing tab after onboarding (`setActiveTab` in App.tsx's `completeFirstRun` and `finishStarter`). `activeTab` becomes the shell's. The web layer keeps a mirror only for the tabs it renders. `useSurviveReload` keeps restoring the tab after a web view reload through `navigate`.
- **`NativeRouter`** presents covers from the shell from now on, not from `bridge.viewController`. The native onboarding (P2-04b4), the paywall (P2-05b) and the weekly report (P2-06b) keep their presenters' contract.
- **Insets:** `ios.contentInset: 'always'` keeps applying inside the web view's container, and the native bar sits outside it. This is a device check (ADR section 1).

Nothing in the shell may wait for the web view: `AppStore` is already read synchronously at launch (ADR section 1), so the Tasks tab renders before the web boots.

## 2. One writer for `tl_tasks`

ADR section 2 moves `tl_tasks` to "Native" in P3-01: from then on only Swift writes it. Today the web store writes it through `usePersisted`, and so do five other paths. Each one needs a new route.

| Writer today | From P3-01b |
| --- | --- |
| `useStore` task actions (add, edit, toggle, delete, undo, move, reorder) | The native Tasks screen applies `applyTaskAction` and writes through `AppStore`. The web actions are not reachable any more: the web Tasks screen is gone. |
| `usePersisted`'s write-back of the value it read at startup | Removed for `tl_tasks`: the web hook becomes read-only for this key (a `useStoreValue` variant with no setter and no initial write). |
| The onboarding bridge's `createItem` for a first to-do (P2-04b2) | The web layer forwards it to native as a `Tasks` command, `apply({ action })`, which runs the same reducer. A to-do id already present is a no-op (`add` refuses a duplicate id), so a redelivered message stays idempotent. |
| Widget "mark done" (`takePendingCompletions`, `completeTask`) | Native applies `complete` itself when the app comes to the foreground; the web layer stops taking task completions. Daily completions stay web until P3-02. |
| Backup restore (`restoreBackup`, which writes `tl_tasks` before a reload) and Clear data | Restore and Clear data go through `AppStore` already since P2-02b, by key. They stay as they are, because they reload or relaunch the web view right after. Native re-reads `tl_tasks` on that change event. |

The web layer still reads `tl_tasks` until P3-04, because the shield sync, the scheduled-lock dates, the widget and shield snapshots, notifications and the weekly stats need it. It receives native writes as `Store` change events, as since P2-02b. Every web consumer of `store.tasks` keeps working unchanged.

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

**Unlock celebration and the first-unlock watch.**
- When the last locking item is done, the "Apps Unlocked!" celebration plays (smoke spec "gate the blocker, unlock, and celebrate"). It also goes away when the item is unchecked right after.
- The first-unlock offer (`useFirstUnlockOffer`, D11) watches the same moment. ADR section 2 moves the watch to native with this screen:
  - It keeps `stepUnlockWatch` and `shouldOfferAfterUnlock` from `paywallTiming.ts`, ported with their cases.
  - It writes `tl_first_unlock_paywall_shown` only once the paywall opens.
  - It waits for the celebration, and drops the offer if the item was unchecked meanwhile.
  - Until P3-02 the dailies still complete in the web layer. The watch therefore reads the lock state from `AppStore` (tasks and dailies), not from the screen.

**The quickstart flag.** ADR section 2 lists `tl_quickstart_dailies_hidden` and `tl_quickstart_habits_hidden` under P3-01/P3-02. The Tasks screen has no quick-start templates. Both flags move with their screens in P3-02, and P3-01b leaves them alone.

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
   - the `applyTaskAction` port and the list helpers of section 4;
   - `src/lib/__fixtures__/task-actions.json`, generated from the TS reducer by `scripts/gen-onboarding-fixture.mjs`, and XCTests over it.
2. **The `Tasks` plugin** (`apply`) and the web layer's read-only `tl_tasks`. The onboarding bridge's `createItem` and the widget completions move to native. Includes the three ordering tests of section 2.
3. **The shell** (pbxproj and storyboard; take the board's lock): `RootViewController`, `ShellView`, the `Shell` plugin, `BottomNav` hidden when embedded, `NativeRouter` on the shell.
4. **The native Tasks screen** per section 3, and the first-unlock watch.
5. **The web `TasksView` removed.** The Playwright specs that drive it move to a device checklist or to XCTest.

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
  - The celebration plays, and the first-unlock offer comes after it once.
- **Widget:** marking a to-do done in the widget with the app closed shows it done at the next open, and nothing reopens it.
- **Onboarding:** the native onboarding's first to-do appears on the Tasks tab, and it is created once after a reload.
- **Backup restore and Clear data:** tasks come back, or are gone, on the Tasks tab without a relaunch.
- **Telemetry:** the events of section 5 appear with their props in the debug view.
