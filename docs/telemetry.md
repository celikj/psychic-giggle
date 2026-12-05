# Telemetry events

Every analytics event goes through `telemetry.track()` in
[`src/lib/telemetry.ts`](../src/lib/telemetry.ts). No analytics SDK is imported anywhere else. Aptabase is the
only provider that sends anything. This table started in PR #27; P1-11 added
the context properties, the cohort and lifecycle events, item lifecycle and
the feature events; P1-13 and P1-13b added the web view reload report and the
`reload` tag on launches. Keep it in step with the code: a new event or
property goes in here in the same PR.

**Rules** (AGENTS.md rule 5): event names never change once shipped, so
funnels stay comparable. No personal data, no text the user typed, no app
names, no identifiers (no item, session or device ids). Dates, durations and
usage counts (the cohort and lifecycle properties below) go out as coarse
buckets, never raw. A few older properties send a small raw count of
something on screen, which identifies no one:

- `onboarding_step_viewed.step`
- `screen_time_apps_selected.count` (how many apps or categories were picked)
- `starter_setup_completed.dailies`, `locking` and `locking_capped`
- `paywall_viewed.throttled` and `session_views`

## On every event

| Property | Values | Source |
| --- | --- | --- |
| `build` | `CFBundleVersion`, e.g. `42`; `unknown` if unreadable; `web` in the browser build | native `BuildInfo` plugin, falling back to `@capacitor/app` |
| `ios_major` | `17`, `18`, `26`, …; `unknown` | native (`ProcessInfo`); the WKWebView user agent reports a frozen 18.x on iOS 26, so it is not used |
| `distribution` | `appstore` · `testflight` · `sandbox` (Xcode, Ad Hoc, simulator) · `unknown` · `web` | native: an embedded provisioning profile means `sandbox`; otherwise the App Store receipt URL is `sandboxReceipt` on TestFlight and `receipt` on the App Store |

Aptabase adds its own `appVersion` (from `package.json`), locale and an
`isDebug` flag (true only in Vite dev). `distribution` is what separates
TestFlight testers from App Store users; filter on `distribution = appstore`
for customer numbers.

The native side is a local Capacitor plugin,
[`plugins/build-info`](../plugins/build-info). It is installed as a `file:`
dependency, and `npx cap sync ios` adds it to `CapApp-SPM` and registers it.
Events tracked in the first moments of a launch wait (at most 3 s) until this
context and the launch counters are read, so `appLaunched` is always the
first event of a launch.

## App lifecycle and cohorts

| Event | Props | Fired when |
| --- | --- | --- |
| `appLaunched` | `install_week`, `days_since_install`, `session_index`, `active_days_total`, `reload` | the web app starts: a cold start, and also a web view reload (P1-13) or an in-app reload such as after a backup restore |
| `app_open` | `trigger` (`cold_start` · `resume`), `since_last_open`, `session_index`, `reload` (cold starts only) | right after `appLaunched` when the page loaded in the foreground, and each time the app comes back from the background (App plugin `resume`) |
| `app_background` | `foreground` | the app goes to the background (App plugin `pause`) |

A page that loads while the app is in the background (the web view reloaded
while the user was away) sends `appLaunched` without `session_index` and no
`app_open`: it is not an open. The user's next return is the open, sent as
`resume`. A reload in the foreground counts as a new `cold_start` open, so it
raises `session_index`.

