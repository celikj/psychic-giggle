# TaskLock roadmap

The single list of work for agents. The rules for
the repo are in [`AGENTS.md`](../AGENTS.md). Update a task's row in
the same PR that changes its status.

**Status values:** `todo` · `in progress` · `in review` · `done` · `blocked`
· `needs Ali`

## Why this plan

Activation and trial conversion were low, and most users come from the US and
Western/Central Europe. PR #27 found the main causes (onboarding never set up
blocking, the paywall was rarely seen, analytics were flagged as debug). Ali
has the exact figures. The goals now:

1. Make the moments users see most feel premium (shield, widgets).
2. Turn activation into trials (personalized onboarding, a paywall that shows
   value, an honest trial).
3. Reach the markets users come from (de, es, fr).
4. Move to native SwiftUI for a top-tier feel, without losing a single user's
   data, streak or subscription.

## Decisions needed from Ali

| ID | Decision | Outcome | Status |
| --- | --- | --- | --- |
| D1 | Merge order of open PRs | #18, then #27, then this roadmap (#28) | done |
| D2 | Minimum iOS version | **iOS 17.0** (interactive widgets, Observation, newer SwiftUI). Done in P1-00 | decided |
| D3 | Native paywall | **Custom SwiftUI paywall**, not RevenueCatUI | decided |
| D4 | Premium shield extras | **Decided by Ali:** the redesigned shield and the total "stopped you" count are free; custom shield message, color themes and the per-day weekly breakdown are Premium. Gate them behind one flag. Since 1.3 the Block statistics screen follows it too: totals free, days Premium | decided |
| D5 | Plans | **Resolved:** a monthly package already exists in the RevenueCat `default` offering (confirmed by Ali), next to the annual one. The paywall renders every package in the offering, so no code change was needed. Code must still handle annual-only and annual + monthly | done |
| D6 | **App name** | **Decided (Ali): the app is renamed to "Steadlock"** (2026-12-12; "Hasp" was dropped because a Spanish App Store name was taken and another similar app uses it; "Taskward" was dropped after discovering a same-category App Store app with that name). Bundle IDs, the App Group, storage keys and type names keep "tasklock" (users never see them); every user-facing occurrence of the name goes through P1-07's single source, which now says `Steadlock`; the App Store metadata and the proposed store names (`name.txt` per locale) are P2-07b | decided |
| D7 | Backup file names after the rename | **Decided:** exported backups (share sheet) are named from P1-07's display-name constant, e.g. `<name>-backup-<date>.json`; restore never depends on the file name. The iCloud auto-backup file keeps its current name, because existing backups are found by it. Part of the rename work | decided |
| D8 | Support URL and contact | Support page: https://celikj.github.io/tasklock-legal/support.html (set it as the Support URL in App Store Connect). Contact address everywhere: celik@alifirat.xyz, matching the hosted privacy policy. Never use the tasklockapp.com domain: it is not ours | decided |
| D9 | Shield extension App Group access | **Decided by Ali (2026-12-04):** `ShieldConfig.entitlements` now includes `group.com.celikj.tasklock`, so the shield can read the app's snapshot (P1-03) and P1-04 can record. The TestFlight workflow's Xcode-managed signing (`-allowProvisioningUpdates`) is expected to add the App Group to the `com.celikj.tasklock.ShieldConfig` App ID; if a build fails with a provisioning/app-groups error, Ali enables App Groups for that App ID in the Apple Developer portal | done |
| D10 | Free-tier daily limit on locking to-dos | **Decided by Ali:** completed locking to-dos no longer count toward the per-day limit (only open ones do). Done in P1-12 | decided |
| D11 | When to offer Premium proactively | **Decided (Ali delegated):** drop the paywall at the end of first-run setup; show it once right after the user's first unlock (first time a locking item is completed and the apps open), with its own `source`. Limit-triggered and Settings entries stay. Done in P1-12. **Amended by Ali, 2026-12-11:** the end of a first run offers Premium again, once (`source: onboarding`, `trigger: proactive`), and the first-unlock offer stays (#127). **Amended by Ali, 2026-12-19 (P3-16) and 2026-12-20 (P3-22):** Premium is offered once in the middle of the first run, right after Screen Time access and before anything is set up ("as Opal does it"); the first-unlock offer stays | decided |
| D12 | To-do priority field | **Decided (Ali delegated):** hide the high/medium/low selector from the to-do form; keep the stored field so no migration is needed; remove it in P3-01. Done in P1-15 | decided |
| D13 | Habits and after-midnight routines | **Decided (Ali delegated):** no change now. Habits get no monetization; days stay calendar days. Revisit in P3-02 with the new telemetry | decided |
| D14 | Dutch localization | **Decided by Ali:** not added to P1-08b for now | decided |
| D15 | Install attribution | **Decided by Ali:** turn on Apple Search Ads (AdServices) attribution token collection in RevenueCat. Done in P1-11 | decided |
| D16 | Storage key names in the SwiftUI migration | **Decided by Ali (2026-12-05):** the migration keeps the existing `CapacitorStorage.tl_*` key names forever; no rename, no migration of keys. Answers open question 1 of the P2-00 ADR (`docs/adr/0001-swiftui-migration.md`) | decided |
| D17 | "Emergency pass ended" notification and quiet hours | **Decided by Ali (2026-12-05):** it respects P1-15's quiet hours (00:00-00:30 local) like every other reminder: a pass ending inside the window is delivered at 00:30 instead. The lock itself still applies at the pass's end. Implemented with `deferOutOfQuietHours` in `src/lib/notificationTimes.ts` | decided |

Tasks that depend on a decision stay `blocked` until Ali answers in the
roadmap or a PR comment.

## Phase 1: polish what is already native

Base branch: `develop` for new work since 2026-12-27 (see "Branches" in
`AGENTS.md`); the finished tasks below went into `main`.

