# Telemetry events

Every analytics event goes through `telemetry.track()`. Until P3-08 that
function was `src/lib/telemetry.ts`'s (with PostHog's provider next to it,
in `src/lib/telemetryPostHog.ts`, which only `telemetry.ts` used); since
P3-08 it is `Telemetry.track` in `ios/App/TaskLockKit`, the only entry
point of the only sender. Two providers send the same events: Aptabase
(anonymous, aggregate) and, since P1-18, PostHog (per install; see
[PostHog](#posthog-p1-18) below). This table started in PR #27; P1-11 added
the context properties, the cohort and lifecycle events, item lifecycle and
the feature events; P1-13 and P1-13b added the web view reload report and the
`reload` tag on launches; P1-17 added the install cohort and `plan` on every
event, the paywall dismiss reason, the review prompt event and RevenueCat
subscriber attributes; P1-18 added PostHog as a second provider. Keep it in
step with the code: a new event or property goes in here in the same PR.
P2-08a added a Swift entry point for native screens, `Telemetry` in
`ios/App/TaskLockKit` (see [Native screens](#native-screens-the-swift-entry-point-p2-08a)).
Since P2-08b, on a device this module hands every event to it and it is the only
sender, so there is one Aptabase session per process. In a browser and
in e2e this module sends itself, as before.

**Since P3-08 the web layer is gone** (the React app and Capacitor were
removed; roadmap P3-08): on every build, `Telemetry` in `ios/App/TaskLockKit`
is the only sender. The sentences below that say the web layer sends,
hands over or keeps something describe the builds before P3-08; the events
and properties they name are all still in the table, because names never
change — rows for what only the web layer sent now say so. The provider
keys are `Info.plist` entries (Aptabase, PostHog, RevenueCat), not
`VITE_` variables: literal entries that ship as empty strings and are filled
when a build is made, so an empty value switches its provider off (a build
setting would not be read). Until the TestFlight workflow fills them, its
release builds send nothing, exactly as a build without a key always has.

**Rules** (AGENTS.md rule 5): event names never change once shipped, so
funnels stay comparable. No personal data, no text the user typed, no app
names, no identifiers in event properties (no item, session or device ids).
The one identifier in the system is PostHog's distinct_id, RevenueCat's
anonymous app user ID, set by the provider and never by a call site (see
[PostHog](#posthog-p1-18)). Dates, durations and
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
| `build` | `CFBundleVersion`, e.g. `42`; `unknown` if unreadable; `web` in the browser builds before P3-08 | native: the app reads the bundle itself (`BuildInfo`'s three facts — build, OS major, distribution — moved into the App target in P3-08 when the plugin went with Capacitor) |
| `ios_major` | `17`, `18`, `26`, …; `unknown` | native (`ProcessInfo`); the WKWebView user agent reports a frozen 18.x on iOS 26, so it is not used |
| `distribution` | `appstore` · `testflight` · `sandbox` (Xcode, Ad Hoc, simulator) · `unknown` · `web` | native: an embedded provisioning profile means `sandbox`; otherwise the App Store receipt URL is `sandboxReceipt` on TestFlight and `receipt` on the App Store |
| `install_week` | ISO week, e.g. `2026-W49`; `pre`; `unknown` | since P1-17 on every event (before, `appLaunched` only); see the cohort table below |
| `days_since_install` | `0` `1` `2` `3-6` `7-13` `14-29` `30-59` `60-89` `90+`; `pre`; `unknown` | since P1-17 on every event, recomputed when the event is sent, so a session that crosses midnight moves to the next day's bucket |
| `plan` | `free` · `trial` · `premium` · `unknown` | P1-17: the RevenueCat `premium` entitlement. `trial` while it is in its free trial, `premium` for any other active Premium (paid, intro price, restored), `unknown` until RevenueCat has answered after launch; `free` in builds without a RevenueCat key, and in the browser builds before P3-08. `PurchaseService` (native) sets it from the customer info since P2-05b; since P3-08 it is the only writer |
| `paywall_group` | `existing` · `free` · `hard` · `unassigned` · `undecided` | since 1.3: whether this install has a free plan, and why ([paywall test](paywall-test.md)). `existing` had the app before 1.3, `free` and `hard` are the two groups of new users, `unassigned` could not be decided within a day of the first run or arrived while the wall was switched off, `undecided` until the first decision. Fixed once decided. Compare `free` with `hard` only |

Aptabase adds its own `appVersion` (from `package.json`), locale and an
`isDebug` flag (true only in Vite dev). On a device (P2-08b) that is the
same: `AptabaseClient` in `ios/App/TaskLockKit` makes the web SDK's request
itself (`POST /api/v0/event`, with those four system properties). The
version there is `CFBundleShortVersionString` made three-part (`1.1` →
`1.1.0`, the kit's `AppVersion`), so it still means the same store version
the web build's `package.json` named; the review prompt's once-per-version
check and Settings' version row use the same label. Two details
differ in name only: `sdkVersion` says `tasklock-swift@1.0.0` where the web SDK
said `aptabase-web@0.5.0`, and the locale is the user's first preferred language
(`Locale.preferredLanguages`, what `navigator.languages[0]` showed), in lower
case and cut to ten characters, the form Aptabase keeps (`en-us`, `tr-tr`). The
official Swift SDK was not kept, because it adds the OS version, the build
number and the device model to every event.

Aptabase's server reads the system of an event from the request's
`User-Agent`, by looking for `ipad`, `iphone` or `macintosh` in it. Both
clients send the web view's string for an iPhone or an iPad and a desktop
Safari string for a Mac, whose web view string was never recorded
(`TelemetryDevice.userAgent`: iPhone, iPad or Macintosh), without the OS
version, so an event counts under `iOS`, `iPadOS` or `macOS` as before.
URLSession's default header is expected to be the app's name with
`CFNetwork` and `Darwin` versions, which names none of them, so it is
replaced rather than relied on. A locale over ten characters made of a
language, a script and a region keeps the language and the region
(`es-Latn-419` is sent as `es-419`); any other is cut to its first two parts.

`plan` is present on every event from the launch on: it starts at `unknown`
and becomes `free`, `trial` or `premium` once the monetization state is
known (RevenueCat's answer on a device; at once in the browser build). So
`plan = unknown` marks the first moments of a launch, or a device where
RevenueCat never answered; it is never absent in builds with P1-17.

**Why the cohort is on every event (P1-17).** Aptabase's anonymous session
identifier rotates daily by design, so an install can't be followed from one
day to the next, and no persistent user or device identifier is added to
Aptabase to work around that (P1-18 added the per-person view in PostHog
instead, see below). Instead, every event says which install week it belongs to
and how old the install is, in coarse buckets. That supports aggregate
cohort questions ("of the installs from 2026-W49, how many sent
`paywall_viewed` on day 3-6?") but never a single person's timeline.

Choices made in P1-17, where the brief suggested otherwise:
- `days_since_install` keeps P1-11's buckets (`30-59`, `60-89`, `90+` rather
  than a single `30+`), because the same property already shipped on
  `appLaunched` with those edges. Merge them in a dashboard to get `30+`.
- Installs that predate the install date (from 1.0) keep P1-11's `pre`, which
  already means "install day unknown". `unknown` is only for a date that
  couldn't be read at launch. Neither is ever replaced with an invented date.

`distribution` is what separates TestFlight testers from App Store users;
filter on `distribution = appstore` for customer numbers.

The native side is a local Capacitor plugin,
[`plugins/build-info`](../plugins/build-info). It is installed as a `file:`
dependency, and `npx cap sync ios` adds it to `CapApp-SPM` and registers it.
Events tracked in the first moments of a launch wait (at most 3 s) until this
context and the launch counters are read, so `appLaunched` is always the
first event of a launch.

## App lifecycle and cohorts

**Since P2-08b, on a device these three events are sent by native code**
(`Telemetry` in `ios/App/TaskLockKit`, told by `AppDelegate`), with the same
names, properties and buckets. What that changes:

- `appLaunched` comes **once per process**, not once per page load. A web view
  reload or an in-app reload is no longer a launch and no longer an open: on a
  device neither event carries `reload` any more, and a reload in the
  foreground does not raise `session_index`. Dashboards that already leave
  `reload` launches out see no difference; `webview_reloaded` (below) was the exact
  the exact report of every reload.
- The open of a launch is counted when the process starts. A launch into the
  background (no window shown) is still no open; the user's next return is, as
  `resume`.
- The install date and the usage counters are native's to keep, in the same two
  keys and the same format (see [Stored on the device](#stored-on-the-device-for-telemetry)).

The table and the paragraphs below describe the events, and where they differ,
what a browser does.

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
or kill followed by a relaunch, for instance. `webview_reloaded` (below) was
the exact report of a reload and says which kind; its count is the number to
quote, and it did not depend on this tag. Whether a reload after the web
view's content process died is reported as a reload navigation is on the
device checklist (PR #59).

`pause`/`resume` follow real background and foreground transitions.
`appStateChange` is not used: it also fires for Control Center, notification
banners and system sheets (Screen Time, purchases).

Natively (since P3-08) `app_open` and `app_background` count
`applicationWillEnterForeground` and `applicationDidEnterBackground`, where
the web build counted Capacitor's `resume` and `pause`, so a Control Center
or system-alert interruption counts as no open (a deliberate, cleaner
definition; the code does not change).

| Property | Buckets | Meaning |
| --- | --- | --- |
| `install_week` | ISO week, e.g. `2026-W49`; `pre` | week of the locally stored install date. `pre`: the install already had data from an earlier build (1.0), whose install day was never recorded |
| `days_since_install` | `0` `1` `2` `3-6` `7-13` `14-29` `30-59` `60-89` `90+`; `pre` | calendar days since the install date (`0` = install day) |
| `session_index` | `1` `2` `3` `4-5` `6-10` `11+` | the how-many-th open (cold start or resume) of the local day this is |
| `active_days_total` | `1` `2` `3` `4-7` `8-14` `15-30` `31-60` `61+` | distinct local days with an open, **counted from 1.1 on** (for `pre` installs it undercounts) |
| `since_last_open` | `first` `<1m` `1-5m` `5-30m` `30m-2h` `2-8h` `8-24h` `1-3d` `3-7d` `7d+` `unknown` | time since the previous open; `unknown` if the clock went backwards |
| `foreground` | `<10s` `10-30s` `30s-2m` `2-5m` `5-15m` `15-60m` `60m+` | time in the foreground since the last open |

The bucket edges live in `TelemetryBuckets` (`ios/App/TaskLockKit`; they
were `src/lib/telemetryBuckets.ts` until P3-08). Changing
an edge breaks a dashboard's history, so add a new property instead.

## Revenue learning (P1-17)

| Event | Props | Fired when |
| --- | --- | --- |
| `paywall_dismiss_reason` | `reason`, `source`, `trigger`, `item_type` (the paywall's, as on `paywall_viewed`) | the one-time question after a paywall close was answered or skipped |
| `review_prompt_requested` | `trigger` (`unlock_day` · `first_lock`) | the app handed iOS its App Store review request and native reported it made (P3-08's fix round; the web layer sent it until then). iOS decides whether the prompt shows and never says. Since P3-20 the request is made from the rating sheet's "Rate on the App Store" button (after 4 or 5 stars). Since P3-22 also from the first run's rating ask (`first_lock`), by Ali's choice, outside the unlock-day rules; once per version holds there too |
| `prerating_answered` | `rating` (1 to 5) | the rating sheet (P3-20) was answered with a number of stars, once per sheet: the stars that stood when they had rested for 0.9 seconds, or when the sheet was closed in that time (from 1.3 on, so a corrected tap counts as corrected). 4 or 5 go on to the App Store request, 1 to 3 to the feedback step. Never the feedback's text |
| `prerating_dismissed` | `step` (`rating` · `feedback` · `thanks_rating` · `thanks_comment`), `rating` (when one was chosen) | the rating sheet was closed (swiped down, or "Not now") before it was finished. A sheet finished (feedback sent, the App Store request made and the last step closed) sends nothing more |
| `onboarding_rating_answered` | `answer` (`yes` · `not_really` · `not_now`) | the first run's rating ask (P3-22) was answered, once per first run: "yes" goes on to the App Store request (the same `review_prompt_requested`, with `trigger: first_lock`), "not_really" to a note to the developer by mail, and "not_now" is "Not now" or the sheet swiped away before an answer. It comes at the lock check: the app had verified that a shield was up for the first item, and the user then tapped the step's button. Nothing shows whether they tried a blocked app. Never the note's text |
| `onboarding_rating_outcome` | `outcome` (`rated` · `not_now` · `closed` · `request_failed`) | how the step after a "yes" to that ask ended (from 1.3 on), once per first run: `rated` the user tapped "Rate on the App Store" and iOS took the request (`review_prompt_requested` goes with it; whether iOS showed its prompt is never known), `request_failed` they tapped it and no request was made (no active window, or this version was already asked), `not_now` they tapped "Not now", `closed` they swiped the sheet away. Its own event, because `onboarding_rating_answered` is sent at the first answer and keeps its meaning. After "not_really" or "not_now" there is none |
| `feedback_prompt_viewed` | `prompt` | the feedback question appeared, once per install and `prompt` id. See [Feedback prompt and push](#feedback-prompt-and-push) |
| `feedback_prompt_answered` | `prompt`, `answer` (`works_well` · `other`) | "It works well for me" was tapped (`works_well`), or a written answer was sent (`other`). Never the text |
| `feedback_prompt_dismissed` | `prompt` | the question was closed without an answer |
| `push_opened` | none | a notification sent by PostHog (not a local reminder) was tapped |
| `weekly_report_viewed` | `trigger` (`day7` · `user`), `attempts`, `offer` | the native weekly report appeared (P2-06b), each time it appears |
| `billing_issue_viewed` | `state` (`grace` · `lapsed`) | Settings' billing banner appeared (a renewal payment failed), once per app session (#137) |
| `billing_issue_fix_tapped` | `state` (`grace` · `lapsed`) | the banner's "Update Payment" was tapped, before Apple's payment page opens (#137) |

- `reason`: `too_expensive` · `maybe_later` · `not_needed` · `other` ·
  `skipped` (Skip, or a tap outside the sheet). Fixed choices only, never
  free text. Rules in `DismissReasonRules` (the kit port of src/lib/dismissReason.ts): asked only after the close
  button (not after "Add without locking", and never once bought or
  Premium), never after a `proactive` paywall (the D11 `first_unlock` offer
  and the day-7 weekly report's: an unasked-for paywall followed by a
  question would be two interruptions in a row; that close leaves the
  question for a later paywall), and at most once per install:
  it is stored as asked when it opens, so a skip or a reload uses it up.
  Never while a purchase or restore is still running when the paywall
  closes (StoreKit's sheet can be gone while RevenueCat is still
  confirming), never after a purchase on that paywall ended pending (Ask to
  Buy), and if Premium arrives while the question is open it closes with
  nothing sent (no event, no `tl_paywall_dismiss`); it still counts as asked.
  Response rate = `paywall_dismiss_reason` with `reason != skipped` per
  `paywall_dismiss_reason`.
- `review_prompt_requested` counts **requests**. iOS decides whether a
  prompt is actually shown (at most three times in 365 days per app, and
  never in TestFlight) and doesn't tell the app, so this is not a count of
  prompts or of reviews. It is sent, and the once-per-version and gap
  bookkeeping recorded, only when native reports the request as made: with
  no foreground window scene (the app went to the background meanwhile)
  nothing is sent and nothing is used up. Rules in `ReviewPromptRules` (the kit
  port of src/lib/reviewPrompt.ts), all of which must hold:
  - a positive moment: `unlock_day` (all of the day's locking items done and
    the apps unlocked, checked after the celebration and after a first-unlock
    offer has had its chance to open). A saved streak was considered and
    dropped: its note shows at the first open of a day after a missed one,
    while that day's locking items still hold the shield up, so the shield
    rule stops it almost always, and a missed day is a doubtful positive
    moment;
  - at least 3 distinct days with an unlock on this install, counted from
    the build with P1-17;
  - not yet requested for this app version (`package.json` version; natively
    `CFBundleShortVersionString` made three-part, the same label) and at
    least 120 days since the last request;
  - no paywall or dismiss question on screen or closed in the last 10
    minutes, no intro or routine builder on screen or closed in the last 10
    minutes, no app error in the last 10 minutes; since P2-06b the native
    weekly report cover counts as a paywall here (the web layer is told of
    it by the shell's `weeklyReport` event, and its paywall by `paywall`);
  - no shield up (locking items left, a scheduled block or a focus session):
    the app can't see the block screen itself, so a shield being up stands
    for "may have just come from one".
  Since P3-20 the moment opens the rating sheet first (`PreRatingSheet` in
  the kit, at the owner's request): 1 to 5 stars; 4 or 5 thank the user and
  offer "Rate on the App Store", which makes the request above; 1 to 3 ask
  what could be better and hand the text to the mail app (to the support
  address, nothing of it reaches telemetry). The sheet itself is paced as the
  request is (once per version, 120 days apart: `lastSheetAt`,
  `lastSheetVersion` in `tl_review_prompt`), and only a request actually made
  fills `lastRequestedAt` and `lastRequestedVersion`. Note for review: Apple's
  guideline 5.6.1 asks apps to use the system prompt, and sending only happy
  users on to it is what the guidelines call review gating; the owner chose
  this flow knowing that.
- `billing_issue_viewed` and `billing_issue_fix_tapped` (#137): sent by
  native code only (`SettingsModel` in `TaskLockKit`). The state comes from
  RevenueCat's `premium` entitlement (`BillingIssueRules`): `grace` while
  the entitlement is still active and has `billingIssueDetectedAt` (Apple is
  retrying, the user keeps Premium), `lapsed` once it expired with a billing
  issue no more than 60 days ago (Apple's billing retry window). Neither is
  sent when renewal was turned off (`unsubscribeDetectedAt`). `viewed` goes
  out at most once per app session, however often Settings is opened, so
  fix rate = `billing_issue_fix_tapped` per `billing_issue_viewed`; whether
  the payment was then fixed shows as `plan` turning back to `premium` on
  later events. No amount, product or date is sent.
- `weekly_report_viewed` (P2-06b): sent by native code only
  (`WeeklyReportModel` in `TaskLockKit`), once each time the report cover
  appears, as `paywall_viewed` is, so the day-7 report is a funnel step:
  `weekly_report_viewed` with `trigger = day7`, then `paywall_viewed` with
  `source = weekly_report`, then `trial_started`. No event when the day-7
  check says no: there is nothing to count, and `plan` on every event
  already says who is a subscriber.
  - `trigger`: `day7` (the app showed it, once per install, on day 7 to 13
    after the install date) · `user` (opened from the Settings "This Week"
    card).
  - `attempts`: the headline's count as a bucket, never the count itself:
    `0` · `1-2` · `3-5` · `6-10` · `11-20` · `21+`
    (`bucketWeeklyAttempts`, `TelemetryBuckets.weeklyAttempts`). The count
    is approximate (P1-04), which is also why the report says "about".
  - `offer`: what asked for the purchase on screen: `free_trial` (the day-7
    report, and RevenueCat confirmed this Apple ID can still get the trial)
    · `plans` (the day-7 report for everyone else) · `teaser` (a report the
    user opened: only the locked chart's "See Premium") · `none` (a
    subscriber's).
  - Never sent: the raw count, the day keys and the streak.

## Two layers: aggregate cohorts and per-customer revenue

**Aptabase (aggregate).** Every event carries `install_week`,
`days_since_install` and `plan`. That answers behavior questions by cohort
and by payer status ("do trial users use focus sessions more than free
users?", "how many installs of week N reached `trial_started`?") without
any identifier.

**RevenueCat (per customer).** RevenueCat already has an anonymous app user
ID per install for purchases. P1-17 sets a few subscriber attributes on it
(`src/lib/revenueAttributes.ts`), so revenue can be joined to how an
install's first days went:

| Attribute | Values | Set when |
| --- | --- | --- |
| `tl_install_week` | ISO week, or `pre` (never `unknown`) | each launch, if it changed; the same label as Aptabase's `install_week` |
| `tl_onboarding` | `completed` · `skipped` | the first run's intro: `skipped` if Skip was tapped on its slides (it still goes on to setup), else `completed` when it finishes. First value wins |
| `tl_first_item` | `typed` · `suggestion` · `none` | the first run's intro finishes (P1-14's `first_item`; `suggestion`, P1-14's value, not `suggested`). First value wins |
| `tl_try_now` | `started` · `declined` · `locked_by_item` · `unavailable` | same moment (P1-14's `try_now`). First value wins |
| `tl_first_shield` | `tasks` · `schedule` · `focus` | the install's first shield (`first_shield_applied`'s `context`), written when that event is sent and only then (the native build names it only when `first_shield_applied` went out in that call, as the web build did on `sent`). Installs whose first shield came before P1-17 never get it |
| `tl_paywall_dismiss` | the `reason` values above | the dismiss question is answered or skipped |
| `tl_acquisition_channel` | `app_store` · `social` · `video` · `friend` · `search` · `article` · `other` | the onboarding's "where did you hear about us" step is left with an answer, first runs only: the same moment and value as PostHog's `acquisition_channel`, so trials and revenue can be compared by channel. First value wins. Installs that answered before 1.3 never get it |
| `tl_paywall_group` | `existing` · `free` · `hard` · `unassigned` | the install's group is decided (from 1.3 on); the same value as `paywall_group` on every event and as PostHog's person property `paywall_group`. Never `undecided` |

Only these keys and values can be sent (anything else is dropped before the
SDK call). Writes wait until RevenueCat is configured, never hold up the UI,
swallow errors, and repeat only when a value changed; a value that couldn't
be written is kept on the device and retried at the next launch. Nothing is
written in the browser build. The API key and the product, entitlement and
offering IDs are unchanged. Since P2-05b, on a device the SDK call goes
through the `Monetization` bridge (`setAttributes`); `src/lib/revenueAttributes.ts`
stays the single writer of the record.

**Building install → trial → paid cohorts.**
- In Aptabase: filter by `install_week`, then count `trial_started` and
  `purchase_completed`, and the steps before them, per week. Split feature
  events by `plan`. `distribution = appstore` for customers only.
- In RevenueCat: group customers by `tl_install_week` and the milestone
  attributes, and compare trial starts, conversions and revenue. Whether the
  dashboard's charts can filter by custom attributes depends on the
  RevenueCat plan; if not, the same data is in RevenueCat's customer data
  exports and its webhooks, which include subscriber attributes. (Check the
  current RevenueCat plan before relying on either; this document doesn't
  state what a plan includes.)
- Aptabase is never joined per person: it has no user identifier. It meets
  the other layers on the shared labels (install week, the P1-14 values,
  the dismiss reasons).
- Since P1-18, PostHog is the per-person layer for behavior: its
  distinct_id is the same RevenueCat app user ID, so a PostHog person and a
  RevenueCat customer are the same install. See below.

## PostHog (P1-18)

PostHog gets **the same events with the same props** as Aptabase, sent by
the same `send()` in `telemetry.ts`, so nothing at a call site changed and
every name and prop in this document applies to both. What PostHog adds is a
stable per-install identity, so funnels across days and retention can be
read per person, which Aptabase's daily-rotating anonymous id can't do.

### Feedback prompt and push

Ali picks people by hand in PostHog's static cohort `Feedback targets`. One
list serves both channels.

- **In the app.** The flag `feedback-prompt` targets the cohort.
  `FeedbackPresenter` asks PostHog's `/flags` for this one flag once per opening
  of the app, 3 seconds after it comes to the front. Every install asks, chosen
  or not, because only PostHog knows the cohort. A question that can't be shown
  yet waits in memory; the next opening asks again, and its answer replaces the
  waiting question, so switching the flag off withdraws it. The flag's
  payload is `{"id": "feedback-1", "text": {"en": {"title": "", "body": ""}}}`,
  with one entry per language; a missing language falls back to `en`, and a
  missing text to the app's own. Each `id` (lower case letters, digits and `-`)
  shows once per install, so a new round needs a new `id`.
- **The gift** (2027-01-01). `"gift": "premium"` in the payload puts two steps
  before the question: Peek's lock with a bow, then Premium with its end
  date, which is the only place that says how long it lasts. Their words are the app's own; `title` and `body` stay the
  question's. It only appears while the app itself sees a Premium granted in
  RevenueCat (`PremiumSource.gift` with an end date), and until then the prompt
  waits and is not used up. Grant first, then switch the flag on. Any other
  value of `gift` shows nothing. Closing a gift step sends
  `feedback_prompt_dismissed`, as closing the question does.
- **When it appears** (`FeedbackMoment`). When the screen has not been touched
  for 4 seconds, no form or text field is in use, nothing else is open (sheet,
  scanner, paywall, celebration, Undo) and the first run is finished. Never while
  apps are locked, a focus session runs or an emergency pass is counting down,
  and not within 10 minutes of a paywall, a report or another question, the same
  quiet time the rating sheet keeps. A pause was chosen over the moment after an
  unlock: that one belongs to the rating sheet, and people whose lock never works
  would never be asked. Touches are only watched while a question is waiting.
  Someone who has just tapped a PostHog notification came to answer, so for them
  the lock and the 10 minutes don't count, and one untouched second is enough.
- **Push.** The APNs token goes to PostHog's `/api/push_subscriptions/` under the
  same distinct_id, only while notifications are allowed. It is checked once per
  opening: removed after notifications are turned off, and sent again weekly. A
  token PostHog refuses is held back for a day (`tasklock.messaging.refused` in
  `UserDefaults`); a request that got no answer, a 429 or a 5xx is tried again at
  the next opening. The app never asks for the permission because of this.
  PostHog keeps a token only if an APNs channel for `com.celikj.tasklock`
  (Production) is already connected.
- **The answer** is written freely and goes through the mail app, as the rating
  sheet's does: rule 5 keeps typed text out of telemetry. Where no mail app
  opens, the text stays on screen and can be copied with the address.
- Neither runs in a Debug build, which has no PostHog person. Use TestFlight.

### Setup

**Since P2-08b, on a device PostHog gets its events from `PostHogClient`**
(`ios/App/TaskLockKit`), not from `posthog-js`: the web layer hands its events
to native, which sends them to both providers. The table and the paragraphs
below describe the web SDK; this is where the client differs:

- **SDK**: a client of about 300 lines for PostHog's capture API (`POST
  `/i/v0/e/`, one event per request), written for this app. The official iOS SDK
  was not used: it captures on its own by default (application lifecycle, screen
  views, swizzling) and is a heavy dependency. Nothing can be switched on from
  the project settings, because the client only ever sends what the next point
  lists.
- **What it receives per event**: the event name, our props, and these of
  PostHog's own: `$device_id` (the install's first random id), `$session_id` (a
  new UUIDv7 after 30 minutes without an event: PostHog's sessions table only
  reads ids of that form, so with random ids it showed no session or session
  length), `$os` (`iOS`, `Mac OS X`
  on a Mac), `$os_version` (the major version only), `$device_type` (`Mobile`,
  `Tablet` or `Desktop`), `country` (the two-letter region set in the
  device's settings, not a location: PostHog is still told not to derive one
  from the IP), `$timezone`,
  `$lib` and `$lib_version` (the client's name and version), `$insert_id`, `$is_identified`, `$geoip_disable` (always
  `true`), and while the install is anonymous `$process_person_profile: false`.
  Beside the properties, each event has a top-level `uuid`, the same value as
  its `$insert_id` and kept when the request is sent again. PostHog drops a
  repeated event by that `uuid`; until 1.3 the client sent `$insert_id` alone,
  which does not do it, so a request PostHog had stored without answering could
  be counted twice.
  On `$identify` only: `$anon_distinct_id`. Every `app_open` is followed by a
  `$screen` event with `$screen_name: app` and the same app properties (PostHog
  only, not Aptabase): PostHog's product analytics overview counts page and
  screen views alone, and showed zero without it. It names no real screen.
  Person properties ride in `$set` and
  `$set_once`, and only for an identified person. That is **less than the web
  SDK sent**: no screen size and no browser language. `$os_version` is the real
  major version, where the web SDK read a frozen `18.x` from the web view's user
  agent on iOS 26. `$os` is what the web SDK read from that string for the
  device on a phone and a tablet (`iOS`), and `Mac OS X` on a Mac, the reading
of the desktop string sent there; `$device_type` is `Mobile` or `Tablet` as it
  read it, and `Desktop` on a Mac, where its reading depended on the web
  view's own string. Ali decided on 2026-12-09 to keep `Desktop` for a Mac
  (the question #89 put to him).
- **Identity**: the rules under [Identity](#identity) below, unchanged. The
  anonymous id, the identified id and the flag live in the app's `UserDefaults`,
  under `tasklock.telemetry.identity`, outside the `tl_` keys, where they lived
  in the web view's `localStorage` before. The move makes every install anonymous
  once: its first launch on this build gets a new anonymous id and is identified
  again with the same RevenueCat ID, so its events join the same person.
- **Failure isolation**: one request at a time, in order. A request that gets no
  answer, or a 5xx, is sent again once, two seconds later; a 4xx is dropped.
  A failed call never reaches the app and never delays Aptabase. Nothing is kept
  on disk.
- **When it runs**: unchanged. Exactly the builds Aptabase runs in (the Aptabase
  key is the one off switch for both), never in screenshot mode or a dev server
  — both of which went with the web build in P3-08. The web SDK ran in a
  browser, in e2e against a mock host, until P3-08.

| What | Where |
| --- | --- |
| Project key | the committed public key next to `telemetryConfig()` in the App target (`AppDelegate.postHogCommittedKey`; the web layer's `POSTHOG_PROJECT_KEY` until P3-08, and still the default since the key is PostHog's public client key: it can send events but not read them, so it is safe in the app and PostHog runs in every non-debug build without a secret). A `PostHogKey` entry in `Info.plist` overrides it when a build carries one |
| API host | `POSTHOG_API_HOST`, `https://eu.i.posthog.com` (EU cloud). If the project was created in the US region, this is the one line to change (to `https://us.i.posthog.com`) |
| SDK | `posthog-js`, the slim `no-external` build (`posthog-js/dist/module.slim.no-external`), about 181 KB minified / 58 KB gzipped, in its own chunk, imported dynamically after the first paint (the main bundle doesn't grow). **Pinned exactly** (`1.457.11`): the privacy switches below were audited against this version's code, and new versions sometimes add default-on capture. Re-audit `postHogConfig()` and `ALLOWED_POSTHOG_PROPERTIES` on every upgrade. The full `no-external` build is about 139 KB gzipped and carries autocapture, recording, surveys and heatmaps code this app never uses |
| Options | `postHogConfig()` in the web layer's `src/lib/telemetryPostHog.ts` until P3-08 (each switch was unit tested, and its rules live on in the kit's `PostHogClient`) |

**When it runs** (`postHogGate`): in exactly the builds Aptabase runs in.
There is no in-app analytics switch; a build without the Aptabase key sends
nothing to either provider, so Xcode and local builds are silent. Until
P3-08 the key was the `VITE_APTABASE_APP_KEY` secret of the release and
TestFlight workflows; from P3-08 it is an `Info.plist` build setting, and
until Ali wires the secrets to it the TestFlight builds send nothing, as a
keyless build always has. Screenshot mode and the Vite dev server went with
the web build. PostHog never ran in a browser except in e2e tests that set
`window.__tlPostHogTestHost` to a mock host (a `posthog.com` host is
refused). Sandbox and TestFlight builds do send, with `distribution`, as for
Aptabase: **filter `distribution = appstore`** for customers.

**What is switched off**: autocapture (clicks, inputs, DOM text), rage and
dead clicks, pageviews and page leaves, session recording, surveys, product
tours, heatmaps, web experiments, exception and performance capture, remote
config, and loading any script from PostHog. Text and attributes are masked
should anything read the page. Nothing here can be switched on from the
project settings.

**What is fetched**: one thing. Since the feedback prompt, the app reads the
single feature flag `feedback-prompt`, once per opening (see
[Feedback prompt and push](#feedback-prompt-and-push)). The request carries the
project key, the distinct_id and `geoip_disable`, and the answer can only decide
whether that question is shown and with which words. No other flag is asked for,
and no flag changes what the app collects.

**The allowlist (`before_send`)** is what guarantees what leaves the device.
The SDK's `property_denylist` only covers event properties, but posthog-js
also puts URL, referrer and campaign keys into `$set_once` (on `$identify`
and the first identified event of a page load). So `beforeSend()` in
`telemetryPostHog.ts` runs on every event, `$identify` included, and keeps:
in `properties`, only `ALLOWED_POSTHOG_PROPERTIES` and the app's own props
of that event; in `$set` / `$set_once`, only the person properties below.
It drops `$unset`, and sets `$geoip_disable: true` on every event. A key a
future SDK version adds is dropped until someone allowlists it.

**What PostHog receives per event**: the event name, our props, and
PostHog's own `$` properties: library and version, OS and version, device
type, screen size, browser language, time zone, a random `$device_id`
(the first anonymous id), and `$session_id` / `$window_id` (random ids for
PostHog's session grouping, 30 minutes idle). No URL, referrer or campaign
parameter, anywhere. **No location**: `$geoip_disable` on every event tells
PostHog's GeoIP transformation not to derive country or city from the
request IP, whatever the project settings. Country-level numbers stay
available in App Store Connect and RevenueCat; the native client (#143) also
sends `country`, the region chosen in the device's settings, which is not a
location.

**Failure isolation**: the provider never throws into the app and never
delays Aptabase (each provider is called in its own `try`). Calls made before
the SDK has loaded wait in a queue of at most 100 (`MAX_PENDING`); if the
chunk can't load or `init` throws, PostHog switches itself off for that page
load. Offline, posthog-js keeps failed batches in memory and retries them at
most 3 times (10 for server errors) with backoff; whatever is unsent when the
app is killed is lost. There is no on-disk queue.

**Persistence**: the anonymous id, the identified id and the session live in
`localStorage` (`ph_<project key>_posthog`), the web view's own storage,
which survives web view reloads (P1-13) and app restarts. If iOS ever clears
it, the next launch starts anonymous again and is identified again with the
same RevenueCat ID, so it joins the same person. No cookies.

### Identity

`src/lib/analyticsIdentity.ts`; until P2-05b wired in `useMonetization`, since then on a device in `PurchaseService` (native, after its configure, after a restore and on each customer info update), with the same rules (`TelemetryIdentity` in `TaskLockKit`).

1. Before RevenueCat is configured (the first moments of a launch), events
   go out under PostHog's random anonymous id.
2. Right after `Purchases.configure`, the app reads
   `Purchases.getAppUserID()` and calls `telemetry.identify()`. The first
   time on an install that's PostHog `identify(<RevenueCat ID>)`, which
   attributes the earlier anonymous events of the install to the person.
   On later launches the id is already the RevenueCat ID and nothing
   happens.
3. The id is read again after a restore and on each customer info update.
   If RevenueCat now reports a **different** app user ID (its anonymous id
   was reset, or a restore moved the app to another app user ID), events
   continue under the new id's person (`reset` + `identify`): a new person,
   or an existing one if that id was already used by another install (after
   a restore that is the same RevenueCat customer, so that is correct). The
   old and the new person are **never merged**: a merge of two identified
   persons can't be undone, and a wrong one mixes two people's funnels. Such
   an install shows up under two persons; RevenueCat's own records still tie
   the ids together. The person properties already set go to the new person
   too. `reset()` keeps PostHog's `$device_id` property (the install's first
   random id), so both persons' events carry the same `$device_id`. That
   does not merge them in PostHog; don't use it as a join key either.
4. Only ids of the form `$RCAnonymousID:` + 32 lowercase letters or digits
   are ever passed on. The app never logs in to RevenueCat with an id of its
   own, so nothing else can occur; anything else is dropped. No email, name,
   device id, IDFA or IDFV is ever sent.

Not identified yet (no RevenueCat key in the build, RevenueCat never
configured): events stay anonymous, with `person_profiles: identified_only`,
so no person profile is created for them.

### Person properties

Only these, all coarse (`PERSON_PROPERTY_VALUES` drops anything else), and
only once the install is identified (they ride on the `identify` call, then
on the next event as `$set` / `$set_once`; nothing extra is sent for them):

| Property | Values | Set |
| --- | --- | --- |
| `install_week` | ISO week, or `pre` (never `unknown`) | each launch (`$set`) |
| `plan` | `free` · `trial` · `premium` (never `unknown`) | whenever the entitlement state changes (`$set`) |
| `onboarding` · `first_item` · `try_now` · `first_shield` · `paywall_dismiss` | the values of the RevenueCat attributes `tl_onboarding` … `tl_paywall_dismiss` above | when the RevenueCat attribute is asked for, first value wins (`$set_once`) |
| `acquisition_channel` | `app_store` · `social` · `video` · `friend` · `search` · `article` · `other` | the onboarding's "where did you hear about us" step (P3-12), first runs only, when answered (`$set_once`) |

They are the RevenueCat attributes without the `tl_` prefix, mirrored from
`RevenueAttributes.set()` / `setOnce()` (natively; the web build's
`revenueAttributes.set()` / `setOnce()` did the same), as soon as a value is
asked for, so the two per-customer layers carry the same labels without
waiting for RevenueCat's answer, and in a build where RevenueCat is off.
What RevenueCat confirmed is mirrored once more per key (`$set_once`), which
changes nothing when the first value already went out. A milestone reached
before the install was identified in the same app session waits in memory
and goes with the `identify`; a person property can be lost only if the app
is killed before that, which on a device means before RevenueCat configured
(the first seconds of a launch).

### Building the funnel and retention in PostHog

Filter every insight on `distribution = appstore` (event property) unless
TestFlight is wanted; and `reload` is not set, for launch/open counts.

- **Install → onboarding → first shield → trial → paid**: Product analytics
  → New insight → Funnel, aggregated by unique persons, steps
  `appLaunched` (or `onboarding_started` for new installs only),
  `onboarding_completed`, `first_shield_applied`, `trial_started`,
  `purchase_completed`. Conversion window 14 days or more (the trial is 7).
  Break down by `install_week` (person property) for cohorts, or by
  `first_shield_applied.context` / `onboarding_completed.try_now`. Mind that
  `purchase_completed` is the in-app purchase without a trial; a trial that
  converts later is a renewal the app never sees: use RevenueCat's events
  for that (next section).
- **Retention**: Retention insight, aggregated by persons, start event
  `onboarding_started` (first time), return event `app_open`, by day or
  week. Same breakdowns. `app_open` covers cold starts and resumes.
- **Cohorts**: Persons → Cohorts, e.g. `plan = trial` or
  `install_week = 2026-W49`, then use the cohort in any insight.
- Events from builds before P1-18 exist only in Aptabase. Person-level data
  starts with the first launch of a P1-18 build: installs from earlier
  keep `install_week` (`pre` for 1.0 installs) so they can be told apart.

### RevenueCat data in PostHog

RevenueCat's PostHog integration (RevenueCat dashboard → Integrations →
PostHog) sends subscription events (`rc_trial_started_event`,
`rc_trial_converted_event`, `rc_renewal_event`, `rc_cancellation_event`,
`rc_expiration_event`, …) to PostHog. It uses the RevenueCat app user ID as
the distinct_id unless a `$posthogUserId` attribute is set, so those events
land on the same person as the app's events with no extra code; leave
`$posthogUserId` unset. Choose the EU region there. That gives the true
trial → paid step (`rc_trial_converted_event`) that the app itself never
sees. **Check the RevenueCat plan** before relying on it: whether this
integration is included in the current plan is not stated here.

Without it, the join is by id: export customers from RevenueCat (their app
user ID) and match them to PostHog persons (distinct_id).

### Settings Ali should check in the PostHog project

- The project is in the **EU** region (the API host above assumes it).
- [ ] **Before release:** Settings → Project → **Discard client IP data**:
  on. PostHog then doesn't store the request IP on events. PRIVACY.md says
  the IP isn't stored, so this must be on before the build ships.
- GeoIP: nothing to do. The app sends `$geoip_disable` on every event, so no
  location is derived even with the GeoIP transformation enabled (disabling
  it too does no harm).
- Session replay, autocapture, heatmaps, surveys and web vitals can stay off
  in the project too; the app doesn't run them regardless.
- Data retention, and who on the team can see persons.

## Native screens: the Swift entry point (P2-08a)

A native screen reports through `Telemetry` in `ios/App/TaskLockKit`, from the
main thread:

```swift
Telemetry.shared.track(.onboardingStepViewed, ["step": 3, "name": "goal"])
if Telemetry.shared.trackOnce(.firstBlockCreated, ["user_set": true]) {
    Telemetry.shared.rememberFirstLocking(userSet: true)
}
Telemetry.shared.setPlan(.trial)
```

- **The same names and the same rules.** `TelemetryEvent` lists the names above
  (the fixture `src/lib/__fixtures__/telemetry-events.json` holds both layers to
  one list, and `TelemetryParityTests` compares it with `allCases`). A call site
  passes only the event's own properties, as text, number or boolean literals;
  `nil` is an absent property. No personal data, no typed text, no app names, no
  identifiers: the rules at the top of this file are the call site's to keep.
  Counts, durations and dates go in as buckets (`TelemetryBuckets`, ported from
  `src/lib/telemetryBuckets.ts` with the same edges, held to the same fixture).
- **Every event carries the same properties.** `Telemetry` sanitizes and adds what
  the table [On every event](#on-every-event) lists: the cohort, `plan` and the
  build context. A call site cannot overwrite them.
- **The launch events are not a screen's to send.** `appLaunched`, `app_open` and
  `app_background` come from `Telemetry` itself; a screen never tracks them.
- **Once milestones go through `trackOnce`**, the same set as the web layer's
  (`tl_telemetry_once`), so a milestone a React screen already sent is not sent
  again by the native one that replaces it.
- **Plan and person.** `setPlan`, `identify` (RevenueCat's anonymous app user ID
  only) and `setPersonProperties` are the web functions' counterparts, with the
  same allowlist.
- **Sinks.** Events leave through a `TelemetrySink`: `AptabaseClient` and
  `PostHogClient`, two small clients in `TaskLockKit` for the providers' HTTP
  APIs. Each makes its web SDK's request, so the move to native changes
  nothing for either provider. A build without the Aptabase key sends nothing
  to either, as on the web side.

From P2-08b until P3-08 the web layer's events went through it too on a
device: `src/lib/telemetryNative.ts` handed them over, and
`src/lib/firstSession.ts` asked it for the first locking item's marker. So an
event meant the same whichever layer sent it, and the launch events, the
once-set, the install date and the usage counters have had one owner since.

Tests: `TelemetryParityTests`, `TelemetryTests`, `PostHogClientTests` and
`AptabaseClientTests` in `ios/App/TaskLockTests`; `scripts/telemetry-doc.test.mjs`
holds this document to the code (the section "Testing" maps the web test
files that went with the web tree to the classes that hold their rules now).

## Web view reloads

| Event | Props | Fired when |
| --- | --- | --- |
| `webview_reloaded` | `kind`, `nav_type`, `load_visible`, `restored`, `chain`; `reason` for `self_initiated`; `app_state` when native saw the content process die; `same_process` when native could say; `was_visible`, `screen`, `last_action`, `since_action`, `last_native`, `in_flight` about the page that went away | a page load that was a reload, once per such load (P1-13). No build sends it since P3-08: the web view it watched went with the web layer |

- `kind`: `process_terminated` (native saw the web content process die and
  Capacitor reloaded the page) · `self_initiated` (the app reloaded on
  purpose: `reloadApp`) · `reload` (the page reloaded with no termination or
  intent on record) · `fast_relaunch` (a cold start right after the previous
  page was alive: a crash or a kill, then reopened).
- `nav_type`: `navigate` · `reload` · `back_forward` · `other`, the navigation
  type of the new page. It is what the `reload` tag on `appLaunched` /
  `app_open` is read from (in a browser; on a device that tag is no longer
  sent, see the lifecycle section).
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
lived in `src/lib/webviewReload.ts` and were unit tested there, until P3-08
removed them with the web view; `src/lib/pageSession.ts` stored the record
and sent the event. The kit's `PageSession` keeps the record's decoding
(the crash/restore log the tests hold to).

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
  suggestion) · `form` (typed in the add form) · `siri` (`addTask` only: the
  "Add Task" App Intent, from Siri or the Shortcuts app) · `tomorrow` (`addTask`
  only: the card on Today that asks for tomorrow's locking to-do, P3-39).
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
| `onboarding_step_viewed` | `step`, `name`, `replay`, optional `resumed` | each intro step, with positions below |
| `onboarding_skipped` | `from`, `replay` | Skip tapped; on a replay, left by its cross or a pull down (P3-62) |
| `screen_time_auth_requested` | `source` | Allow tapped (onboarding/blocker/focus/scheduled) |
| `screen_time_auth_granted` / `_denied` / `_failed` | `source`, `code`, optional `prompt_ms`, `answer_ms` | authorization outcome (`code` from native, e.g. `canceled`, `noPasscode`, `restricted`); `prompt_ms` (onboarding only): milliseconds from the tap until iOS's prompt covered the app, absent when no prompt showed; `answer_ms` (onboarding only, since P3-52): milliseconds from the last return to the app until iOS gave its answer, absent when the app never left the front or the answer came first |
| `screen_time_apps_selected` / `_apps_picker_dismissed` | `source`, `type`, `count` | Apple's app picker closed |
| `blocking_enabled` / `blocking_disabled` | `source` (`auto`/`toggle`/…) | blocking switch changed |
| `onboarding_completed` | `screen_time`, `apps_selected`, `blocking_on`; since P1-14 `first_item` (`typed`/`suggestion`/`none`), `user_set` (only with a first item), `try_now` (`started`/`declined`/`locked_by_item`/`unavailable`) | intro finished |
| `starter_setup_completed` | `dailies`, `locking`, `locking_capped`, `user_set` | routine builder: Add |
| `starter_setup_skipped` | | routine builder: Skip |
| `first_block_created` | `type` (task/daily), `source`, `user_set` | first locking item, once per install |
| `first_shield_applied` | since P1-14: `context` (`tasks`/`schedule`/`focus`), `try_now`, `user_set` (the install's first locking item; absent when unknown) | first time apps are actually blocked, once per install. Before P1-14 only the task lock or a scheduled block counted; a focus session now counts too, told apart by `context` |
| `paywall_viewed` | `source`, `trigger`, `throttled`, `session_views`, `item_type` | paywall shown |
| `paywall_page_viewed` | `page` (`plan`/`tasks`/`week`/`passes`/`shield`/`reminder`), `source`, `trigger` (the paywall's, as on `paywall_viewed`) | since P3-23: a page of the paywall seen for the first time on that cover; the lead page is `paywall_viewed` itself |
| `paywall_dismissed` | `source`, `trigger`, `via` (`close` · `without_locking`) | paywall closed without converting; `without_locking` = "Add without locking" |
| `offerings_unavailable` | `reason` (`empty_offering`, `no_offering`, `error`), optional `code` (`domain:code` of the SDK error, with `error`) | After retries, the current offering had no purchasable packages, no current offering was configured, or the fetch failed |
| `purchase_started` | `package` | plan tapped |
| `trial_started` / `purchase_completed` | `package` | entitlement active (trial vs paid) |
| `purchase_cancelled` / `purchase_pending` / `purchase_failed` | `package`, `code` | purchase outcome |
| `restore_started` / `restore_completed` (`premium`) / `restore_failed` (`code`) | | restore |

From 1.3 the paywall of someone without a free plan has `source = required`, with
`trigger = setup` right after the first run and `trigger = open` afterwards. It has no
close button. `paywall_dismissed.via = continue` is its "Continue for now", which it
offers only when the store fails or a purchase waits for approval; a wall taken away by
the off switch sends nothing. No dismiss-reason question follows it.

**Since P2-05b, on a device the paywall events are sent by native code**
(`PaywallModel`, `PurchaseService` and `TrialReminderScheduler`, through
`Telemetry` in `TaskLockKit`), with the same names and properties, so the
funnel is comparable across the switch. `PaywallView.tsx` sent them in the
browser build until P3-08 removed it. One owner each, and none is sent twice:

| Event | Owner on a device | Fired |
| --- | --- | --- |
| `paywall_viewed` | native | once, when the cover has appeared |
| `paywall_page_viewed` | native | once per page and cover, when the page shows (P3-23) |
| `paywall_dismissed` | native | Close tapped while not converted; the limit's way out |
| `offerings_unavailable` | native | a plan of three attempts ended with no package |
| `purchase_started` | native | the double-tap guard admitted a purchase |
| `trial_started` | native | the purchase's customer info carries an active trial |
| `purchase_completed` | native | the purchase's customer info carries any other active entitlement |
| `purchase_cancelled` | native | the user cancelled the App Store sheet |
| `purchase_pending` | native | Ask to Buy or another deferred payment |
| `purchase_failed` | native | any other failure, `not_configured` and `not_entitled` included |
| `restore_started` | native | the guard admitted a restore |
| `restore_completed` | native | the restore call returned |
| `restore_failed` | native | the restore threw |
| `paywall_dismiss_reason` | native | the one-time question after a paywall close, ported natively (P3-08's fix round) |

- `offerings_unavailable.reason` is always one of the three codes since
  P2-05b: `no_offering` (there is no current offering: fix the dashboard),
  `empty_offering` (the current offering has no purchasable product: fix App
  Store Connect) or `error` (the SDK threw). Builds before it sent the store's
  sentence, truncated to 120 characters; a dashboard groups the three codes
  and leaves the sentences to the older data.
- `purchase_failed.code` and `restore_failed.code` are the SDK's error code as
  a decimal string, or a local code: `not_configured`, `not_entitled`,
  `in_progress`, `product_unavailable` or `unknown`.

Onboarding step positions are one-based and stable when a screen is skipped.

| Position | React name (1.0) | Native name (P2-04b) | Native name since P3-12 | Native name since P3-16 | Native name since P3-22 |
| --- | --- | --- | --- | --- | --- |
| 1 | `welcome` | `distractions` | `welcome` | `welcome` | `welcome` |
| 2 | `locking` | `screen_time_estimate` | `attribution` | `attribution` | `get_done` |
| 3 | `prove_it` | `goal` | `install_reason` | `install_reason` | `questions` |
| 4 | `setup` | `projection` | `distractions` | `age` | `projection` |
| 5 | `first_item` | `personal_plan` | `priority` | `screen_time_estimate` | `attribution` |
| 6 | `try_now` | `setup` | `identity` | `screen_time_permission` | `screen_time_permission` |
| 7 |  | `first_item` | `age` | `building` | `paywall` |
| 8 |  | `try_now` | `screen_time_estimate` | `good_news` | `how_it_works` |
| 9 |  |  | `goal` | `projection` | `app_selection` |
| 10 |  |  | `projection` | `saving` | `first_item` |
| 11 |  |  | `good_news` | `commitment` | `first_lock_check` |
| 12 |  |  | `facts` | `how_it_works` | `notifications` |
| 13 |  |  | `building` | `facts` | `widget` |
| 14 |  |  | `personal_plan` | `paywall` | `sleep` (P3-24) |
| 15 |  |  | `commitment` | `notifications` | `uninstall_lock` (P3-24) |
| 16 |  |  | `how_it_works` | `app_selection` | `calendar` (P3-70) |
| 17 |  |  | `screen_time_intro` | `first_item` |  |
| 18 |  |  | `setup` | |  |
| 19 |  |  | `block_wizard` | |  |
| 20 |  |  | `sleep` | |  |
| 21 |  |  | `streaks` | |  |
| 22 |  |  | `milestone` | |  |
| 23 |  |  | `notifications` | |  |
| 24 |  |  | `widget` | |  |
| 25 |  |  | `first_item` | |  |
| 26 |  |  | `try_now` | |  |

- Since P3-70 (the version after 1.3.0) `calendar` (the calendar lock, `calendar_lock_changed` with `source: onboarding`) stands between `sleep` and `uninstall_lock`. It is shown only to people whose goals or occupation point to classes or a job, and passed over without a step view for everyone else, when nothing can be locked, when the lock is already on, or when calendar access was refused before. Compare it with itself: of the people who saw it, how many sent `enabled` with `access: granted`.
- Since 1.3 (P3-56) `how_it_works` comes before `screen_time_permission`, and the user checks its task off by hand; after `onboarding_skipped` it still follows `paywall`. Its position stays 8, so order a funnel by name: for 1.3 it is `attribution`, `how_it_works`, `screen_time_permission`, `paywall`, `first_item`. A run saved at `paywall` goes on from `first_item`, after Skip from `how_it_works`.
- P3-24 turned `questions` into three pages (no new step views; the screen time is a range, the occupation a pick from a list, both saved in their old fields) and added `sleep` (the nightly sleep lock, `sleep_lock_changed` with `source: onboarding`) and `uninstall_lock` ("Prevent uninstall while blocking", `uninstall_lock_changed`) after `first_lock_check`, before `notifications`. Both are first-run steps with no Back, passed over without a step view when nothing can be locked (a Mac, no access or no apps) or the setting is already on. They are numbered 14 and 15, after `widget`, so the positions before them stay comparable; funnels order the run by name. A first run on a device that can block asks for Screen Time access and chosen apps on `screen_time_permission` and `first_item`; after a refusal, or when iOS has not answered within 45 seconds, it can go on without blocking.
- P3-22 rebuilt the flow in Opal 3.145's onboarding structure, twelve screens, and moved the model and the screens into `TaskLockKit` (`OnboardingFlow`, `OnboardingModel`, `OnboardingScreens`): the questions in order are `welcome` (the tagline types itself), `get_done` (what you would like to get done), `questions` (three on one screen: the tasks left unfinished in a week, the screen time estimate, the occupation), `projection` (the time you could win back this year: a tenth of the estimate, as days), `attribution`, `screen_time_permission`; then (first runs only) `paywall`, now right after Screen Time access and before anything is set up (Ali: "as Opal does it", 2026-12-20), `how_it_works`, `first_item` (the first locking task, with the picker; `app_selection` is sent when the picker opens), `first_lock_check` (the user tries a blocked app), `notifications` and `widget`. `get_done`, `questions`, `first_lock_check` and `widget` are names since P3-22 (the last was P3-12's); `install_reason`, `age`, `screen_time_estimate`, `building`, `good_news`, `saving`, `commitment` and `facts` left the onboarding. A replay has no paywall, no lock check, no reminders and no widget, and ends after the apps. `projection` is not shown without an estimate. The answers add no properties; the goal, the unfinished count and the occupation stay on the device. The rating ask after the lock check is `onboarding_rating_answered`.
- Since P3-22 a first run saves its screen (`tl_onboarding_progress`) and returns there after a kill: the first step view after that carries `resumed: true`. It never returns to the paywall (it goes on from `how_it_works`) or to the lock check (from `sleep`; from `notifications` until 1.2).
- P3-16 gave the flow the other app's structure: 17 steps, one question or idea each, no reply lines. Access is asked early (`screen_time_permission`, which can be passed); `app_selection` is the old `setup` (the picker, and access when still missing), renamed so funnels do not mix the two. `saving` (what the app gives back) and `paywall` are new. `paywall` and `notifications` are first-run steps with no Back; `paywall` is passed over without a step view for a subscriber or before the store has answered, and its cover is the paywall with `source: onboarding`, `trigger: proactive`, now in the middle of the flow instead of after it. `distractions`, `priority`, `identity`, `goal`, `personal_plan`, `screen_time_intro`, `block_wizard`, `sleep`, `streaks`, `milestone`, `widget` and `try_now` are gone from the onboarding (their features stay in the app); a first run now always ends with `try_now: unavailable`.
- Since 1.3 `paywall` is also passed over, without a step view, right after the user refused Screen Time access (`screen_time_auth_denied`); a Mac, a device where access is out of reach and access given afterwards keep it.
- P3-12 (the opening structure) moved the older native steps' positions; their names are unchanged. The native `welcome` is a new opening screen, not React's `welcome`: compare across versions by `name` together with `build`.
- `building` moves on by itself after a few seconds; Back from `personal_plan` passes over it. `notifications` is a first-run step only, and is passed over without a step view when reminders are already on or iOS has them turned off. Its answer is `notification_permission_result` with `source: onboarding`. The steps after `setup` (`block_wizard` to `widget`) are first-run steps only and have no Back; `block_wizard` and `sleep` are passed over without a step view after Set up later, since they need chosen apps. Each wizard's block is a `scheduled_block_changed` (`action: added`). The opening's restore link sends `restore_started`, then `restore_completed` or `restore_failed` as the paywall's does.

- Use `name` for cross-version funnel comparisons. `setup` includes permission and the picker. Retry and picker taps use their existing events, with `source: onboarding`.
- `onboarding_skipped.from` is the active step name. Native Skip on a first run goes to `screen_time_permission` since P3-36, or on to `paywall` when access is already given (always `paywall` before), so `onboarding_skipped` can now be followed by `screen_time_auth_requested`. On a replay it closes the intro since P3-62; before, it went to `how_it_works` (from P3-22), `app_selection` (P3-16 to P3-21) or `setup`. Replays set `replay: true` on their step views and skips and end after `setup`, with no first-run completion event. Until P3-21 native onboarding did not persist its step and never set `resumed`; only React builds did.
- A first run without live blocking eligibility after `first_item` finishes with `try_now: unavailable`. As in React, a run that deferred setup but chose apps on the first-item step still reaches Try Now. Preserve P1-14's remaining completion values. The [event checklist](research/native-onboarding-plan.md#event-checklist) lists which layer sends each onboarding event.
- The new steps add no answer properties. Distraction categories, the priority, the self description and goal choices are coarse enums in the local plan only. Screen time is a local estimate. Never send the estimate, projection, typed titles, app names or picker identifiers.

Paywall properties (P1-12, `src/lib/paywallTiming.ts`):

- `source`: `locking` · `daily` (a free limit) · `settings` (Settings, or a
  Premium block screen extra, or "See Premium" on Block statistics) · `header` ("Get Premium" at the top of a tab) · `stats` (the item stats soft upsell) ·
  `first_unlock` (offered once after the first unlock, D11) · `weekly_report`
  (the native weekly report's offer button, or "See Premium" on its locked
  chart; P2-06b. `proactive` from the day-7 report, `user` from a report
  opened from Settings) · `onboarding` (offered once as a first run ends,
  `trigger: proactive`; in 1.0, dropped by D11, back by Ali's call of
  2026-12-11, #127, under the same name so funnels compare). Data from
  earlier builds also has `habit` (now `stats` with `item_type: habit`).
- `trigger`: `limit` (stopped at a free limit) · `user` (a deliberate tap on
  an upgrade control) · `proactive` (offered by the app).
- For an hour after the onboarding's offer closes, a request with `trigger: proactive` is held back whatever its source.
- `throttled`: how many requests from this source were held back since its
  last view (per-trigger throttle).
- `session_views`: paywalls that appeared earlier in this app session, any
  source. A session here is the life of the app's process: coming back from the
  background goes on counting, a cold start begins at 0. From 1.3 on it is
  counted in one place, when a paywall appears (`PaywallSessionViews`), so the
  onboarding's and the weekly report's paywalls count and carry it too; before,
  theirs always read 0 and raised no other paywall's count, so compare it
  across versions with care.
- A first-unlock paywall whose cover the app could not present (another
  cover was up) is no view: it never raises `session_views`, whatever its
  source, and the held-back count a refused `first_unlock` ask cleared is given
  back (`TasksPaywallThrottle.uncount`, #100), so the next allowed one reports
  `throttled` as if the refused one had never been asked for. The tabs' own
  asks do not give theirs back (`docs/qa/regression.md`, Known gaps).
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
- In 1.1 and the 1.2.0 builds before P3-30 most new installs never sent it for
  their first task lock, although the lock was up. Only a shield the app's own
  sync raised was reported; most likely the monitor extension had raised it
  first (inferred from the events, not seen on a device). Do not read activation from it on those builds; use
  `blocking_enabled` with `first_block_created`. Since P3-30 any shield found up
  counts, so such an install sends it once after updating, dated late, with
  its `tl_first_shield` milestone.

## Features

| Event | Props | Fired when |
| --- | --- | --- |
| `notification_permission_result` | `result` (`granted`/`denied`/`prompt`/`error`), `prior` (permission before asking), `source` (`prompt`/`settings`/`today`, the one-time suggestion on Today since 1.3/`trial_reminder`, the paywall's reminder ask since P2-05b; `onboarding`, the first run's reminders step) | reminders were turned on, or the native paywall asked for its day-5 trial reminder, and iOS answered. Only `prior = prompt` means the system dialog was shown; with any other `prior` iOS answered without asking |
| `focus_started` | `duration_min` (`25`/`50`/`90`; `30`/`45`/`60` for the first run's lock), `source` (`try_now` for that lock, absent otherwise) | a focus session is started |
| `focus_ended` | `reason` (`cancelled`/`start_failed`/`completed`), `duration_min`; `elapsed` (time-in-foreground buckets) when cancelled or failed | the session is cancelled, native refused to start it (no focus apps chosen or, since 1.3, iOS has no schedule left to end it with), or it ran its full length (reported when it ends with the app open, otherwise at the next launch; only for sessions started by 1.1 or later) |
| `scheduled_block_changed` | `action` (`added`/`edited`/`enabled`/`disabled`/`deleted`; `snoozed`/`unsnoozed` since P3-20, a block put on a break or brought back), `blocks` (`0`/`1`/`2`/`3+`, after the change) | a scheduled block is changed |
| `strict_mode_changed` | `enabled` | Strict Mode is switched on or off |
| `emergency_pass_used` | `strict_mode` (armed at the time) | the day's Emergency Pass is used |
| `shield_customized` | `setting` (`theme`/`message`), `theme` or `has_message` | block screen settings (P1-03); never the message text |
| `widget_mark_done` | `item_type` (`task`/`daily`/`unknown`), `outcome` (`completed`/`open_scanner`/`dropped_expired`/`dropped_unknown_item`/`dropped_already_done`/`dropped_not_offered`) | a "mark done" tap from a widget was read by the app (P1-05). The completion itself is also recorded by `completeTask` / `checkoffDaily`. `dropped_not_offered`: the item exists but is not one the widget shows a button for (not locking, or a daily not due today). No item id, no title |
| `mac_notice_viewed` | `source` (`blocker`/`onboarding`) | the notice "Blocking works on iPhone and iPad" appeared on a Mac (the iPad app on Apple silicon, where Screen Time cannot block apps): on the Blocker tab, or on the onboarding's Screen Time step in place of the access request. At most once per app session, whichever screen showed it first. Sent by native code only (`MacNoticeCard` in `TaskLockKit`) |
| `ipad_tip_dismissed` | none | the iPad tip on the To-Dos tab ("Use it on your iPhone too") was closed. Shown on an iPad (not on a Mac) until it is closed once; `tl_ipad_tip_dismissed` keeps it closed. Sent by native code only (`IPadTip` in `TaskLockKit`) |
| `milestone_earned` | `milestone` (`day_one`, `streak_3` ... `streak_100`, `tasks_1` ... `tasks_500`, `routines_10`/`_100`/`_500`, `first_schedule`, `sleep_lock`, `calendar_lock`, `january_hat`) | a milestone is reached (P3-14), once per milestone per install; several reached at once send one event each |
| `sleep_lock_changed` | `action` (`enabled`/`edited`/`disabled`), `source` (`blocker`/`onboarding`), `hours` (the night's length, rounded down), `level` (`wind_down`/`all_night`, since P3-54) | the nightly lock is turned on, its times or level changed, or turned off (P3-14). Its block also sends `scheduled_block_changed` |
| `calendar_lock_changed` | `action` (`enabled`/`disabled`/`calendars`, and since P3-70 `event_skipped`/`event_restored`), `calendars` (`0` for all, `1`/`2`/`3+`), `access` (`granted`/`denied` on `enabled`), `source` (`blocks`/`onboarding` on `enabled` and `disabled`, since P3-70) | the calendar lock is switched, its calendars changed or one event left out or taken back (P3-14). Never a calendar's name or an event's text |
| `waiting_room_finished` | `outcome` (`unlocked`/`left`), `seconds` (`10`/`30`/`60`, the wait set; `15`/`30`/`60`/`120`/`300` with `ends`), `ends` (`schedule`/`sleep`/`focus`/`switch`, since P3-54, `calendar` since P3-70: the running lock the wait was for; absent for an emergency pass) | the pause before an emergency pass ends: the pass was used, or the room was left before or after the wait (P3-14) |
| `uninstall_lock_changed` | `enabled` | "Prevent uninstall while blocking" was switched on or off in the Profile tab (P3-20), or switched on in the first run's step (P3-24). Premium only since P3-27: without it the switch opens the paywall (`paywall_viewed`, `source: settings`) and sends nothing, and the first run's `uninstall_lock` step is shown to subscribers only. A switch-off refused while a shield is up sends nothing |
| `streak_intro_viewed` | `state` (`no_streak`/`first_streak_unlocked`/`finished`: the end screen's state, from the best streak running when it appears: 0, 1, or more) | the one-time streak introduction appeared (P3-21): after the check-off that starts the first streak, or at a foreground for a user who already has one. Once per install (`tl_streak_intro_shown`); never during the onboarding or over another cover |
| `streak_intro_completed` | `held` (true when the hold lit the flame, false when it was skipped) | the streak introduction was closed with its Done button (P3-21) |
| `app_error` | `kind`, `name` | the error's name only, once per kind and name per session, and the review prompt's error reading (no prompt right after one). The web layer's surfaces (error boundary, unhandled rejection, window error) died with the web view in P3-08. The native senders, added by the follow-ups of the final migration audit through `Telemetry.trackError(kind:name:)`: **`store`** with `name` `list_not_fully_readable` (a write refused because the list holds an element this build cannot read, or is no list at all), `value_not_readable` or `other` — from every save the store refuses: the Tasks, Dailies and Habits tabs, the Blocker tab's blocks and focus start, the routine builder, the widget drain and the freeze driver (`SaveRefusal` in the kit); and **`backup`** with `restore_failed` (the first run's restore of the automatic backup) or `import_failed` (the Settings tab's import). A file that is not a backup is the user's pick and is not sent. No stored key, no count and no file content: the name is the store's own case |
| `lock_schedule_failed` | `family` (`midnight`/`timed`/`block`/`window`/`focus`/`pass`), `reason` (`full`/`interval`/`dates`/`unauthorized`/`other`) | iOS refused to register one of the lock's schedules (P3-29), so that lock will not turn by itself while the app is closed. `full`: the app monitors as many as iOS allows. `window` is a calendar event's or the rest of a block after its break; those only take the room that is left, so `window` with `full` is expected for a crowded calendar. Sent for what is still refused after room was made, once per family and reason per process, and for all but `focus` and `pass` only with Screen Time access |
| `lock_out_of_step` | `context` (`tasks`/`schedule`/`focus`), `state` (`missing`: the apps should be locked and are not; `stuck`: they are locked and nothing asks for it) | the app started or came to the front and a shield was not what the app had last told the monitor extension to keep (P3-29); the app repairs it right after. Not judged within five minutes of a change of the lock, in the day's last minute, during or just after an emergency pass, or without Screen Time access. Once per context, state and day per process. iOS wakes the monitor only while the device is in use, so opening Steadlock first thing in the morning can report a `missing` or a `stuck` that was seconds from being right, and a block iOS refused (one under 15 minutes) can read as `stuck`. An iCloud change that wakes the app on an unused device can, rarely, do the same: compare the rate between builds rather than reading one event as a failure |
| `app_crashed` | `kind` (`watchdog`/`sigill`/`sigtrap`/`sigabrt`/`sigkill`/`sigbus`/`sigsegv`/`other`), `crashed_build` | iOS's MetricKit handed over the report of an earlier crash (P3-29), at most ten per delivery. It arrives at a later launch, possibly of a newer build: `crashed_build` is the build that crashed, `build` the one that reports. Someone who never opens the app again is not counted. Never the call stack or the report's text |

## iCloud sync

| Event | Props | Fired when |
| --- | --- | --- |
| `sync_enabled` | none | the user turned the iCloud Sync switch on in Settings (Backup & Data) |
| `sync_disabled` | none | the user turned it off there. A "Reset app data" or an iCloud data deletion in iOS Settings also turns sync off on the device, and sends nothing |
| `sync_error` | `kind` (`quota` / `account` / `zone` / `write` / `other`), `code` (from 1.3 on; absent for `write`) | a sync failure, once per kind and code per app session (`CloudSync.trackError`): `quota` iCloud is full, `account` no usable iCloud account, `zone` the record zone was missing, `write` the stored list could not be written (not a list), `other` any other CloudKit error. `code` is the number of the `CKError.Code`: `12` (`invalidArguments`) on every install that has items means the record type or a field is missing in CloudKit's Production schema. From 1.3 on, the network and busy errors CKSyncEngine retries by itself are not sent. Never the error's message, a record, an item or a count |

The sync carries the user's items through the user's own iCloud private
database; none of it reaches telemetry. Sync is on by default, so these
events count only the switch's changes, not who syncs.

## Stored on the device for telemetry

These are Capacitor Preferences keys. They never leave the device; events
carry only the buckets above. All are optional and newer than 1.0: an older
build ignores them, and a missing or corrupted value starts over.

Since P2-08b, on a device `tl_install_date`, `tl_usage_stats`,
`tl_first_locking` and `tl_telemetry_once` are written by native code
(`Telemetry` in `ios/App/TaskLockKit`) in the formats below, and the web layer
asked it instead of touching them: a key has one writer. In a browser the web
layer kept them itself, until P3-08 removed it; since then native is the only
writer everywhere.

| Key | Content |
| --- | --- |
| `tl_install_date` | JSON string: the local day this build first ran (`"2026-12-04"`), or `"pre"` when a key the 1.0.0 release wrote was already present (`KEYS_1_0_0` in `src/lib/telemetryUsage.ts`) |
| `tl_usage_stats` | JSON `{ v: 1, lastOpenAt, day, opensToday, activeDays }` |
| `tl_focus_telemetry` | JSON `{ id, ended }`: the focus session this build reported as started, so its end is reported once |
| `tl_first_locking` | JSON `{ user_set }`: the install's first locking item's `user_set`, for `first_shield_applied` (P1-14). Written only when `first_block_created` fires, so an install whose first locking item predates P1-14 never has it |
| `tl_telemetry_once` | JSON array of milestone events already sent (`trackOnce`, since PR #27). Both layers keep an element that is not an event name, and write the others back unchanged; `tl_telemetry_once.mixed.json` is that shape, read by both test layers |
| `tl_paywall_reason_asked` | JSON `{ "v": 1 }`: the dismiss question has been shown on this install (P1-17). Any value present counts as asked, so it's never asked twice |
| `tl_review_prompt` | JSON `{ v: 1, unlockDays, lastUnlockDay, lastRequestedAt, lastRequestedVersion }`: distinct days with an unlock, and the last review request (P1-17). Unreadable data starts over, which only delays a request |
| `tl_rc_attributes` | JSON `{ v: 1, sent, pending }`: the RevenueCat attribute values confirmed, and those asked for but not written yet (P1-17). Never sent to Aptabase |
| `tl_page_session` | JSON `{ v: 1, loadedAt, aliveAt, visible, screen, lastAction, lastActionAt, lastNative, inFlight, ui, restoreCount, chain, reloadIntent }`: the current page's record, so the next load can tell a web view reload from a cold start and put the UI back (P1-13). Enums, booleans and times only; it is also what `webview_reloaded` is built from |

PostHog keeps its own state in the web view's `localStorage` (not
Capacitor Preferences): `ph_<project key>_posthog`, with the anonymous or
identified distinct_id, `$device_id`, the session ids and whether the
install is identified (P1-18). Losing it is harmless (see Persistence above).
On a device, since P2-08b, it lives in the app's `UserDefaults` under
`tasklock.telemetry.identity` instead.

## App Privacy

### Since P1-18 (PostHog): what Ali must update in App Store Connect

App Privacy → Data Types, for this version:

- **Identifiers → User ID**: collected, **linked to the user**, purpose
  **Analytics** (and App Functionality if already declared for
  RevenueCat), **not used for tracking**. RevenueCat's anonymous app user ID
  is now sent to PostHog as well as to RevenueCat.
- **Usage Data → Product Interaction**: collected, **linked to the user**
  (it is keyed to that User ID in PostHog), purpose **Analytics**, **not
  used for tracking**. If it was declared "not linked" for Aptabase, it has
  to change to linked: one data type has one answer.
- **Purchases → Purchase History**: `plan` (`trial` / `premium`) now goes
  to PostHog on a user ID too. If Purchase History is already declared for
  RevenueCat as linked, add Analytics as a purpose; if not, decide whether
  `plan` counts (Ali to decide).
- **Location**: not collected. The app sends no location (the `country`
  property is the region chosen in Settings, not where the device is), and
  `$geoip_disable` on every event stops PostHog from deriving one from the
  IP. With "Discard client IP data" on (pre-release checklist above), the IP
  isn't stored either.
- **Tracking**: still **no**. Nothing is combined with other companies' data
  for advertising, and no data broker is involved; no ATT prompt is needed.
  That holds for everything on this page. Counting installs from ads is separate
  from telemetry and off by default; a build that has it on answers differently, see
  [ad-measurement.md](ad-measurement.md).
- The privacy policy (PRIVACY.md and the hosted page) names PostHog as a
  processor and describes the identifiers. The in-app Settings note and the
  App Store description no longer say "anonymous" (P1-18); they ship with
  the same release.

### P3-29 (crashes and the lock's health)

- **Diagnostics → Crash Data**: collected since the build that ships
  `app_crashed`, **linked to the user** (PostHog's User ID), purposes
  **Analytics** and **App Functionality**, **not used for tracking**. The
  app's privacy manifest says the same. Ali updates App Store Connect when
  that build is submitted.
- **Diagnostics → Other Diagnostic Data**: `lock_schedule_failed`,
  `sync_error`, `app_error`, `offerings_unavailable` and the other failure
  events, **linked to the user**, purposes **Analytics** and **App
  Functionality**, **not used for tracking**. Same place, same moment.
- **Identifiers → Device ID**: RevenueCat's SDK sends Apple's vendor
  identifier with its requests, and with the feedback notifications PostHog
  stores the device's push token. **Linked to the user**, purpose **App
  Functionality**, **not used for tracking**. The manifest lists both types.

### P1-17

- Aptabase: the new events and props are coarse usage data about how the
  app is used (product interaction), like the existing ones: no identifier,
  no free text, no dates finer than an ISO week. **Ali to decide:** `plan`
  (`trial` / `premium`) is derived from the purchase state, so whether
  **Purchases → Purchase History** now has to be declared for Aptabase too
  (likely "not linked to the user", since Aptabase has no identifier).
- RevenueCat: the subscriber attributes are product interaction data
  attached to RevenueCat's app user ID, the same ID as the customer's
  purchase history. **Ali to confirm in App Store Connect → App Privacy**
  whether Usage Data → Product Interaction now has to be declared as
  collected for Analytics and *linked to the user* (it is joined to a
  purchase identifier), alongside whatever is declared for RevenueCat today.
  The question is also in PR #64.

## Testing

The web test files this section named until P3-08 went with the web tree. The
same rules are held now by XCTest classes in `ios/App/TaskLockTests` and by
the script suites under `scripts/` (Vitest); each class below was read
against the rule it is named for.

- Context, queueing and lifecycle (the web `telemetry.test.ts`):
  `TelemetryTests`: the launch events in order, one process launch, the fifty
  events that wait for the keys, a build without a key, a debug build, the
  once-set, the install date (`pre` for an install that already had data),
  the first locking item's marker, and the identity and person properties
  that wait for the keys. The web view's reload tag went with the web view
  (`webview_reloaded` has no sender since P3-08); `PageSessionRecordTests`
  holds the stored page record's model, which stays because its key stays.
- Buckets, usage counters, properties and identity (the web
  `telemetryBuckets.test.ts`, `telemetryUsage.test.ts`):
  `TelemetryParityTests`, held to the `telemetry-*.json` fixtures under
  `src/lib/__fixtures__`: the names in `telemetry-events.json`, the bucket
  edges and the local day, the install date and the open count, the cohort
  properties, the property sanitizer, the person-property allowlist and the
  identity rules. `LegacyPreferencesTests` loads the 1.0 and 1.1 Preferences
  fixtures.
- Each store event sent once (the web `useStore.test.ts`):
  `TaskTelemetryTests` and `ItemTelemetryTests` (in `TaskWriterTests.swift`),
  with the once-per-install `first_block_created`.
- P1-17: the cohort and `plan` on every event (`TelemetryTests`), the bucket
  edges (`TelemetryParityTests`), `plan` from the customer info
  (`PaywallRulesTests`), the RevenueCat attributes and their PostHog mirror
  (`RevenueAttributesRulesTests`, in `StoredValueLeniencyTests.swift`), the
  dismiss-reason question and the review prompt (`ReviewPromptTests`).
- P1-18: `PostHogClientTests`: one capture request per event with PostHog's
  own properties and `$geoip_disable`, an app property never standing in for
  one of PostHog's, the anonymous identity and the RevenueCat identity
  switch, the person-property allowlist, one request at a time, the queue of
  a hundred, a request with no answer sent again once, a refused one never
  and one that fails twice let go of. `TelemetryTests` holds PostHog off in a
  debug build and off without the Aptabase key.
- `app_error`'s once-per-kind-and-name rule and the review prompt's error
  reading: `ReviewPromptTests` and `SaveRefusalTests`. The paywall's events
  and their properties: `PaywallModelTests`.
- P3-29: `LockHealthTests` (in `TelemetryTests.swift`): when a shield counts
  as missing or stuck, the grace, the pass, one report per problem, and the
  words a crash report is turned into.
- On a device: `docs/qa/regression.md`, section 7, carries what the e2e specs
  `telemetry.spec.ts` and `posthog.spec.ts` showed. The web recorder
  (`window.__tlTelemetryEvents`) went with the web view; nothing replaces it,
  and nothing needs to: the rows read the providers' own views.
- `scripts/telemetry-doc.test.mjs` holds this document to the code: a row for
  every event in the fixture, and the rows the older tasks pinned.