`reload` (P1-13b) is `true` on the `appLaunched` and the cold-start `app_open`
of a page whose navigation type is a reload (`reload` or `back_forward`)
rather than a fresh navigation: a reload the app asked for (after a backup
restore, from the error screen), and a web view reload, as far as the web
view reports it as one. It is absent on every other launch and on every
`resume`, so
**filter on `reload` being absent for launches and opens that are not
reloads**. It is a hint read from the navigation type only, so a load that is
not a reload navigation carries no tag even when it followed a page: a crash
or kill followed by a relaunch, for instance. `webview_reloaded` (below) is
the exact report of a reload and says which kind; its count is the number to
quote, and it does not depend on this tag. Whether a reload after the web
view's content process died is reported as a reload navigation is on the
device checklist (PR #59).

`pause`/`resume` follow real background and foreground transitions.
`appStateChange` is not used: it also fires for Control Center, notification
banners and system sheets (Screen Time, purchases).

| Property | Buckets | Meaning |
| --- | --- | --- |
| `install_week` | ISO week, e.g. `2026-W49`; `pre` | week of the locally stored install date. `pre`: the install already had data from an earlier build (1.0), whose install day was never recorded |
| `days_since_install` | `0` `1` `2` `3-6` `7-13` `14-29` `30-59` `60-89` `90+`; `pre` | calendar days since the install date (`0` = install day) |
| `session_index` | `1` `2` `3` `4-5` `6-10` `11+` | the how-many-th open (cold start or resume) of the local day this is |
| `active_days_total` | `1` `2` `3` `4-7` `8-14` `15-30` `31-60` `61+` | distinct local days with an open, **counted from 1.1 on** (for `pre` installs it undercounts) |
| `since_last_open` | `first` `<1m` `1-5m` `5-30m` `30m-2h` `2-8h` `8-24h` `1-3d` `3-7d` `7d+` `unknown` | time since the previous open; `unknown` if the clock went backwards |
| `foreground` | `<10s` `10-30s` `30s-2m` `2-5m` `5-15m` `15-60m` `60m+` | time in the foreground since the last open |

The bucket edges live in
[`src/lib/telemetryBuckets.ts`](../src/lib/telemetryBuckets.ts). Changing
an edge breaks a dashboard's history, so add a new property instead.

## Web view reloads

| Event | Props | Fired when |
| --- | --- | --- |
| `webview_reloaded` | `kind`, `nav_type`, `load_visible`, `restored`, `chain`; `reason` for `self_initiated`; `app_state` when native saw the content process die; `same_process` when native could say; `was_visible`, `screen`, `last_action`, `since_action`, `last_native`, `in_flight` about the page that went away | a page load that was a reload, once per such load (P1-13) |

- `kind`: `process_terminated` (native saw the web content process die and
  Capacitor reloaded the page) · `self_initiated` (the app reloaded on
  purpose: `reloadApp`) · `reload` (the page reloaded with no termination or
  intent on record) · `fast_relaunch` (a cold start right after the previous
  page was alive: a crash or a kill, then reopened).
- `nav_type`: `navigate` · `reload` · `back_forward` · `other`, the navigation
  type of the new page. It is what the `reload` tag on `appLaunched` /
  `app_open` is read from.
- `load_visible`: the new page loaded in the foreground. `restored`: the
  previous page's UI was put back. `chain`: `1` · `2` · `3+`, this load's
  position in a run of reloads.
- `reason` (`self_initiated` only): `backup_restore` · `backup_import` ·
  `error_reload` · `error_reset`.
- `app_state` (`process_terminated` only): `active` · `inactive` ·
  `background`, the app's state when WebKit reported the termination.
  `same_process`: whether the app process outlived the page that went away.
  Sent whenever native knows (it counts the page loads of the app process);
  left out when native could not say, as in the browser build.
- About the page that went away: `was_visible`; `screen` (the tab, or
  `onboarding` · `starter` · `unknown`); `last_action` (the last breadcrumb,
  e.g. `locking_tick` · `tab_change` · `foreground`, or `none`);
  `since_action` (duration bucket); `last_native` and `in_flight` (the
  Screen Time plugin call last started, and the most recent one still running
  when the page went away), when there was one.

Everything in this event is an enum, a boolean or a bucket: no item titles,
no ids, no text. The page record it is built from
(`tl_page_session`, below) holds the same kinds of values only. The decisions
live in [`src/lib/webviewReload.ts`](../src/lib/webviewReload.ts) and are
unit tested there; `src/lib/pageSession.ts` stores the record and sends the
event.

## Items

| Event | Props | Fired when |
| --- | --- | --- |
| `addTask` | `isLocking` (`'true'`/`'false'`), `source` | a to-do is added |
| `addDaily` | `isLocking`, `source` | a daily is added |
| `addHabit` | | a habit is added |
| `completeTask` | `isLocking` | a to-do is checked off |
| `checkoffDaily` | `isLocking` | a daily is checked off for today |
| `checkoffHabit` | | a habit is checked off |
| `item_unchecked` | `type`, `is_locking` | a checked to-do, daily or habit is unchecked |
| `item_edited` | `type`, `is_locking` (after the edit), `locking_changed` | an item is saved from its edit form |
| `item_deleted` | `type`, `is_locking` | an item is deleted (the undo toast appears) |
| `item_delete_undone` | `type`, `is_locking` | the delete is undone from the toast |
| `applyFreeze` | `type` (`daily`/`habit`) | a streak freeze is applied |

- `type`: `task` · `daily` · `habit`. `is_locking` is always `false` for habits.
- `source`: `builder` (first-run routine builder) · `chip` (Dailies quick-start
  suggestion) · `form` (typed in the add form).
- The camelCase events and their `'true'`/`'false'` strings predate the funnel
  naming and keep their shape for continuity. New events use snake_case and
  real booleans.
- `addTask` no longer sends `priority` (P1-13b). The high/medium/low selector
  was hidden in P1-15 (D12), so every new to-do was `medium` and the property
  said nothing. Data from builds before P1-13b has it, with `low`, `medium`
  or `high`: a dashboard must not rely on it being present.

## Activation and monetization funnel

In the order a new user moves through it (`FUNNEL_EVENTS` in
`telemetry.ts`).

| Event | Props | Fired when |
| --- | --- | --- |
| `onboarding_started` | | first-run intro shown |
| `onboarding_step_viewed` | `step`, `name` (welcome/locking/prove_it/setup; a first run then first_item/try_now, P1-14), `replay` | each intro step |
| `onboarding_skipped` | `from`, `replay` | Skip tapped |
| `screen_time_auth_requested` | `source` | Allow tapped (onboarding/blocker/focus/scheduled) |
| `screen_time_auth_granted` / `_denied` / `_failed` | `source`, `code` | authorization outcome (`code` from native, e.g. `canceled`, `noPasscode`, `restricted`) |
| `screen_time_apps_selected` / `_apps_picker_dismissed` | `source`, `type`, `count` | Apple's app picker closed |
| `blocking_enabled` / `blocking_disabled` | `source` (`auto`/`toggle`/…) | blocking switch changed |
| `onboarding_completed` | `screen_time`, `apps_selected`, `blocking_on`; since P1-14 `first_item` (`typed`/`suggestion`/`none`), `user_set` (only with a first item), `try_now` (`started`/`declined`/`locked_by_item`/`unavailable`) | intro finished |
| `starter_setup_completed` | `dailies`, `locking`, `locking_capped`, `user_set` | routine builder: Add |
| `starter_setup_skipped` | | routine builder: Skip |
| `first_block_created` | `type` (task/daily), `source`, `user_set` | first locking item, once per install |
| `first_shield_applied` | since P1-14: `context` (`tasks`/`schedule`/`focus`), `try_now`, `user_set` (the install's first locking item; absent when unknown) | first time apps are actually blocked, once per install. Before P1-14 only the task lock or a scheduled block counted; a focus session now counts too, told apart by `context` |
| `paywall_viewed` | `source`, `trigger`, `throttled`, `session_views`, `item_type` | paywall shown |
| `paywall_dismissed` | `source`, `trigger`, `via` (`close` · `without_locking`) | paywall closed without converting; `without_locking` = "Add without locking" |
| `offerings_unavailable` | `reason` | RevenueCat returned no products after retries |
| `purchase_started` | `package` | plan tapped |
| `trial_started` / `purchase_completed` | `package` | entitlement active (trial vs paid) |
| `purchase_cancelled` / `purchase_pending` / `purchase_failed` | `package`, `code` | purchase outcome |
| `restore_started` / `restore_completed` (`premium`) / `restore_failed` (`code`) | | restore |

Paywall properties (P1-12, `src/lib/paywallTiming.ts`):

- `source`: `locking` · `daily` (a free limit) · `settings` (Settings, or a
  Premium block screen extra) · `stats` (the item stats soft upsell) ·
  `first_unlock` (offered once after the first unlock, D11). Data from
  earlier builds also has `onboarding` (end of first-run setup, dropped by
  D11) and `habit` (now `stats` with `item_type: habit`).
- `trigger`: `limit` (stopped at a free limit) · `user` (a deliberate tap on
  an upgrade control) · `proactive` (offered by the app).
- `throttled`: how many requests from this source were held back since its
  last view (per-trigger throttle).
- `session_views`: paywall views earlier in this session, any source.
- `item_type`: `daily` · `habit`, for `source = stats`.

`user_set` is `false` only for a default the user didn't touch: on
`first_block_created`, a builder row that was preselected and kept its
suggested time; on `starter_setup_completed`, the preselected selection added
unchanged. Typed items and chosen suggestions are `true`. Filter on
`user_set = true` to exclude defaults (P1-14).

P1-14's activation measure: `first_shield_applied` per `onboarding_completed`,
split by `user_set` on both (the first item the user typed or chose, against
the builder default or no item), and by `first_shield_applied.try_now`.

Reading `first_shield_applied` across versions:

- Events from before P1-14 have no `context`, and only a task-lock or
  scheduled-block shield could send them. To compare with them, filter
  `context` in (`tasks`, `schedule`) or absent.
- It is once per install, so for a user whose first shield is the try-now
  lock (`context = focus`) it is used up there: their first task or
  schedule shield is not measured. "First block from a locking item" would
  need its own once-event.
- `user_set` is present only when the install's first locking item was
  created by a build with P1-14 (`tl_first_locking`); installs whose first
  locking item came earlier leave it out.

## Features

| Event | Props | Fired when |
| --- | --- | --- |
| `notification_permission_result` | `result` (`granted`/`denied`/`prompt`/`error`), `prior` (permission before asking), `source` (`prompt`/`settings`) | reminders were turned on and iOS answered. Only `prior = prompt` means the system dialog was shown; with any other `prior` iOS answered without asking |
| `focus_started` | `duration_min` (`25`/`50`/`90`; `30`/`45`/`60` for the first run's lock), `source` (`try_now` for that lock, absent otherwise) | a focus session is started |
| `focus_ended` | `reason` (`cancelled`/`start_failed`/`completed`), `duration_min`; `elapsed` (time-in-foreground buckets) when cancelled or failed | the session is cancelled, native refused to start it (no focus apps chosen), or it ran its full length (reported when it ends with the app open, otherwise at the next launch; only for sessions started by 1.1 or later) |
| `scheduled_block_changed` | `action` (`added`/`edited`/`enabled`/`disabled`/`deleted`), `blocks` (`0`/`1`/`2`/`3+`, after the change) | a scheduled block is changed |
| `strict_mode_changed` | `enabled` | Strict Mode is switched on or off |
| `emergency_pass_used` | `strict_mode` (armed at the time) | the day's Emergency Pass is used |
| `shield_customized` | `setting` (`theme`/`message`), `theme` or `has_message` | block screen settings (P1-03); never the message text |
| `widget_mark_done` | `item_type` (`task`/`daily`/`unknown`), `outcome` (`completed`/`open_scanner`/`dropped_expired`/`dropped_unknown_item`/`dropped_already_done`/`dropped_not_offered`) | a "mark done" tap from a widget was read by the app (P1-05). The completion itself is also recorded by `completeTask` / `checkoffDaily`. `dropped_not_offered`: the item exists but is not one the widget shows a button for (not locking, or a daily not due today). No item id, no title |
| `app_error` | `kind`, `name` | error boundary, unhandled rejection or window error; the error's name only, once per kind per session |

## Stored on the device for telemetry

These are Capacitor Preferences keys. They never leave the device; events
carry only the buckets above. All are optional and newer than 1.0: an older
build ignores them, and a missing or corrupted value starts over.

| Key | Content |
| --- | --- |
| `tl_install_date` | JSON string: the local day this build first ran (`"2026-12-04"`), or `"pre"` when a key the 1.0.0 release wrote was already present (`KEYS_1_0_0` in `src/lib/telemetryUsage.ts`) |
| `tl_usage_stats` | JSON `{ v: 1, lastOpenAt, day, opensToday, activeDays }` |
| `tl_focus_telemetry` | JSON `{ id, ended }`: the focus session this build reported as started, so its end is reported once |
| `tl_first_locking` | JSON `{ user_set }`: the install's first locking item's `user_set`, for `first_shield_applied` (P1-14). Written only when `first_block_created` fires, so an install whose first locking item predates P1-14 never has it |
| `tl_telemetry_once` | JSON array of milestone events already sent (`trackOnce`, since PR #27) |
| `tl_page_session` | JSON `{ v: 1, loadedAt, aliveAt, visible, screen, lastAction, lastActionAt, lastNative, inFlight, ui, restoreCount, chain, reloadIntent }`: the current page's record, so the next load can tell a web view reload from a cold start and put the UI back (P1-13). Enums, booleans and times only; it is also what `webview_reloaded` is built from |

## Testing

- Unit: `src/lib/telemetry.test.ts` (context, queueing, lifecycle, the
  `reload` tag), `src/lib/telemetryBuckets.test.ts`,
  `src/lib/telemetryUsage.test.ts` (incl. a 1.0 Preferences fixture),
  `src/lib/webviewReload.test.ts` (reload classification, restore rules, the
  reload report and its wiring), `src/hooks/useStore.test.ts` (each store
  event sent once, never from inside a state updater).
- e2e: set `window.__tlRecordTelemetry = true` with `page.addInitScript` and
  read `window.__tlTelemetryEvents`. This recorder is web-only and never runs
  on a device. See `e2e/telemetry.spec.ts` and `e2e/webview-reload.spec.ts`.