| ID | Task | Depends on | pbxproj | Status | PR |
| --- | --- | --- | --- | --- | --- |
| P1-07 | Single source for the app's display name | D1 | maybe | done | #30 |
| P1-00 | Raise deployment target to iOS 17.0 | D2 | yes | done | #35 |
| P1-01 | Capacitor iOS 8.4.2 → 8.4.3 (security advisory) | D1 | no | done | #42 |
| P1-02 | Trial-eligibility-aware trial copy | D1 | no | done | #39 |
| P1-03 | Shield redesign | P1-07 | maybe | done | #43 |
| P1-04 | Blocked-attempt counting (feasibility spike, then build) | P1-03, D9 | maybe | done | #54, #57 |
| P1-05 | Lock Screen widgets + interactive "mark done" | P1-00, P1-07 | yes | done | #55 |
| P1-06 | Remaining PR #27 and #35 findings | D1 | maybe | done | #40 |
| P1-09 | Make the timed-daily e2e test independent of the clock | none | no | done | #41 |
| P1-10 | Focus hand-over and launch schedule fixes (#40 review follow-ups) | P1-06 | no | done | #45 |
| P1-11 | Measurement gaps before the 1.1 release | none | no | done | #49 |
| P1-12 | Paywall timing and friction | none | no | done | #48 |
| P1-13 | Detect and survive web view reloads | none | maybe | done | #50 |
| P1-13b | Reload telemetry + doc follow-ups (tag reload launches; ADR and telemetry doc corrections; drop `addTask.priority`) | P1-13 | no | done | #59 |
| P1-14 | First session ends with a working block | P1-11, P1-12 | no | done | #56 |
| P1-15 | Small UX: due locking items first, streak-saved moment, quiet hours, morning routine, hide priority | P1-12 | no | done | #51 |
| P1-16 | P1-10 review follow-ups (focus registration retry, native decides notDetermined, guard late focus start) | none | no | blocked | |
| P1-17 | Revenue learning: paywall dismiss reason, review prompt timing, cohort properties, RevenueCat attributes, plan prop | P1-11, P1-12 | no | done | #64 |
| P1-18 | Per-user product analytics with PostHog (EU cloud): dual-send with Aptabase through the single telemetry entry point, same event names, PostHog distinct_id = RevenueCat anonymous app user ID, P1-17 cohort/plan props included, PostHog public project key phc_wmf3DvLyLeJoV8QgpMydnZ2W9wFxkgdaNCfdcD8VgzmN (client key, safe in code), privacy policy + App Privacy updates listed for Ali | P1-17 | no | done | #66 |
| P1-08a | Translation glossary + string inventory (builder: **Codex**) | none | no | done | #31 |
| P1-08b | Localize the current app: tr, de, es, fr (builder: **Codex** to `b69612d`, then z.ai after Ali's reassignment on 2026-12-06) | P1-07, P1-08a | yes | done | #63 |

**P1-07 Single source for the display name** (first, because of D6). Every
user-facing "TaskLock" (React UI, shield, widget, notifications, onboarding,
paywall, Info.plist display names, privacy/terms copy in the app) reads from
one place per layer: a TS constant, and a Swift constant in `ios/App/Shared`
plus `CFBundleDisplayName`. Code identifiers, bundle IDs, the App Group,
storage keys, telemetry names and RevenueCat IDs do not change. Acceptance:
`grep` for the literal name in user-facing strings finds only the constants;
a test asserts it.

**P1-00 iOS 17.** Set `IPHONEOS_DEPLOYMENT_TARGET = 17.0` for every target,
and the matching platform version in `ios/App/CapApp-SPM/Package.swift` if
present. Remove now-dead `#available(iOS 16…)` branches. CI green.

**P1-01 Capacitor bump.** Update `@capacitor/ios` (and matching core/cli if
required) to the patched release; run `npx cap sync ios`; CI green. Note the
advisory in the PR.

**P1-02 Trial eligibility.** "7 days free" (and any trial copy from #18) shows
only when RevenueCat reports the user eligible for the intro offer
(`checkTrialOrIntroductoryPriceEligibility`). Ineligible users see the plain
price. Unknown eligibility falls back to plain price. Unit tests for the
mapping. Guideline 3.1.2 compliant.

**P1-03 Shield redesign** (`ios/App/ShieldConfig`). The shield is the screen
users see most. Within what `ShieldConfiguration` allows (icon, title,
subtitle, buttons, background):
- Context-aware: locked by tasks / focus session / schedule / strict mode get
  different copy.
- Tasks lock: remaining locking items count and the next item's title; focus:
  time left; schedule: when it ends.
- Current streak when > 0.
- A rotating line from a curated pool (at least 20 per language, original
  writing, no quotes from real people), chosen deterministically per day so it
  doesn't flicker between shield refreshes.
- Read everything from the App Group snapshot the app already writes; extend
  `ios/App/Shared` if needed, with a versioned, backward-compatible format.
  (Built in #43; the shield extension can only read it once it has App Group
  access, D9. Until then it shows its generic fallback.)
- Strings in a String Catalog (`ios/App/ShieldConfig/Localizable.xcstrings`):
  English base here; tr, de, es, fr come from P1-08b.
- Premium (D4): custom shield message and a small set of color themes, set in
  Settings. Free users see the default.
- Acceptance: CI compiles; snapshot-format tests (TS side) for the data
  written to the App Group; device QA checklist with screenshots requested
  from Ali.

**P1-04 Blocked-attempt counting.** First a written spike in the PR: what can
the ShieldConfig extension (and a ShieldAction extension, if added) reliably
record in the App Group? Apple sandboxes these extensions and may call the data
source more than once per open, so measure and document. Then implement the
most reliable counter (approximate is acceptable if labeled so), daily
buckets, no app names stored. Expose the totals to the app for P2-06.

**P1-05 Lock Screen widgets + interactive widget.**
- Accessory widgets (circular: remaining count; rectangular: next item +
  lock state; inline: short status).
- Home widget gets a "mark done" button (iOS 17 App Intent).
- Items that require barcode proof must not be completable from the widget;
  the button opens the app instead.
- Completing a locking item must lift the shield. PR #18 deliberately stopped
  the widget extension linking Screen Time frameworks; do not re-add them.
  Choose a design (e.g. intent that runs in the app process, or write the
  completion to the App Group and let the app/monitor apply it) and document
  why in the PR.
- Widgets refresh when a timed routine starts (fixes a #27 finding).

Done in #55. The button's App Intent queues the tap in the App Group
(`tasklock.widgetCompletions`) and opens the app; the web layer applies it
through the store, so to-dos and dailies keep their one writer and only the
app, which links Screen Time, lifts the shield. The widget reads the shield
snapshot for the next item (its items now carry an `id` and a `proof` flag).
Follow-ups recorded for P3-02, when dailies are native: complete an item from
the widget without opening the app. The post-merge review's fixes are in #58:
saving the shield snapshot reloads the widgets, the monitor reloads them last
and only for the task lock, the intent is hidden from Shortcuts, taps apply
only to items the widget offers and never reopen one, an empty day shows as
such, and the Lock Screen title is `.privacySensitive()` (the system's answer
to whether the Lock Screen may hide it).

Follow-ups from #58's review, in #67 (display only; the shield and the
monitor are unchanged): "No locks today" now needs today's local date to be
no later than the last day the snapshot's agenda covers in any time zone it
could have been written in (its first day at the earliest, the date in
UTC-12, plus the agenda length). The old bound counted days in the device's
current zone, so flying east across the date line and not opening the app
for 7-8 days could show "No locks today" for a day the agenda never covered;
past the bound the widget asks to open the app. The medium home widget's
title is `.privacySensitive()` too, because StandBy shows home widgets while
the device is locked.

**P1-06 Remaining PR #27 findings** (one commit each): shield re-applied at
23:59 carrying into the morning; one shared `ManagedSettingsStore` serving
focus, schedules and tasks (use named stores per context so ending one cannot
clear another); routine builder allowing 2 locking dailies on the free tier.
From the #35 review and build: the app picker's Cancel re-saves the current
selection instead of discarding the changes (the cancelled-pick code path never
runs; verify on device what Cancel should do and make it discard); and the
`authorizationErrorCode` switch in `ScreenTimePlugin.swift` misses Apple's
`.unauthorized` case (compiler warning, reported as "unknown" today). Keep the
codes in sync with `src/lib/screenTimeAuth.ts`.

**P1-09 Clock-independent e2e test.** `dailies › a timed locking daily gates
apps from its start time` creates a routine that locks from 00:01 and expects
it to be locking right away, so it fails whenever CI runs between 00:00 and
00:01 UTC (the app is right, the test assumes the time). Pin the browser clock
with Playwright's `page.clock` (e.g. to midday) in this test, and check the
other time-of-day tests for the same assumption.

**P1-10 Focus hand-over and launch schedule fixes** (follow-ups A and B from
the approving review of #40). A: a new focus session must not lose its shield
to an older session's end callback. Register the new focus schedule before
stopping older ones; the monitor's focus end leaves the focus store alone
while another focus schedule is registered; the monitor's focus start applies
the shield even with "Lock until tasks done" off. B: a brief `notDetermined`
Screen Time reading at launch must not unregister the midnight and timed-daily
schedules; tear them down only when access is definitely not approved once
the stored state is ready (the `planShieldSync` rule). Tests for the TS
decisions; device QA for the native ordering.

**P1-17 Revenue learning** (Medium, reviewed on Opus at Ali's request: it
touches the paywall). Three things the current telemetry can't tell: why
people close the paywall, whether happy users are asked for a review at a
good moment, and how a day's events sit in an install cohort.
- **Paywall dismiss reason.** Closing the paywall without buying (the close
  button) shows a one-tap question with fixed choices (too expensive, maybe
  later, don't need Premium, something else) and a clear skip. Enums only,
  never free text. At most once per install, stored in a new additive `tl_`
  key (fixture test on the old format, where the key is absent). Not after
  the D11 first-unlock offer (an unasked-for paywall followed by a question
  is friction twice in a row), so that close leaves the question for a later
  paywall. New event `paywall_dismiss_reason` with `reason` and the
  paywall's `source` / `trigger` / `item_type`. Original, neutral copy; the
  display name only from P1-07; English strings listed in the P1-08a
  inventory for P1-08b.
- **Review prompt timing.** Ask iOS for its review prompt
  (`AppStore.requestReview(in:)`) only at a positive moment, by rules that
  are unit tested and documented: never right after the paywall, a block
  screen, onboarding or an error; at most once per app version and with a
  minimum gap (stored additively). No "do you like the app?" pre-prompt
  (review gating is against the App Store Review Guidelines). Native through
  a method on the existing `ScreenTimePlugin` (no pbxproj change); a no-op
  stub on the web. New event `review_prompt_requested` with `trigger`
  (Apple doesn't say whether the prompt was shown).
- **Cohort properties on every event.** Aptabase's anonymous id rotates
  daily, so multi-day funnels can't be stitched; no persistent user or
  device id is added. Instead `install_week` and `days_since_install` (P1-11's
  values, from `tl_install_date`) go on every event through
  `telemetry.track()`. `docs/telemetry.md` explains how to build
  install → trial → paid cohorts with RevenueCat, and the App Privacy note.
- **RevenueCat subscriber attributes** (added by Ali): `tl_install_week`,
  `tl_onboarding`, `tl_first_item`, `tl_try_now`, `tl_first_shield`,
  `tl_paywall_dismiss` on RevenueCat's existing anonymous app user ID, enums
  only, written once or on change, never blocking, errors swallowed, nothing
  on the web. No change to the API key or product/entitlement/offering IDs.
- **`plan` on every event** (added by Ali): `free` · `trial` · `premium`
  (`unknown` until RevenueCat answers), from the entitlement state.
- `docs/telemetry.md` explains the two layers (Aptabase aggregate cohorts
  and `plan`; RevenueCat per-customer attributes) and lists the App Privacy
  question for Ali.
- Acceptance: unit tests for the trigger rules, once-per-install and
  once-per-version logic, the buckets, ISO weeks across year boundaries,
  attribute mapping and once-only writes, error swallowing, the web no-op,
  plan derivation and old-format fixtures; an e2e spec (clock pinned) for the dismiss-reason
  sheet and for the review stub being called only at the positive moment;
  no existing event renamed; no business figures.

Done in #64. Design choices, kept consistent with what already ships:
`days_since_install` keeps P1-11's buckets (`30-59`/`60-89`/`90+`, merge them
for `30+`), installs from before 1.1 stay `pre`, and `tl_first_item` uses
P1-14's `suggestion`. Details in `docs/telemetry.md`.

**P1-08 Localization of the current app. Reserved for Codex** (Ali's
choice): Claude sessions skip P1-08a/b unless Ali reassigns them. Translations
are the one place where non-English text belongs in the repo. P1-08b was
reassigned on 2026-12-06: Codex built it to `b69612d` and handed it over, and
a z.ai session finished it by registering the app and widget string catalogs in
the Xcode project.
- **P1-08a** (docs only, no source edits, can run in parallel with anything):
  `docs/i18n/glossary.md` with fixed translations of product terms (locking
  item, daily, habit, streak, freeze, Emergency Pass, Strict Mode, Focus
  Session, Scheduled Block, shield, Premium, trial) for tr, de, es, fr, plus a
  tone guide per language (e.g. informal "du" in German, "tú" in Spanish,
  "tu" in French, "sen" in Turkish, unless the glossary argues otherwise).
  `docs/i18n/inventory.md` listing every user-facing string in `src/` and
  `ios/` with file and current text.
- **P1-08b** (after P1-07 merges): every user-facing string goes through the
  i18n layer; add de, es, fr and enable tr; follow the device language with
  English fallback; plurals, dates and numbers via `Intl`; the app name only
  from P1-07's constant. The shield's strings are already in a String
  Catalog (`ios/App/ShieldConfig/Localizable.xcstrings`, English, from
  P1-03): add tr, de, es, fr there, keeping each key's placeholders
  (`src/lib/shieldStrings.test.ts` checks). Widget strings go into a String
  Catalog too.
  Tests: every key exists in every locale; no hard-coded user-facing strings
  in components; one e2e smoke run in German (the longest strings) checks
  for truncation. The QA checklist asks Ali for a native-speaker spot check
  per language before release.
- App Store metadata stays in P2-07b (it waits for the new name, D6).

**Source for P1-11 to P1-16.** A usage analysis of the 1.0.0 build (Aptabase,
RevenueCat and App Store Connect exports) kept **outside this repo** because it
contains business figures; Ali has it. Findings are stated here in words only.
Never copy figures from it into the repo.

**P1-11 Measurement gaps** (Medium). The current events can't place a day in an
install cohort, can't see resumes, edits, deletes or un-checks, and carry no
build or OS version. All through `telemetry.track()`, buckets only, no
identifiers, app names or typed text:
- On `appLaunched`: `install_week` (ISO week of a locally stored install date;
  `pre` for installs before this build), `days_since_install`, `session_index`
  for the local day, `active_days_total`, each as coarse buckets.
- True opens: `app_open` with `trigger` (`cold_start` | `resume`) and a
  since-previous-open bucket via the Capacitor App plugin; `app_background`
  with a foreground-time bucket.
- Item lifecycle: `item_unchecked`, `item_deleted`, `item_edited` with `type`
  and `is_locking`; a `source` (`builder` | `chip` | `form`) on `addTask` and
  `addDaily`; a `user_set` boolean on `first_block_created` and
  `starter_setup_completed` so defaults can be excluded.
- One low-volume event each for notification permission result, focus start
  and end, scheduled block change, Strict Mode change, Emergency Pass use.
- Build number (`CFBundleVersion`), iOS major version and `distribution`
  (`testflight` | `sandbox` | `appstore`) as properties on every event.
- Move the `telemetry.track()` calls out of React state updater functions in
  `src/hooks/useStore.ts` (they can run twice); compute the before-state first.
- D15: enable AdServices attribution token collection in RevenueCat.
- Update the PR #27 event table (docs) and the privacy wording if needed.

**P1-12 Paywall timing and friction** (Medium). Most paywall views come on the
first day and in back-to-back repeats; the stats modal opens it under the
same reason as the add limit; some views follow a completed locking to-do
because the limit counted it.
- Per-trigger throttle: after a dismiss, the same trigger can't reopen the
  paywall in that session for a few minutes.
- `ItemStatsModal`: replace the hard paywall on "previous month" with a soft,
  non-blocking upsell, and give it its own `source`.
- At a limit, offer "Add without locking" next to the purchase button.
- D10: completed locking to-dos don't count toward the per-day limit.
- D11: no paywall at the end of first-run setup; show it once after the first
  unlock, with its own `source`.
- `paywall_viewed` gains properties (not a new event) to tell these apart.

**P1-13 Web view reloads** (Medium; investigate first). Sessions that end with
a locking tick are often followed within seconds by a fresh web view load,
far more than after other ticks, and first-run days show repeated loads. The
likely cause is a WKWebView content-process termination while shields change
or during the Family Controls flow, after which Capacitor reloads the page.
- Detect it natively (`webViewWebContentProcessDidTerminate` on the bridge's
  web view) and report it as `webview_reloaded` with the context in which it
  happened; also tag the next `appLaunched` as a reload.
- Keep the UI state (tab, open sheet, onboarding step) across a reload.
- Device check for Ali: complete a locking daily with blocking on; run
  first-run setup on a memory-pressured device.
- Left open by #50 and #49, done in P1-13b (#59): the next `appLaunched` and
  cold-start `app_open` carry `reload: true` when `isReloadNavigation()` says
  the page was loaded by a reload; `'webview_reloaded'` is in `TelemetryEvent`
  and the cast in `src/lib/pageSession.ts` is gone. The tag is a
  navigation-type hint; `webview_reloaded` stays the exact report.

**P1-13b Reload telemetry + doc follow-ups** (Low). What P1-13 left open, and
small corrections to documents that fell behind the code:
- `'webview_reloaded'` joins `TelemetryEvent` (the cast in
  `src/lib/pageSession.ts` goes), and the page session's `isReloadNavigation()`
  tags the `appLaunched` and cold-start `app_open` of a page loaded by a
  reload with `reload: true`, so reloads can be left out of launch and open
  counts. No event name changes.
- An e2e test for the crash-loop guard: a restored tab hits the error
  boundary, the app goes to the background and comes back, the error screen
  is tapped, the page is loaded again: the broken screen is not put back.
- The ADR (P2-00) is marked accepted, and its counts (plugin methods, e2e
  specs) and its note on P1-05's completion key are brought up to date.
- `addTask` stops sending `priority`: the selector was hidden in P1-15 (D12),
  so every new to-do was `medium`.

**P1-14 First session ends with a working block** (High; React now, ported
by P2-04 later). Many new users create a locking item but never authorize
Screen Time that day, many close the intro without reading, and the first
locking item is usually the builder's preselected default; users whose first
item is one they typed themselves engage more.
- The first locking item is the user's own: what to finish, when, which apps.
  At most one preselected suggestion.
- Right after setup, offer a one-off 30–60 minute "try it now" lock using the
  focus session infrastructure, so the shield is experienced in session one.
- After the intro, land on one next action instead of a list.
- Measure `first_shield_applied` per `onboarding_completed`, using P1-11's
  `user_set`.

Done in #56. After Screen Time setup a first run asks what to finish first
(typed, or filled from an idea; none preselected), today or every day from a
time, and shows which apps it locks; then either says the apps are locked
now (the item already gates them) or offers a one-off 30/45/60 minute lock
run as a focus session. Native `startFocus` takes `seedFromMain` so that lock
uses the task-lock apps when no focus apps were chosen. A first item lands the
user on it; without one the routine builder still follows. No lock is
offered without approved access and chosen apps. Telemetry props in
`docs/telemetry.md`. P2-04 ports this flow.

**P1-15 Small UX** (Low): sort due locking items to the top of Tasks and
Dailies; show "streak saved" and freezes left when a freeze is applied; never
schedule reminders between 00:00 and 00:30 local; offer a locking morning
routine among the first-run choices; D12: hide the priority selector.

**P1-16 P1-10 review follow-ups** (High). From review 6190808685 on #45: retry
focus registration after stopping leftovers when the activity limit is hit;
let native decide `notDetermined` instead of skipping the web call; re-apply
a late focus start only while its schedule is still registered. Blocked: Ali
asked to hold these; remind him before starting.


## Phase 2: SwiftUI foundation, onboarding, paywall, languages

Base branch: `swiftui-migration` (created by P2-00 from `main`). Strategy:
**strangler, not big bang.** Native screens replace web screens one at a time
inside the shipping app, so each step can reach users.

| ID | Task | Depends on | pbxproj | Status | PR |
| --- | --- | --- | --- | --- | --- |
| P2-00 | Architecture decision record + integration branch | D2 | no | done | #53 |
| P2-01 | XCTest target + simulator tests in CI | P2-00 | yes | done | #62 |
| P2-02a | Native data layer, part 1: `TaskLockKit` (a model for every `tl_*` key, `PreferencesStore`), fixtures, round-trip tests; the entitlements rule for package sources. No change to how the app stores anything | P2-01 | yes | done | #65 |
| P2-02b | Native data layer, part 2: `AppStore` and the `Store` plugin; the web layer's `usePersisted` and its direct `Preferences` calls go through `Store` (34 keys); `clearAppData` through native | P2-02a | yes | done | #68 |
| P2-02c | Store follow-ups from #68's review: no echo of native changes in `usePersisted`, rename the kit's `AppStore` (StoreKit clash), ADR amendment, lock contract docs | P2-02b | yes | done | #69 |
| P2-02d | Web store review follow-ups from #69 | P2-02c | no | done | #73 |
| P2-03 | Competitive teardown (research only) | none | no | done | #52 |
| P2-04a | Native onboarding plan and pure logic with Vitest coverage | P2-02c, P2-03 | no | done | #71 |
| P2-04a2 | Onboarding plan follow-ups from the post-merge review of #71: backup restore before onboarding, one writer per key, visibility gates, Back, resume, event checklist | P2-04a | no | done | #76 |
| P2-04b1 | Native onboarding, part 1: the state machine ported to `TaskLockKit` with XCTests that mirror the Vitest cases; ADR amendment | P2-04a2, P2-08b | yes | done | #77 |
| P2-04b2 | Native onboarding, part 2: the `Onboarding` bridge (commands, visibility, milestones with acknowledged redelivery) and the web handlers that perform the writes; nothing presents it yet | P2-04b1 | yes | done | #78 |
| P2-04b3 | Native onboarding, part 3: the SwiftUI screens and their model, the shared app picker, Screen Time authorization classification in `TaskLockKit`; built but not presented yet | P2-04b2 | yes | done | #79 |
| P2-04b4 | Native onboarding, part 4: presentation after the backup check and the switch on iOS; the React intro is unreachable on iOS and stays for the browser build (dev, e2e) until P3-08 | P2-04b3 | yes | done | #80 |
| P2-05a | Native paywall plan and pure logic: the layout, the English source copy, the trial timeline and day-5 reminder rules, purchase and restore outcomes and the web-to-native split, as TypeScript held by Vitest; nothing runs yet | P2-02c, P2-03, D3, D5 | no | done | #74 |
| P2-05b1 | Native paywall, part 1: `TrialTimeline` and `TrialReminder` ported to `TaskLockKit`, held with XCTest to a fixture generated from the TypeScript in a daylight-saving zone; nothing runs yet | P2-05a | yes | done | #84 |
| P2-05b2 | Native paywall, part 2: `PurchaseRules`, `IntroEligibility` and `PaywallActions` ported to `TaskLockKit` with XCTest (messages as catalog keys); `subscriptionCopy` moves with the screen's strings | P2-05b1 | yes | done | #85 |
| P2-05b | Native paywall + trial reminder: the SwiftUI cover, `PurchaseService` (RevenueCat configured natively from then on), the bridge the web layer reads `isPremium` and offerings through, `tl_trial_reminder`, the day-5 notification in the native id range | P2-05b2, P2-08b | yes | done | #90 |
| P2-06a | Native weekly report plan and pure logic: the screen's parts, the honest "about N times" wording, the chart's bars, the streak shown, the free and Premium shapes and the day-7 trial offer rule, as TypeScript held by Vitest; nothing runs yet | P1-04, P2-05a | no | done | #75 |
| P2-06b | Weekly report + day-7 trial offer: the SwiftUI screen, the persisted once-per-install flag and the hand-off to the native paywall | P2-06a, P2-05b | yes | done | #94 |
| P2-07a | Localization of the native strings: the String Catalog entries for the native onboarding and its Screen Time messages in en, tr, de, es, fr, kept in sync by `scripts/sync-native-strings.mjs` and a Vitest check | P2-04b4 | no | done | #86 |
| P2-07b | App Store metadata drafts in tr, de, es, fr under `docs/app-store/metadata/` (drafted in P3-08, #105), finished for the new name: the rename to Steadlock (D6) through P1-07's single source, the proposed store names (`name.txt`), the descriptions and promotional text, the What's New line, and exported backups named from the display name (D7) | P2-07a, D6 | no | done | #111 |
| P2-08a | Native telemetry: the Swift entry point in `TaskLockKit`, its sinks (the Aptabase SDK and a small PostHog capture client) and the bridge plugin; sends nothing until P2-08b | P2-02c | yes | done | #70 |
| P2-08b | Native telemetry, the switch: the web layer forwards to it, and native owns the launch events, the once-set, the install date, the usage counters, the first locking item's marker and PostHog | P2-08a | no | done | #72 |
| P2-08c | Telemetry follow-ups from #72's review: an explicit `User-Agent` per device for both clients, PostHog's `$os` and `$device_type` on a Mac, Aptabase's locale from the user's preferred languages, a mixed-shape fixture of the once-set read by both test layers | P2-08b | no | done | #89 |

**P2-00 ADR.** Write `docs/adr/0001-swiftui-migration.md`: how native screens
are presented from the Capacitor app during the transition, where the single
source of truth for state lives at each stage, navigation, state management
(Observation if D2 = iOS 17), module layout, testing, and the exit criteria for
removing Capacitor. Create the `swiftui-migration` branch from `main`. The
ADR's PR needs `Verdict: APPROVE` before any other P2 task starts.

**P2-01 Tests in CI.** XCTest target for shared/native logic, run with
`xcodebuild test` on a simulator in the existing macOS job (without touching
the forbidden workflows).

Done in #62. The `TaskLockTests` target has no host app, because the App
scheme cannot build for the simulator (no Screen Time frameworks there); it
compiles the shared files that need no Screen Time framework by reference.
Its own scheme runs
it on an iPhone simulator that `scripts/pick-ios-simulator.mjs` picks from
the image (iOS 17 or later). The first 40 tests cover the block-screen
record, the shield snapshot, the widget completion queue and the shield's
reason and themes; the fixtures are shared with the Vitest suites. The test
target is the one place a new bundle identifier was added
(`com.celikj.tasklock.TaskLockTests`); it ships in no build.

**P2-02 Native data layer.** A Swift store that reads and writes the same
persisted data as today (Capacitor Preferences `tl_*` keys; verify the exact
UserDefaults keys on disk). Exposed to the web layer through the plugin while
both exist, so there is one source of truth. Fixtures of real-format JSON for
every key; tests prove a round trip loses nothing. Confirm the RevenueCat
anonymous app user ID is unchanged after the switch.

Built as two pull requests, as the architecture record allows.
**P2-02a** is the `TaskLockKit` package: a `Codable` model for every `tl_*`
key (34 since P1-17), `PreferencesStore` (the `CapacitorStorage.` layer over an
injectable `UserDefaults`), fixtures of real-format JSON that the Vitest
suites read too, and round-trip tests in the `TaskLockTests` bundle, which
alone links the package. Nothing in the app changes the way it stores data.
**P2-02b** is the switch: `AppStore` owns the keys, the `Store` plugin
exposes them to the web layer, `usePersisted` and the direct `Preferences`
calls go through it, and `clearAppData` goes through native. Neither
touches RevenueCat: the anonymous app user ID is checked where the
configure call moves (P2-05, ADR section 3).

P2-02b done in #68. `AppStore` lives in `TaskLockKit` (so the simulator
tests reach it) and the App target now links the package; `StorePlugin`
(App target, registered in `MainViewController`) mirrors Preferences'
`get`/`set`/`remove`/`keys` and adds `clear` and a `change` event for
native writes. Text from the web layer is stored byte for byte under the
same `CapacitorStorage.tl_*` names, so upgrade and downgrade need nothing.
Two choices differ from the ADR's sketch, both to keep the web layer's
behaviour exactly as it was: `AppStore` is a lock-based class that reads
through to `UserDefaults` (no cached copy, so nothing to hydrate or go
stale; an `@Observable` main-actor facade on `AppStore.observe` comes with
the first native screen, P2-04), and `usePersisted` keeps its per-hook state
and write timing, gaining only a subscription to native changes (no
`useSyncExternalStore` rewrite). `src/lib/store.ts` is the one module that
reaches the keys; on the web and in e2e it is Preferences, and on iOS it
falls back to Preferences (same UserDefaults keys) if the plugin is ever
missing.

**P2-02c Store follow-ups** (High; from the approving review of #68, needed
before P2-04 adds the first native writer):
- N1: `usePersisted` never writes a native change back. It tracks whether
  the latest change came from the web (its setter or the initial read). That
  also covers two native writes whose renders interleave, which comparing
  text with the last native value would miss.
- N2: the kit's `AppStore` is renamed `PersistedStore`, so a file importing
  both StoreKit and TaskLockKit (the native paywall, P2-05) compiles. A test
  file imports both as a guard.
- N3: the ADR is amended in sections 2 and 5.
- N4: the `update`/`updateList` lock contract is documented.
- From the review of #69: the hook's write effect never clears the flag, so
  a second web edit made while the first one's write is pending (a child's
  effect calling the setter) is still written. Pinned by a unit test and by
  `e2e/persisted-react.spec.ts`, which runs the real hook on real React 18,
  with StrictMode on and off. P2-08 and P3-01 now depend on P2-02c too.

**P2-03 Competitive teardown.** From public sources only (App Store pages,
screenshots, reviews, articles, public videos), document the onboarding and
paywall patterns of the leading screen-time and app-blocker apps (pick four or
five from the App Store's top charts in the category): question flow,
personalization, projections ("years on your phone"), social proof, paywall
layout, trial presentation, pricing structure. Output
`docs/research/onboarding-paywall-patterns.md` with the patterns we adopt and
why. Patterns only; see AGENTS.md rule 7.

**P2-04 Native onboarding.** P2-04a defines the [flow and English copy](research/native-onboarding-plan.md) and tests the pure decisions in Vitest. P2-04b builds the SwiftUI screens and removes the replaced React onboarding. The web store keeps writing the completion flags, the first item and the Try Now lock (P2-04a2). Personalized flow based on P2-03: what distracts
you, daily screen time estimate, goal; a projection of time reclaimed; a
personal plan; Screen Time permission and app picker (keep the denied/failed
handling from #27); first locking item. Same telemetry event names as #27,
plus new step names. Replaces the React onboarding.

P2-04a2 settles the write ordering from the #69 reviews (6206494592
findings 1 and 2, and the post-merge review 6207049184 finding 1) for P2-04b.
Three orderings can occur once native writes a key the web layer also writes:
1. A web setter that runs earlier in the passive-effect flush causes one echo
   of the native value.
2. A web write already in the Store bridge lands after a native write.
3. A native change event lands between a web render and its write effect and
   drops that web edit.
P2-04b avoids all three by sending commands. `tl_onboarded`,
`tl_starter_done`, `tl_tasks`, `tl_dailies`, the focus session and
`tl_rc_attributes` keep the web layer as their only writer. See "One writer per
key" in the [plan](research/native-onboarding-plan.md#one-writer-per-key).
A later task that moves one of these keys to native must hand it over: disable
the web setter, await its in-flight `Store.set`, then write natively, and test
all three orderings.

**P2-05 Native paywall.** P2-05a defines the [layout, copy and
rules](research/native-paywall-plan.md) and tests the pure decisions in
Vitest. P2-05b builds the SwiftUI cover, moves RevenueCat configuration into
Swift and schedules the day-5 reminder. Per D3/D5. Trial timeline (today:
full access, day 5: reminder, day 7: the last trial day, billed the day after;
the safe cancellation deadline is 24 hours before the end), only for eligible users (P1-02
logic). Schedule a local notification for day 5 of the trial; cancel it if
the subscription will not renew. Parity with #27: silent cancel, Ask to Buy
pending state, double-tap guard, restore, live entitlement updates,
safe-area close button.

**P2-06 Weekly report.** P2-06a defines the [screen, copy and
rules](research/native-weekly-report-plan.md) and tests the pure decisions in
Vitest. P2-06b builds the SwiftUI cover, the day-7 flag and the hand-off to
the native paywall. Native screen: "TaskLock stopped you about N times
this week", daily chart, streak. The P1-04 count is approximate in both
directions (iOS may reuse a shield configuration without asking), so the copy
always says "about" and never "at least" or "at most". Free: totals; Premium: breakdown (D4). On day 7
after install, non-subscribers see it once with a trial offer.

**P2-07 Localization.** Reuse P1-08's glossary and translations. String
Catalogs for all native strings in en, tr, de, es, fr; no hard-coded user-facing strings; pseudo-localization check for
truncation. Draft App Store metadata (name, subtitle, keywords, description,
promo text) per locale under `docs/app-store/metadata/<locale>/`. Ali reviews
and uploads.

**P2-08 Native telemetry.** Swift equivalent of `telemetry.track()` (Aptabase
Swift SDK or its HTTP API), same event names and privacy rules, correct
debug/release flag.

Built as two pull requests, so the code and the behaviour change are reviewed
apart. **P2-08a** adds the code and changes nothing the app sends: `Telemetry`
in `TaskLockKit` (the event names, property sanitizing, the cohort buckets and
usage counters ported from `src/lib`, the once-set, the identity rules), a
PostHog client written against PostHog's capture API (the official iOS SDK
captures on its own by default and is a heavy dependency), the Aptabase SDK
behind a sink, and a bridge plugin. Both layers are held to the same fixtures
under `src/lib/__fixtures__/telemetry-*.json`. **P2-08b** is the switch the
architecture record describes (its stage table and row 7): the web
`telemetry.ts` forwards to native on a device, native emits `appLaunched` once
per process and owns `tl_telemetry_once`, `tl_install_date`, `tl_usage_stats`
and `tl_first_locking`, and the web Aptabase and PostHog providers no longer
run on a device. It also replaces that Aptabase SDK with `AptabaseClient`, a
client of Aptabase's HTTP API, because the SDK adds the OS version, the build
number and the device model to every event, which the web SDK never sent; the
app then links no analytics package at all. **P2-08c** takes the follow-ups of
that switch's review: both clients send an explicit `User-Agent` for the device
(iPhone or iPad as the web view's did, and a desktop Safari string for a Mac,
without the OS version; URLSession's default is expected to name the app and
no system, so it is replaced), PostHog's `$os` and
`$device_type` name a Mac (`Mac OS X`, `Desktop`) where P2-08b said `iOS`,
Aptabase's locale is the user's
first preferred language, and a fixture of the once-set that holds elements
which are not event names is read by both test layers.

## Phase 3: finish the migration

Base branch: `swiftui-migration`. Each screen task replaces its React
counterpart with behavior parity (the React code and its tests are the spec).
P3-04 is the task that moves the last drivers: until it, the web layer
drives every Screen Time effect, and after it native code does (ADR 0001
decision 6, one driver per effect, each moved in a commit that takes the
web one out). Like the paywall and the onboarding it is two pull requests,
the plan and its pure logic first, the build second.

| ID | Task | Depends on | pbxproj | Status | PR |
| --- | --- | --- | --- | --- | --- |
| P3-01a | Tasks tab plan and pure logic: the shell (root view controller, native tab bar, web view as a child, `Shell` plugin), the Tasks screen's parity spec from `TasksView.tsx` and `e2e/smoke.spec.ts`, the `tl_tasks` writer handover and what stays for P3-02 (the first-unlock watch, the widget drain, the onboarding, starter, notification-prompt and quickstart flags), with the pure decisions as TypeScript held by Vitest; nothing runs yet | P2-02c, P2-04b4 | no | done | #82 |
| P3-01b1 | Tasks tab, part 1: `TaskRules` in `TaskLockKit` (the task reducer, the list, lock, limit and Strict Mode helpers), held with XCTest to a fixture generated from the TypeScript; nothing runs yet | P3-01a | yes | done | #87 |
| P3-01b2 | Tasks tab, part 2: the rules hardened before native writes `tl_tasks` (repeated reorder ids ignored on both sides, `timeToMinutes` and `trim` parity, fixture edge cases from #87's review) | P3-01b1 | yes | done | #88 |
| P3-01b | Tasks tab: the shell and the native Tasks screen per P3-01a, `tl_tasks` written natively from then on; the React `TasksView` is unreachable on iOS and stays for the browser build (dev, e2e) until P3-08 | P3-01b2, P2-07a | yes | done | #91 |
| P3-02 | Dailies + habits + streaks + emergency pass; also inherits from P3-01a the widget completion drain, the first-unlock watch (after P2-05b), and `tl_onboarded`, `tl_starter_done`, `tl_notif_prompted` and the quickstart flags | P3-01b, P2-05b | yes | done | #93 |
| P3-02b | What P3-02 left web: the native routine builder over `StarterModel` (`tl_starter_done` and the landing tab, replacing the web `StarterSetup` on iOS), the first-unlock watch, and `tl_onboarded`'s writer | P3-02 | yes | done | #96 |
| P3-03 | Calendar strip, monthly heatmap, item stats | P3-02 | yes | done | #95 |
| P3-04a | Blocker tab plan and pure logic: the effects and their drivers today, the handover of every Screen Time driver to native in commit order (each step one driver per effect), the pure ports and where the Screen Time code lives, the Blocker screen's parity spec, the five keys' handover, the bridge, telemetry and the device checklist, with the pure decisions as TypeScript held by Vitest and a parity fixture for the Swift ports; no project file, no Swift | P3-02 | no | done | #97 |
| P3-04b | The build per P3-04a: `ShieldCoordinator` (one new App file: one short project-file commit), the kit ports held to `blocker-rules.json`, the native Blocker screen, and the drivers moved to native in three steps (snapshots, schedules, the switch); `tl_schedules`, `tl_focus`, `tl_focus_telemetry`, `tl_strict` and `tl_screentime_enabled` written natively from then on; the React `BlockerView` is unreachable on iOS and stays for the browser build until P3-08 | P3-04a, P3-02b | yes | done | #98 |
| P3-05 | Barcode proof (VisionKit/AVFoundation) | P3-02 | yes | done | #99 |
| P3-06 | Settings, notifications, backup/restore | P3-04b | yes | done | #102 |
| P3-07 | Motion and feel pass: springs, haptics, SF Pro Rounded, transitions | P3-06 | maybe | done | #103 |
| P3-08 | Remove Capacitor and React; update CI and README | P3-01b…P3-07 | yes | done | #105 |
| P3-09 | Full regression QA checklist + release notes | P3-08 | no | done | #106 |
| P3-10 | Light theme: one dynamic palette in the kit, Appearance setting (System/Light/Dark, default System) | P3-09 | no | done | #110 |
| P3-10b | Launch screen follows the system appearance; widget follows the app's Appearance setting | P3-10 | yes | done | #113 |
| P3-11 | Ideas from a competitor survey (patterns only, rule 7): weekly insight under the stats card; Premium gets three emergency passes a day (`tl_emergency_pass` gains an optional `uses`); Siri / Shortcuts (lock status, add a task); a Live Activity for a running focus session or pass | P3-10b | yes | done | #144 |
| P3-12 | Onboarding in full: opening with restore, attribution (`acquisition_channel`), install reason, distractions, priority, self description, age, estimate, goal, years-of-life projection, bad news and good news, facts, building beat, plan, commitment, how it works, Screen Time explainer, setup, a first schedule, a sleep lock, streaks, the first milestone, reminders, the widget, first item, Try Now; step positions move, names stay. No accounts, friends, referrals or school flow (no server) | P3-11 | no | done | #145 |
| P3-13 | More reminder kinds: a scheduled block's heads-up, start and end; a focus session's end; the emergency pass's two-minute warning; tonight's streak-at-risk and plan-tomorrow notes; a Notifications page in Settings with a switch per kind (`tl_notification_prefs`, new key) | P3-11 | yes | done | #146 |
| P3-14 | Engagement pack: milestones with a celebration sheet and a page in Settings (`tl_milestones`); a streak forecast; block statistics from the shield's counts; schedule templates (school hours among them) and suggestions; a nightly sleep lock (`tl_sleep`) shared with onboarding's sleep step; a waiting room before an emergency pass (`tl_waiting_room`); a calendar lock that arms one-shot windows for timed events (`tl_calendar`, EventKit, `tasklock.cal.*` activities) | P3-13 | yes | done | #147 |
| P3-15 | Screen time report: a DeviceActivityReport extension (`ScreenTimeReport`, bundle id `com.celikj.tasklock.ScreenTimeReport`, Family Controls only, it stores nothing; approved by Ali 2026-12-19) that shows today's or the last 7 days' screen time, a chart by hour or day, pickups, notifications and the most used apps; a Screen time page in Settings that embeds it. The numbers stay in the extension | P3-14 | yes | done | #149, #150, #151 |
| P3-16 | Onboarding in the other app's structure: 17 steps, one question or idea per screen, no reply lines; Screen Time access early, a calculating beat, what the app gives back, Premium in the middle (after the facts), then reminders, the apps (`app_selection`) and the first item. The wizards, streaks, milestone, widget guide and Try Now leave the onboarding; step positions move, names mostly stay | P3-15 | no | done | #152 |
| P3-17 | Onboarding haptics as the other app has them: the screen time estimate becomes a slider from 1 to 10 hours in half hours with a selection tick at each step (in place of the ranges); no other onboarding screen plays a haptic there, so none is added | P3-16 | no | done | #153 |
| P3-18 | Haptics matched to the other app across the app (Ali's check on a device, 2026-12-19): a light tap on every onboarding button and choice (its button styles live in a design library the analysis does not hold), on tab changes, settings pages, the app picker, restore, the waiting room and sharing; a selection tick on every switch, month paging and a dismiss-reason answer; success when the sleep lock turns on; an error buzz when a purchase or restore fails. Every prominent and secondary button in the app gives a solid impact on tap, the kind the other app's button styles (`HapticsButtonViewModifier`) play; a solid impact at 0.8, the value read from that library. Shared helper `Haptic` in the kit | P3-17 | no | in progress | |
| P3-19 | Five tabs laid out as the owner's other app lays out its own (Home, Blocks, Stats, Sleep, Profile): Today (the dailies and the to-dos, a segmented control, the dailies first and the launch tab), Blocks (the Blocker screen with the calendar lock and the waiting room, out of Settings), Stats (the weekly card and the streak freezes, the screen time report, the block stats and the milestones, out of Settings), Sleep (the sleep lock card, out of the Blocker screen) and Profile (what Settings keeps). Habits removed from the app (PostHog, 30 days: dailies 20 users, to-dos 7, habits 6): no tab, no screen, no freezes, reminders, streak or stats counted from them; `tl_habits` stays as stored, in backups and in iCloud sync, so nothing is lost | P3-18 | no | done | #156 |
| P3-20 | Three features from the other app in one PR: a scheduled block can be paused ("vacation mode") for 1 to 14 days or until turned back on, deleting a block offers the pause first, a paused block says until when with a way to turn it back on (`snoozedUntil` on the block, read leniently; the monitor holds a dated pause back through the App Group); "Prevent uninstall while blocking" in Profile (`tl_uninstall_lock`; `denyAppRemoval` on each shield store while it shields, lifted with the shield; refused off while a shield is up); a rating sheet before the App Store review request (4 to 5 stars: thanks and the system request; 1 to 3: feedback by mail to support). Events `uninstall_lock_changed`, `prerating_answered`, `prerating_dismissed` | P3-19 | no | done | #157 |
| P3-21 | A one-time streak introduction, our own design after the other app's: step one, the user presses and holds to light a flame inside a ring (a selection tick each tenth, the ring easing back if let go early, a burst and a success haptic when full, the streak counting up); step two, an end screen in one of three states (`no_streak`, `first_streak_unlocked`, `finished`) with three lines on keeping it (dailies, streak freezes, milestones). Shown once per install (`tl_streak_intro_shown`): after the check-off that starts the first streak, or at the next foreground for a user who already has one; never during the onboarding or over another cover. Telemetry `streak_intro_viewed`, `streak_intro_completed` | P3-19 | no | done | #155 |
| P3-22 | The first run in Opal 3.145's onboarding structure (its screens, order, density, button placement and feel, as the real screenshots show them; never its name, wording, images or features), in a look of this app's own that Ali chose from four dealt ones: the category's standard skeleton in the atmosphere of a dark cinema, dark in both appearances, on three new palette tokens (`house`, `houseRaised`, `houseScreen`). Twelve screens: the welcome whose tagline types itself, what you want to get done, three questions, the time you could win back this year, where you heard of us, Screen Time access, Premium (now right after access, as the reference places it: D11 amended), how locking works with a looping demo, the first locking task with the app picker, a check that the lock is real followed by a yes-or-no rating ask, reminders and the widget. A first run saves its screen (`tl_onboarding_progress`, a new key) and returns to it after a kill, never to the paywall or the lock check. The rules, the model and the screens moved into `TaskLockKit` over an `OnboardingServices` protocol. Events: names kept; `get_done`, `questions`, `first_lock_check` and `widget` as step names; one new event, `onboarding_rating_answered`; `review_prompt_requested` with a `first_lock` trigger. The String Catalog lost 195 keys of the earlier flows | P3-21 | no | done | #160 |
| P3-23 | The paywall in Opal's structure (Opal 3.145's paywall as the reference, named by this task: its pages in their order, their density, the plan card and the button placement; never its name, wording, images, prices or features), keeping every disclosure App Review and the honest trial need: a lead page with the promise, pages for what Premium gives, the plan card with its trial row, "Other plans", the start button, the fine print and the Terms, Privacy and Restore links | P3-21 | no | done | #161 |
| P3-24 | The onboarding's questions in the reference's style (Ali's screenshots of 2026-12-21): three pages, one question each, tall pill answers that turn the page on a tap; the screen time as ranges in place of the slider (its label jumped between 5 h and 5 h 30 min); the occupation picked from a list with icons in place of typing. Saved answers keep their format. Also (same day): a first run on a device that can block is asked for Screen Time access and chosen apps (a privacy note after a refusal, then it can go on without blocking; a Mac and a device where asking again cannot help are let through), and two first-run steps after the lock check, the sleep lock and "Prevent uninstall while blocking" | P3-22 | no | done | #162 |
| P3-25 | The onboarding's projection in Opal's way (Ali, 2026-12-21): years of life on the phone from the estimate over 16 waking hours, then the years the app can win back (30%), little text | P3-24 | no | done | #163 |
| P3-26 | More contrast in light mode (Ali, 2026-12-24: the app and its store pictures look white and pale): a darker page under the white cards, darker secondary text and status colours, empty marks and controls that show, chart labels at 11 points; dark mode keeps its colours but for lighter secondary text. The Screenshots workflow also draws the app's own screens with nothing around them, in both appearances, for the store set | P3-25 | no | done | #174 |
| P3-27 | Asked by Ali on 2026-12-24, for 1.2.0: the paywall's pages move with the finger and each picture plays once, nothing overlaps or is cut on a small iPhone, the unavailable button reads; its first screen says how the free plan differs; "Prevent uninstall while blocking" is Premium's; a slide on the tab bar keeps following the finger above or below the bar; the app's own icon set (Phosphor) in place of most SF Symbols | P3-26 | no | done | #176 |
| P3-28 | Asked by Ali on 2026-12-24, for 1.2.0: the tab bar's highlight follows the finger point by point (it used to jump from tab to tab with a spring, which felt like dropped frames), only the pill is redrawn while the finger moves, and the app may animate at 120 Hz on iPhones that have it (`CADisableMinimumFrameDurationOnPhone`) | P3-27 | no | done | #179 |
| P3-29 | For 1.2.1: hear when the lock fails or the app crashes. Three events: a schedule iOS refused (`lock_schedule_failed`), a shield that is not what it should be when the app comes to the front (`lock_out_of_step`), and crashes as iOS's MetricKit reports them (`app_crashed`); no SDK, no text, no app names | P3-28 | no | done | #180 |
| P3-30 | `first_shield_applied` for new installs (asked by Ali, 2026-12-27): only 1 of 16 store installs that set up a lock on 1.1 sent it, though at least 6 of the others had a lock that went up and came off. It is now reported whenever a sync finds the main selection shielded, whoever raised the shield | P3-08 | no | done | #181 |
| P3-31 | Checking off a to-do on the Today list is animated (asked by Ali, 2026-12-28): the check lands with a small overshoot, the row holds its place for 0.2 s, then moves to the done rows while the ring finishes with it (0.4 s in all, a plain change under Reduce Motion). Motion measured from Open UI's recordings 1790716866, 1234517672 and 1341175694 | P3-28 | no | done | #182 |
| P3-32 | Motion after P3-31 (asked by Ali, 2026-12-28; the paywall left out on purpose): the unlock card waits for the row and its padlock opens; the Dailies rows get the same check, and their bar fills in the ring's 0.4 s; a growing streak rolls its number; a new item rises out of the add form; the milestone and rating sheets keep still under Reduce Motion | P3-31 | no | done | #184 |
| P3-33 | CI that finishes faster (asked by Ali, 2026-12-27), with every test and check kept: one run per push to a PR in place of two, the simulator booted once for all the test runs, the Release compile beside the tests, the script suites on Ubuntu | P3-08 | no | done | #183 |
| P3-34 | No comments in code (asked by Ali, 2026-12-28): all of them removed from the Swift and script files, and a lint that fails on a new one (`npm run lint`, part of `npm test`). The workflows and `scripts/asc-*.rb` keep theirs: agents may not edit those files | P3-32 | no | done | #185 |
| P3-35 | One Today list and a simpler Blocks tab (design B, chosen by Ali, 2026-12-28): the to-dos and the dailies share one list ordered by what unlocks the apps, one row, a header with the padlock and a line of light; Blocks shows the state first and keeps its rules on a page. `TasksScreen.swift` moves from the App target to the kit as `TodayScreen.swift`, so the tests can draw it | P3-34 | yes | done | #186 |
| P3-36 | The first run's access screen, Skip and the paywall's first screen (asked by Ali, 2026-12-28): the drawing of Apple's dialog points at Continue on the left instead of Don't Allow on the right, with the three privacy points under it before the ask; Skip passes the questions but stops at Screen Time access; where the App Store confirms a free trial, the paywall's first screen shows its days, the reminder, the date and price it bills, and the start button | P3-34 | no | in review | #189 |
| P3-37 | The padlock is a character, Peek (chosen by Ali, 2026-12-28): a small light waits behind the keyhole, comes closer as the day's items are done and jumps out when the apps open; a bolt under Strict Mode, asleep on the Sleep tab. It replaces the plain padlock wherever it was drawn | P3-35 | no | done | #190 |
| P3-38 | Peek everywhere (Ali, 2026-12-28): on the Home Screen widget and the block screen, ducks when it is touched, and wears a scarf, a beanie or a crown for a 7, 30 or 100 day streak, and is the app icon | P3-37 | no | done | #191 |
| P3-39 | What the first design review left (asked by Ali, 2026-12-28): the yearly plan's real saving is back on its card; once the day's locks are open, Today asks what unlocks the apps tomorrow and writes a locking to-do for that day; touch targets of 44 points; the first run ends on what is locked and what opens it, with the widget's steps in a card below. The first run's steps fade one after the other under a header that stays (his recording of build 33: an empty frame at each tap, questions printed over each other, a closing screen gone before its sheet) | P3-36, P3-37 | no | in review | #189 |
| P3-41 | Touch and motion feel, from a review against Apple's fluid interface talks (asked by Ali, 2026-12-28): rows and toasts follow the finger and its speed, a press is not felt when it turns into a scroll, the unlock card grows out of the header's padlock, the waiting room says "Breathe out" again, and Reduce Motion fades instead of cutting | P3-39 | no | done | #193 |
| P3-42 | Three small things left on the tabs (asked by Ali, 2026-12-28): a to-do on Today is held and dragged into its place, Blocks shows the same line of light as Today, and the streak screen's ring is drawn in step with the display | P3-41 | no | done | #194 |
| P3-43 | Peek on the paywall too (Ali, 2026-12-28): the centrepiece, the plan page, the block screen page and the reminder's banner still drew the plain padlock | P3-38 | no | done | #194 |
| P3-44 | No orange light (Ali, 2026-12-28): the beam and halos on the first run and the paywall, the glow under the progress line and the streak's burst are gone; the grounds are flat and Peek is the only light | P3-43 | no | done | #194 |
| P3-45 | The app pile behind Peek on the welcome screen and the paywall, and a shorter line under the welcome title (chosen by Ali from four, 2026-12-28) | P3-44 | no | done | #194 |
| P3-46 | Three tabs (chosen by Ali, 2026-12-28): Today, Blocks and Progress; sleep moves into Blocks, the profile opens from Peek top right, "Get Premium" beside it for the free plan, the plus by the tab bar, a large header and plain rows on Today | P3-45 | no | done | #195 |
| P3-47 | Our own app list panel (asked by Ali from Opal, 2026-12-28): the chosen apps with a cross on each, the ones picked before to add with a tap, and Apple's list inside the same sheet | P3-46 | no | done | #195 |
| P3-48 | Blocks shows the locked apps' icons and six tiles; Progress shows cards (chosen by Ali, 2026-12-28) | P3-46 | no | done | #195 |
| P3-49 | Cherry instead of orange (chosen by Ali from drawings, 2026-12-28): a warm black dark theme, a cool stone light one, cherry glass for the locked card in dark, amber for errors, a new icon, launch screen, widget and default block screen | P3-48 | no | done | #196 |
| P3-50 | The bottom bar from scratch after Apple's fluid interface talks (asked by Ali, 2026-12-28): floating glass, answers on touch-down, follows the finger, shrinks while the page scrolls away | P3-49 | no | done | #196 |
| P3-51 | Screen time card on Progress (chosen by Ali from four, 2026-12-28): today, the week as bars and the three most used apps, on cards with a hairline edge. Locked apps are marked: the report extension got the App Group entitlement (approved by Ali, 2026-12-29) | P3-50 | no | done | #197 |
| P3-52 | The waits (asked by Ali, 2026-12-29): the Screen time page keeps both periods open and shows a sketch until the report draws, with whole hours on its axis; the Progress card has a sketch too, and the tab is loaded after launch and kept, so the card no longer loads on every visit; the Screen Time access step says what is happening while iOS gets its window ready (chosen by Ali from two), and `answer_ms` measures the wait after the answer | P3-51 | no | done | #198 |
| P3-53 | Store screenshots for 1.3 (chosen by Ali from drawings, 2026-12-29): flat colors, Peek large on the phone in shots 1, 4 and 5, and cards that match 1.3's screens, in five languages and four sizes | P3-49 | no | in review | #200 |
| P3-54 | Harder to undo (asked by Ali, 2026-12-30, after a look at Opal): a running scheduled block, focus session, sleep lock or the lock's switch ends early only after a wait, 15 seconds and longer each time that day; under Strict Mode not at all; the sleep lock has two levels, Wind down (ends after the wait) and All night (holds until wake-up); a guide to the Screen Time passcode in Profile and on the Strict Mode page. Ways out that always stay: the emergency pass, now offered during a scheduled block too, and a block longer than 23 hours is never held | P3-52 | no | in review | #201 |
| P3-55 | The audit before 1.3 (asked by Ali, 2026-12-30: every finding goes into 1.3, the later ones too): locks and passes that hold at the right time with the app closed, Strict Mode's gaps, data after a restart and a failed read, sync history, the day-7 and first-unlock offers, the first run without an answer from Screen Time, screens, purchases, reminders, texts in every language, the store pages, the privacy policy, telemetry and this checklist | P3-54 | no | done | #206 to #220 together; #221 (RevenueCat SDK) and the choices #222 to #225 on their own |
| P3-56 | The first run lets the user check a task off by hand before Screen Time access is asked for (asked by Ali, 2026-12-31, with Open UI as the reference): how locking works moves in front of the access step, its looping demo becomes a task to swipe or tap, and the apps open | P3-55 | no | done | #230 |
| P3-57 | The first check-off on Today: until anything was ever checked off, the first locking row says how and shows the swipe; the check's ring fills with the finger on every row (asked by Ali, 2026-12-31, with Open UI as the reference) | P3-55 | no | done | #231 |
| P3-58 | Tomorrow's lock in one swipe: the card on Today offers up to three to-dos, from what was finished last, to swipe right or tap; Peek closes up for the night and Undo takes it back (asked by Ali, 2026-12-31, with Open UI as the reference) | P3-55 | no | done | #232 |
| P3-59 | New users start with the trial (asked by Ali, 2026-12-31): from 1.3 new installs are split by RevenueCat between the free plan and none, 50/50; earlier users keep the free plan; an off switch and the group on every event ([paywall test](paywall-test.md)) | P3-55 | yes | in review | #235 |
| P3-61 | A Christmas hat for Peek (asked by Ali, 2026-12-31): earned for good by opening the app in January, worn all January in the app, the widget and the block screen, and by choice after it | P3-38 | no | done | #234 |
| P3-62 | The screens that ignored a swipe close with one (asked by Ali, 2026-12-31): the paywall, the weekly report, the barcode scanner and the replayed intro were full screen with a cross or no way out; they are sheets now and a pull down does what the cross does. The first run, the waiting rooms and the streak introduction stay | P3-55 | no | done | #237 |
| P3-63 | "Open Steadlock" on the block screen (asked by Ali, 2026-12-31, after Opal's): the main button opens the app on Today, a second one closes the blocked app. A new Shield Action extension (`ShieldActions`, bundle id `com.celikj.tasklock.ShieldActions`, Family Controls and the App Group). iOS 26.5 opens the app itself (`openParentalControlsApp`); before it the button sends a notification that opens the app when tapped, and where notifications are off there is only "Close app", as before. No button changes a lock | P1-03 | yes | in review | #238 |
| P3-64 | The Screen time page (reported by Ali, 2027-01-01) and Apple's app list (found with it) go back with a swipe from the left edge: both are drawn by another process that took every touch, so the app keeps a strip of 20 points at the edge | P3-62 | no | done | #239 |
| P3-65 | Confirmations open at the button that asks (reported by Ali, 2027-01-01): "Reset app data" asked near the top of the page, far from its row, and so did the import, Strict Mode, the emergency pass and the deletion of a schedule; on the iPad "Export data" opened in the middle of the screen | P3-64 | no | done | #241 |
| P3-66 | Export and import answer (found while testing P3-65, 2027-01-01): iOS opens the share sheet and the file picker a moment after it is asked, the app took that for a refusal, said the export had failed and ignored the picked file | P3-65 | no | done | #242 |
| P3-67 | The delete question from the edit form on Today opens at the form's trash (found while testing P3-65, 2027-01-01): the form closed first, and on iOS 26 the question pointed at the item above | P3-65 | no | done | #243 |
| P3-68 | The star window in the house's look (asked by Ali, 2027-01-01, who chose it from three drawings): Peek's face follows the stars, a word says what they mean, and the sheet is as tall as what it holds. The flow is the same. Its last step no longer thanks for a rating: iOS never says whether its prompt showed, and in TestFlight it never shows | P3-20 | no | done | #246 |
| P3-69 | The tracking prompt moves into the setup (asked by Ali, 2027-01-01, after seeing where other apps ask): right after "Where did you hear about us", or when the setup closes for whoever skipped it, instead of after the first unlocked day. Only in builds made with Tenjin's key | - | no | done | #247 |
| P3-70 | A better calendar lock, offered in the setup (asked by Ali, 2027-01-02): it looks seven days ahead instead of two, and the monitor extension arms the next events while the app stays closed; the page names the events and a tap leaves one out; free events and those over 12 hours don't lock; the block screen and the Blocks card say that an event holds the lock; ending it early waits, and Strict Mode refuses, as for the other locks; a setup step after the sleep lock for people with classes or a job | P3-14 | no | done | #254 |

P3-08 is the point of no return: it needs `Verdict: APPROVE` from a reviewer
**and** Ali's explicit go-ahead in the PR before merging, even into
`swiftui-migration`. Merging `swiftui-migration` into `main` is Ali's call.
App Store screenshots can no longer be generated from this repository:
`screenshots.yml`, the only generator (it rendered the web app with
Playwright), went with the web layer. If screenshots ever need
regenerating, that is a new task (a simulator-driven one; there is no web
build to render).

**P3-04 Blocker tab and the drivers.** P3-04a is the
[plan](research/native-blocker-plan.md); its pure decisions are
`src/lib/blockerActions.ts` and `src/lib/nativeBlockerPlan.ts` (Vitest),
and `src/lib/__fixtures__/blocker-rules.json`, which `scripts/gen-fixtures.mjs`
writes from them and from `shieldSync.ts` and `focusSessions.ts`, is what
the Swift ports of P3-04b are held to. P3-04b builds in five commits: the
kit ports and the native Blocker screen; `ShieldCoordinator`, the plugin's
shield and schedule bodies moved as they are (the one project-file entry);
then three handovers, each one commit in which the web effect goes off on a
device and native starts: the widget and shield snapshots (which the record
credited to P3-02 and which are still the web's), the midnight, timed and
scheduled-block registrations, and the switch, which takes every effect that
writes a shield store, the five keys' writers and the screen together, since
splitting them is the two-drivers risk. P3-04b bases on P3-02b (#96), which
changes the same onboarding bridge and plugin. The plan's section 10 is
the device checklist; a mistake here can lock users out or leave them
unblocked, so nothing is called verified that Ali has not checked.

## Risk tiers and models

Whoever starts a session (Ali, or an orchestrating agent) picks the model by
the task's tier. Agents cannot switch their own model; if you notice you were
started on a lighter model than your task's tier, say so in the Handoff and
keep the work conservative.

| Tier | Builder | Reviewer | Tasks |
| --- | --- | --- | --- |
| Low | Sonnet | Sonnet | P1-07, P1-01, P1-09, P1-13b, P1-15, P2-02d, P2-03, P2-04a, P2-07a, P2-07b, P3-09 |
| Low (Codex) | Codex | Sonnet | P1-08a, P1-08b |
| Medium | Opus | Sonnet (Opus for P1-17, P2-05a and P2-06a) | P1-00, P1-02, P1-03, P1-11, P1-12, P1-13, P1-17, P2-01, P2-05a, P2-06a, P2-06b, P3-01a, P3-03, P3-05, P3-07 |
| High | Opus | Opus | P1-04, P1-05, P1-06, P1-10, P1-14, P1-16, P2-00, P2-02a, P2-02b, P2-02c, P2-08a, P2-08b, P2-08c, P2-04a2, P2-04b1, P2-04b2, P2-04b3, P2-04b4, P2-05b1, P2-05b2, P2-05b, P3-01b1, P3-01b2, P3-01b, P3-02, P3-02b, P3-04a, P3-04b, P3-06, P3-08, #81, #100 |

A number with a `#` is a merged pull request that has no roadmap row. Each
entry added here takes its tier from its own pull request's body: P3-02b,
#81 and #100 say an Opus review, which is High. The bodies of #92, #101 and
#104 name no tier, so they are not placed here.

High means a mistake can lock users out of their apps, leave apps
unblocked, charge or mis-bill someone, or lose data: Screen Time and shield
logic, purchases, persistence and migrations, and removing Capacitor. A
review that finds a task touches any of these upgrades it to High; a PR may
also ask for a High review in its Handoff.
