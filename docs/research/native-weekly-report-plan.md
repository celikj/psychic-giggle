# Native weekly report plan

One screen, two ways in, three sources. The weekly report says how many times the app stopped the user this week, shows the week day by day (Premium, decision D4), the best streak and what got done, and from day 7 after install (through day 13, once) offers the free trial to users without a subscription. It is a native cover over the app: over the Capacitor view controller when this plan was written, over the native shell since P3-01b ([ADR 0001](../adr/0001-swiftui-migration.md), stage 6): SwiftUI, presented by `NativeRouter`, reading the P1-04 counter from the App Group itself. The React app has no such screen: its Settings "This Week" card is the spec for the tiles, and this plan is the spec for everything else.

Amended by P2-06b (#94), where the build differs from what was planned; each place says so: the view and its model live in `TaskLockKit` rather than the App target (the working protocol, ADR 0001 section 6); a sheet of the web layer holds the day-7 report back like a cover; the report's paywall is presented by the report cover itself and announced to the web layer with the shell's `paywall` event; and the review prompt is told of the report by a `weeklyReport` event.

The decisions live in [`src/lib/nativeWeeklyReportPlan.ts`](../../src/lib/nativeWeeklyReportPlan.ts), held by its Vitest file. P2-06b ports them into `TaskLockKit` with the same cases as XCTest, then builds the screen. From the [P2-03 research](onboarding-paywall-patterns.md): one big number, measured and estimated labelled, and the first report as the trial beat, with the report itself available from the first week for everyone and the offer only from day 7 (through day 13, once), with its own `source` on `paywall_viewed`.

## What the counter holds (P1-04)

`BlockedAttempts` in `ios/App/Shared/TaskLockShared.swift`, App Group key `tasklock.blockedAttempts` (not a `tl_` key). Only the shield extension writes it: each time iOS asks it for a configuration, after the configuration is built, with no argument, so no app name or token is ever stored.

- Format `v: 1`: `{ "days": { "YYYY-MM-DD": count }, "rawDays": { ... }, "lastCountedAt": ms, "v": 1 }`. `days` counts attempts after the merge window (configuration requests closer than 5 seconds count as one block screen). `rawDays` counts every request and is diagnostic only. The report reads `days` and never `rawDays`.
- A day is a local calendar day in the device's current time zone at the moment of the request (`TaskLockShared.localDateString`), the same keys the web layer writes. A later change of zone keys later days in the new zone; past keys do not move.
- History is 14 days. Older days are dropped when the next attempt is recorded, so a quiet record can still hold older keys.
- The record never resets as a whole. A corrupt record starts over at the next attempt. A record written by a newer build is left alone and nothing is counted, and the app then reads no record. Deleting the app deletes it; "Clear data" does not (it removes `tl_` keys only).
- A day with no block screen has no entry. The report cannot tell "no attempt" from "not counted", and its copy never tries.
- The count is approximate in both directions: iOS may ask for a configuration more than once per block screen, and may reuse one without asking, so some block screens are never seen.

The cover reads `TaskLockShared.loadBlockedAttempts()` (nil is an empty week) and decodes through `BlockedAttempts.read`, which clamps counts. The web reader's rules, which the TypeScript module applies through `parseBlockedAttempts`, are the same: a malformed entry is dropped, a count is floored and clamped to 0…1,000,000.

## "This week"

The last seven local calendar days, today included, oldest first: `computeLast7Days`, the window the Settings card (`computeWeeklyStats`) and `blockedAttemptTotals` already share. The app has no week start setting, so the report takes the app's own definition. It is neither the ISO week (Monday) nor the US week (Sunday), and it reads the same on a device whose calendar week starts on another day. `isoWeek` is the cohort label of telemetry and never user-facing text. The completions tiles count the same seven days, so one definition of "this week" is on the whole screen.

Consequences: today is always a partial day (it is not over); on the install's first days the window reaches back before the install, where every day is zero; and a report opened on any day has a full window behind it once the install is a week old. About the block-screen count the report never says "7 days" or "all week", only "this week".

## The screen, part by part

Top to bottom, in a scrollable cover over the app background. A safe-area close button (label `weekly_report.close`) is on every presentation. `{appName}` is P1-07's display name.

**Title.** `weekly_report.title`.

**Headline.** `{appName} stopped you about {N} times this week.` N is the sum of the counted block screens of the seven days (`weekCount`, the sum of the bars). Zero gets its own sentence, `weekly_report.headline_zero`, and 1 uses the singular variant. Under it, always, `weekly_report.count_note` says what is counted and that the number can be higher or lower.

**The chart.** One bar per day of the window, oldest to newest, each the merged count of that local day. A day with no entry is a zero bar. The tallest bar of the week is full height; a non-zero count never gets less than a minimum visible height; a zero day is a flat mark at the baseline, never a bar with a value. Values sit above the bars; the label under each bar is the locale calendar's weekday symbol; the last bar is highlighted and labelled `weekly_report.chart.today`, with `weekly_report.chart.today_note` under the chart. VoiceOver reads each bar as `weekly_report.chart.value` (today: `weekly_report.chart.today_value`), and a zero bar as `weekly_report.chart.none`.

The chart is the per-day weekly breakdown, which D4 makes Premium. `hasPremiumExtras(isPremium)` decides in one place:

- Premium: the chart as above.
- Free: the same bars, blurred, with no value shown or read, under `weekly_report.breakdown.title` and `weekly_report.breakdown.body`, and a `weekly_report.breakdown.cta` button. The teaser is the user's own data out of focus, never invented bars.

With no data the chart shows seven stubs under the zero sentence; nothing says "no data", since nothing is wrong. With little data, a single day with a count gets one minimal bar with its value and the rest stubs.

**The tiles.** Three, as the Settings card has them: `weekly_report.tiles.streak` with `weekly_report.tiles.streak_value`, `weekly_report.tiles.done` (`completions.total`), and `weekly_report.tiles.active_days` with `weekly_report.tiles.active_days_value` (`completions.activeDays` of 7). These are exact counts of the app's own records and carry no "about".

**The streak.** The best current streak across all dailies and habits, in days: the highest of `computeDailyStreak` and `computeHabitStreak` over the items, the number the shield shows as the current streak and the stats card calls "Best streak". Frozen days keep it, a day the item is not due is skipped, and today counts when done but never breaks it. It is not the per-item longest streak of a calendar month (`monthlyStats`). At zero the tile is omitted: the screen never shows a "0 day" streak.

**The offer block (day 7, free users only).** `weekly_report.offer.body`, then one button, then `weekly_report.not_now`:

- `free_trial`: the button `weekly_report.offer.trial_cta`, and directly under it the line from the paywall (`offerCopy`), of the form "7 days free, then <billed amount>". The paywall already guarantees that a trial is never stated without the amount billed after it (guideline 3.1.2(c)); the report reuses its line, so the same holds here. The billed amount is set in type at least as large and as opaque as the button's words, on every device size.
- `plans`: the button `weekly_report.offer.plans_cta` and no line. Nobody is promised a trial.

A Premium user's report has no offer block. A report opened from Settings has none either: its only way to the paywall is the teaser's button.

## Keeping the count honest

- Every sentence that carries the block-screen count says "about". No string bounds it or claims precision: "at least", "at most", "over", "under", "more than", "less than", "nearly", "almost", "exactly", "up to", "only" and "just" do not occur in the copy. A test holds both rules.
- 0: "No blocked attempts were counted this week." Never "about 0 times", which would read as a measurement, and never a claim that the app did not stop the user, since a block screen can go uncounted.
- 1: "{appName} stopped you about 1 time this week." 2: "{appName} stopped you about 2 times this week." The plural variants of one key cover both; "about once" and "about twice" would need a second dimension a String Catalog's plural classes cannot express, and they are no more honest.
- Large counts: the integer in the locale's number format, "about 1,234 times this week". It is never rounded again ("1.2k"): the integer is already approximate, and rounding it would blur it further for nothing.
- A partial day: today's counts so far are in N and in its bar. The headline does not say "so far", because the week never is anything else; the chart's note says today is not finished.
- A week with missing days: a day without an entry is a zero bar and adds nothing to N. The copy never says "every day" or "all week". The count note covers what was not counted. No readable record at all (none yet, corrupt, or written by a newer build) is the empty week: the zero sentence, seven stubs, the tiles, and on day 7 the offer unchanged.
- One number everywhere: N equals `blockedAttemptTotals().week` for the same record, so the report and any other reader of the count agree (parity test).

## The day-7 report

Rules, in the order the code checks them (`day7ReportBlockedBy` returns the first that applies, or nothing when the report is due):

1. **Days 7 to 13 after the install date, by the install-date rule** (Ali's decision on #75, option b). `daysBetween(installDate, today)` from 7 through 13 (`DAY7_REPORT_DAY`, `DAY7_REPORT_LAST_DAY`), whole local days, the function behind `days_since_install`, where `0` is the install day. `installDate` is the stored `tl_install_date`: a recorded day, `pre` (an install older than the build that started recording) or `unknown`. Only a recorded day reaches the window; day 6 and day 14 do not, and neither does day 30.
2. **Once per install.** The persisted flag (below) is not set.
3. **Without a subscription.** The entitlement is known and the user is not Premium. A trial counts as Premium. Not known yet: wait for rule 5's next run.
4. **Nothing else on screen.** No onboarding cover (the intro or the routine builder, a replay included) and no paywall. Amended by P2-06b: no sheet of the web layer either (the shell's `webFront`, P3-01b: the React intro, the starter questions, the dismiss-reason question), and no cover of the router at all, a report included; the app also waits while the shell presents something of its own that is none of these (Apple's app picker). Each is a moment.
5. **When.** The app runs the check each time it comes to the foreground (a cold start, a return from the background) once the persisted state is read and the entitlement is known. Rules 1 and 2 are final for the day; rules 3 and 4 are moments, so the report waits for the next foreground. If day 13 ends without a chance, the report is not shown.
6. **Who, regardless of the trial.** Eligibility for the introductory offer (P1-02: `eligible`, `ineligible`, `unknown`) plays no part in who sees the report. It decides the button only: `eligible` and a plan with a free trial give `free_trial`; `ineligible`, `unknown` and not-checked-yet give `plans`, because a trial RevenueCat has not confirmed must never be promised.

When all hold: store the flag, present the cover, send the event. One call returns all of it (`day7WeeklyReport`).

**The flag.** Key `tl_day7_report_shown`, in the `tl_` family, written by native code only. Value: JSON `true`. Written immediately before the cover is presented, never removed and never written for a report opened from Settings. Absent, `false`, `null` or unreadable reads as not shown. "Clear data" removes it with every `tl_` key and re-dates the install, so "once per install" holds by the app's own definition of an install. If a write were ever lost, the window bounds the damage to day 13. P2-06b adds the `StoredKey` case, the Swift model and the fixtures, as AGENTS.md requires. Built in P2-06b as `Day7ReportShown` in `TaskLockKit` (the reader and the write), the second native-only key of `src/lib/storedFixtures.test.ts` after `tl_trial_reminder`, with `parseDay7ReportShown` in the TypeScript module as the reference reader its fixture is held to; absent in the data of both earlier releases, it reads as not shown there.

**Why days 7 to 13.** "The first foreground on or after day 7" would reach every existing free install with a recorded date at its next launch once this build ships: a proactive offer to the whole free base, no longer a day-7 moment. An exact day misses users who don't open the app on day 7. The window (Ali's choice, option b) reaches them while keeping the offer inside the first two weeks: after an update only installs at most 13 days old can get it, once.

**How the offer opens the paywall.** The existing native paywall (P2-05b), presented with `{ source: 'weekly_report', trigger: 'proactive' }`. `weekly_report` is a new value of the existing `source` property; `proactive` is the existing value for an offer the app made on its own, as the first-unlock offer (D11) uses. A report opened from Settings presents it with `{ source: 'weekly_report', trigger: 'user' }` when "See Premium" is tapped: the user came for it. There is no purchase path on the report itself: prices, the trial terms, restore and the purchase sheet stay on the paywall. Amended by P2-06b: the report cover presents the paywall itself, over itself (`PaywallPresenter.presentOverReport`), so the report stays under it and is back when the paywall closes, showing Premium at once if that arrived; and the web layer is told of that paywall with the shell's `paywall` event (`ShellPlugin.paywallOpened`/`paywallClosed`), as it is of the Tasks tab's, so its two rules below hold for it.

**Rules that follow for P2-06b.**

- A paywall opened from the day-7 report never asks the dismiss-reason question. The report was unasked for, and an unasked question after an unasked paywall is the third interruption in a row: the reason P1-17 keeps the question away from the first-unlock offer. Port `shouldAskDismissReason` with the rule "no question after a `proactive` paywall", which is the same set as today and covers this one; a `user`-triggered paywall from a self-opened report keeps the question. Built in P2-06b: the rule reads the `trigger` (`src/lib/dismissReason.ts`), where it used to read `source === 'first_unlock'`.
- The review prompt stays quiet for its usual window after the day-7 report or its paywall closes, as after a paywall (P1-17). Amended by P2-06b: the web layer cannot see the cover, so the shell tells it with a `weeklyReport` event (`{ phase: 'open' }` once the cover is there, `{ phase: 'close' }` as it goes), mirrored by `useNativeWeeklyReport` into `useReviewPrompt`'s `paywallOpen`, as the Tasks tab's paywall is.
- One cover at a time. In the day 7 to 13 window the report and the first-unlock paywall can both be due; `NativeRouter` presents one, and the first-unlock offer stays due, because its flag is written only once it opens. Amended by P2-06b: that was not quite so while the offer was the web watch's. The first-unlock flag was stored when `usePaywall.show` answered true, which on a device means the cover was asked for, not that it appeared; a refusal by the router (the report was the cover up) spent the offer unseen. P2-06b found this and closed it in the web hook; P3-02b (#96) then moved the offer to a native watch, `FirstUnlockWatch`, which writes the flag only once its cover is on screen, and the web hook's change was dropped when #96 was merged into #94. On a device the web hook does nothing from #96 on, and in a browser no cover is refused, so the rule holds by the native watch alone.

## Telemetry

Existing names and property values only, except the one value and the one event marked new. No event when the day-7 check says no: there is nothing to count, and `plan` on every event already says who is a subscriber.

| Moment | Event | Properties |
| --- | --- | --- |
| The report appears, either way it was opened | `weekly_report_viewed` (new, P2-06b) | `trigger`: `day7` or `user`. `attempts`: the headline's N as a bucket, `0`, `1-2`, `3-5`, `6-10`, `11-20`, `21+` (`bucketWeeklyAttempts`). `offer`: `free_trial`, `plans`, `teaser` or `none`. |
| The offer's button or "See Premium" is tapped | `paywall_viewed` (existing) | `source`: `weekly_report` (new value). `trigger`: `proactive` (day 7) or `user`. The paywall's own `throttled`, `session_views` and `item_type` as ever. |
| What follows on the paywall | `paywall_dismissed`, `purchase_started`, `trial_started`, `purchase_completed`, `purchase_cancelled`, `purchase_pending`, `purchase_failed` (existing, sent by the paywall) | unchanged |

The report sends `weekly_report_viewed` each time it appears, like `paywall_viewed`, so the day-7 report is a funnel step: `weekly_report_viewed` with `trigger = day7`, then `paywall_viewed` with `source = weekly_report`, then `trial_started`. No existing event fits a report view, and none is bent to fit. The raw count, the day keys and the streak are never sent; `attempts` is a bucket.

P2-06b adds the event and its bucket through the single entry point in both layers: `TelemetryEvent` in `TaskLockKit` and the TypeScript union, the shared fixture `telemetry-events.json`, the bucket next to the other buckets (`telemetryBuckets.ts`, `TelemetryBuckets.swift`, `telemetry-buckets.json`), and the rows in `docs/telemetry.md`, together with the new `source` value. P2-06a added none of it; P2-06b (#94) added all of it.

## English source copy

`WEEKLY_REPORT_COPY` in the TypeScript module is the source; this table mirrors it and a test holds the two together. Keys are the source for P2-07's String Catalog. Text in braces is a format argument. Resolve `{appName}` using P1-07's `AppBrand.displayName` in Swift and `APP_DISPLAY_NAME` for web parity. Use locale-aware formatting for `{count}` and the locale calendar for weekday names. `one` and `other` are the plural variants of one key. Keep "Premium" untranslated (glossary).

Amended by P2-06b: the catalog has these keys in en, tr, de, es and fr, written by `scripts/sync-native-strings.mjs` from `scripts/native-strings/weekly-report.json` (the English by catalog key, with `notNow` as `not_now` and the other names in snake_case); `WeeklyReportText` in `TaskLockKit` holds the same English as its fallback and fills the catalog's positional placeholders in the English order, so a translation may reorder them; `weeklyReportCopyParity.test.ts` and `WeeklyReportTextTests` hold the four places together.

| Key | English |
| --- | --- |
| `weekly_report.title` | Your week |
| `weekly_report.close` | Close |
| `weekly_report.not_now` | Not now |
| `weekly_report.headline` (one) | {appName} stopped you about {count} time this week. |
| `weekly_report.headline` (other) | {appName} stopped you about {count} times this week. |
| `weekly_report.headline_zero` | No blocked attempts were counted this week. |
| `weekly_report.count_note` | {appName} counts each block screen it shows, but iOS doesn't report every one. The real number can be higher or lower. |
| `weekly_report.chart.title` | Stopped per day |
| `weekly_report.chart.today` | Today |
| `weekly_report.chart.today_note` | Today isn't finished yet, so its bar can still grow. |
| `weekly_report.chart.value` (one) | {weekday}: about {count} time |
| `weekly_report.chart.value` (other) | {weekday}: about {count} times |
| `weekly_report.chart.today_value` (one) | Today so far: about {count} time |
| `weekly_report.chart.today_value` (other) | Today so far: about {count} times |
| `weekly_report.chart.none` | {weekday}: none counted |
| `weekly_report.breakdown.title` | Day by day |
| `weekly_report.breakdown.body` | Premium shows how often each day stopped you. |
| `weekly_report.breakdown.cta` | See Premium |
| `weekly_report.tiles.streak` | Best streak |
| `weekly_report.tiles.streak_value` (one) | {count} day |
| `weekly_report.tiles.streak_value` (other) | {count} days |
| `weekly_report.tiles.done` | Done this week |
| `weekly_report.tiles.active_days` | Active days |
| `weekly_report.tiles.active_days_value` | {count}/7 |
| `weekly_report.offer.body` | Premium also unlocks unlimited locking to-dos and dailies, your day-by-day breakdown and 3 streak freezes a month. |
| `weekly_report.offer.trial_cta` | Start free trial |
| `weekly_report.offer.plans_cta` | See Premium plans |

The line under the trial button is not catalog copy: it is the paywall's `offerNote` for the plan with the free trial, from `offerCopy`, and exists only when RevenueCat reports `eligible`.

## What P2-06b builds

Amended by P2-06b (#94). This was written as needing the Xcode project file, hence its own task after P2-05b. Under the working protocol (ADR 0001, section 6) it needed none: the view and its model went into `TaskLockKit`, the wiring into existing App-target files (`ShellPlugin.swift`, `AppDelegate.swift`), and the tests at the end of an existing test file.

1. **The port.** `WeeklyReportRules` in `TaskLockKit`: the week, the report, the offer, the paywall request, the event's properties, the day-7 rule and the composed call. It needs `computeLast7Days`, `computeWeeklyStats`, `computeDailyStreak`, `computeHabitStreak` and `bestCurrentStreak` from `storeLogic.ts` and `shieldSnapshot.ts`, whatever no earlier task had ported by then (P3-02's `ItemRules.swift`, taken as it is from #93, holds the streaks); `daysBetween` is already `TelemetryBuckets.daysBetween`. `WeeklyReportRulesTests`, one XCTest per Vitest case, held to the same `weekly-report.json` fixture; it lives at the end of `PaywallRulesTests.swift`, the test file closest by topic, since the protocol rules out a new test file.
2. **The flag.** `StoredKey.day7ReportShown` (`tl_day7_report_shown`), its model and reader (only `true` counts), a fixture of the written value and one of the old format where the key is absent (the data of the 1.0 and 1.1 releases, `preferences-1.0.json` and `preferences-1.1.json`). `storedFixtures.test.ts` requires every key the Swift package lists to be named by a non-test TypeScript file too; P2-05b meets the same constraint with its native-only `tl_trial_reminder`, and P2-06b follows its answer as the second native-only key.
3. **The screen.** `WeeklyReportView` in `TaskLockKit` (amended: the App target was planned), a `.fullScreen` cover through `NativeRouter`, never waiting for the web view. The parts, the layout and the accessibility above; every string through the catalog keys; Dynamic Type to the largest sizes without truncation (from the accessibility sizes the chart is a list and the tiles a column); the billed amount as prominent as the trial words (the paywall's line is the second line of the trial button, in the same type and colour, as the paywall's purchase button states it).
4. **The day-7 wiring.** `WeeklyReportPresenter` in `ShellPlugin.swift`: the check at launch and at each foreground once the store and the entitlement are known, the flag written then the cover presented, the event sent as it appears. The entitlement counts as known only once RevenueCat has answered in this process: the free tier the app renders while it waits is not "known free", so a check that found it unknown waits for the answer (`PurchaseService.listen`) and runs again then, and only then: a cover that held the report back waits for the next foreground.
5. **The entry from the web layer.** A way to open the report from Settings (the "This Week" card), calling `Shell.present('weeklyReport', { trigger: 'user' })`, resolved when the cover closes (`src/lib/weeklyReportEntry.ts`).
6. **The paywall hand-off.** Present the native paywall with the request above. `weekly_report` joins `PaywallSource` and the Swift list (`TasksPaywallThrottle.Source`); the dismiss-reason and review-prompt rules above.
7. **Telemetry.** The event, the bucket and the `source` value, in both layers, the fixtures and `docs/telemetry.md`.
8. **The project file.** Void under the protocol: nothing here edits it.

## Needs device verification

Nothing of this is verified on a device; P2-06b's list for Ali:

- The report's numbers against what the shield actually showed: trigger block screens through a week, on one app and on a category, and compare the screen, the headline and the bars.
- The cover over the Capacitor view controller: presented and dismissed, over a web error screen, after a web view reload under it; safe areas on a notched device; Dark Mode; the largest Dynamic Type size; long strings.
- A free view shows the blurred chart with no readable value, in VoiceOver too; a Premium view shows the values; a subscription arriving while the report is open.
- Days 7 to 13 with the device clock moved forward: the report appears once on the seventh day after `tl_install_date`, not on the sixth, not again after a relaunch or later in the window, not after a restore that makes the user Premium, and not with the intro replaying. Skipping day 7: it appears at the first open on day 8 to 13. Nothing on day 14.
- The CTA opens the paywall with `source: weekly_report` and `trigger: proactive`; `paywall_viewed` arrives with them; a sandbox trial started from there sends `trial_started` and the report converts.
- An Apple ID that already used its trial sees the plans button and no trial words; the same offline, and before the offerings load.
- The billed amount is as prominent as the trial words on every device size.
- No dismiss-reason question after the day-7 paywall closes; the question still comes after a paywall opened from a self-opened report.
- No review prompt over the report or its paywall; the first-unlock offer on day 7, when both are due.
- A week that crosses midnight while the report is open; a change of time zone.
- `weekly_report_viewed` arrives in Aptabase (debug and TestFlight builds) and PostHog with `trigger`, `attempts` and `offer` only.

## Decisions and questions

- **Days 7 to 13** (decided by Ali on #75: option b), over an exact day 7 and over "the first open on or after day 7", for the reasons above.
- **No comparison with the week before.** The counter keeps 14 days, so "more than last week" would be possible, but it would be a claim about two approximate counts, and a small difference between them means nothing. The chart is the comparison.
- **The locked chart shows the user's own bars, blurred**, not a decorative silhouette: invented bars would be fake data.
- **`today`'s count is not a number on the free view.** Free views show week totals; every per-day number, today's included, is Premium under D4.
- **A new event, not a reused one.** `paywall_viewed` covers the paywall; the report's own view has no equivalent, and reusing an unrelated event would corrupt its meaning.
