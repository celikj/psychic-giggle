# Native onboarding plan

Use the [P2-03 research](onboarding-paywall-patterns.md) to give each question a visible consequence. Distraction categories become reminders next to Apple's picker. The estimate feeds a clearly labelled scenario. The goal shapes the recommendation and can preselect the first item's recurrence. The user confirms the item before the app saves it.

The plan screen reflects the answers and previews the app restriction before the permission prompt, so the user knows what to expect. Keep the short path to a working block from P1-14. Give Skip and Set up later the same roles as in React so a user who declines the quiz or permission can still finish setup. D11 keeps the purchase offer after the first qualifying unlock.

The plan adopts these patterns from the research:

- Ask three questions with visible consequences, then play the answers back in the personal plan.
- Label the time projection as an estimate and preview the shield before the permission prompt.
- Offer Skip and Set up later. Keep separate permission and picker actions, including a path for recovery after denial.
- Show the first block during the first session, before any purchase offer. Keep the existing telemetry event names and keep answers on the device.

## English source copy

Use the keys below as the source for P2-07's String Catalog. Text in braces is a format argument. Resolve `{appName}` using P1-07's `AppBrand.displayName` in Swift and `APP_DISPLAY_NAME` for web parity. Use locale-aware formatting and plural variants for counts and durations. Keep every choice separately translatable. Reuse these common labels across screens.

| Key | English |
| --- | --- |
| onboarding.continue | Continue |
| onboarding.skip | Skip |
| onboarding.not_now | Not now |
| onboarding.setup_later | Set up later |
| onboarding.progress | Step {step} of {total} |
| onboarding.back | Back |

### 1. Distractions

| Key | English |
| --- | --- |
| onboarding.distractions.title | What tends to distract you? |
| onboarding.distractions.body | Pick any that fit. We'll remind you of your choices when you choose apps to block. |
| onboarding.distractions.social | Social media |
| onboarding.distractions.video | Videos |
| onboarding.distractions.games | Games |
| onboarding.distractions.news | News |
| onboarding.distractions.other | Something else |

### 2. Daily screen time estimate

| Key | English |
| --- | --- |
| onboarding.estimate.title | How much time do you spend on your phone each day? |
| onboarding.estimate.body | A rough guess is fine. Use hours and minutes. |
| onboarding.estimate.hours | Hours |
| onboarding.estimate.minutes | Minutes |
| onboarding.estimate.unknown | I'm not sure |
| onboarding.estimate.invalid | Enter a time between zero and 24 hours. |

Keep hours and minutes optional as an answer. An explicit zero and an unanswered question have distinct meanings.

### 3. Goal

| Key | English |
| --- | --- |
| onboarding.goal.title | What would you like to make time for? |
| onboarding.goal.body | We'll use this to suggest how to start. |
| onboarding.goal.finish_task | Finish a specific task |
| onboarding.goal.build_routine | Build a daily routine |
| onboarding.goal.make_focus_time | Make time to focus |
| onboarding.goal.none | Decide later |

### 4. Projection

| Key | English |
| --- | --- |
| onboarding.projection.title | Make time for what matters |
| onboarding.projection.assumption | This estimate assumes you redirect one tenth of your guessed daily screen time, up to 30 minutes a day. |
| onboarding.projection.week | You could reclaim about {duration} a week. |
| onboarding.projection.zero | Your estimate is too low for a useful time projection. |
| onboarding.projection.unknown | You can make a plan without a screen time estimate. |

`projectReclaimedTime` takes estimated minutes per day. For finite inputs from 0 to 1,440 inclusive, take one tenth, round down to a whole five-minute increment, and cap the daily estimate at 30 minutes. Multiply the rounded daily figure by seven. For example, 180 minutes/day yields a projection of 15 minutes/day or 105 minutes/week. Zero and estimates below 50 minutes/day use the zero copy. Omit the figure for missing, negative, non-finite or impossible inputs above 24 hours/day. This is a scenario based on a guess. The UI displays no measured reduction, before-and-after chart or lifetime extrapolation.

### 5. Personal plan

| Key | English |
| --- | --- |
| onboarding.plan.title | Your first blocking plan |
| onboarding.plan.distractions | Apps to consider: {categories} |
| onboarding.plan.estimate | Your daily screen time estimate: {duration} |
| onboarding.plan.goal | Your goal: {goal} |
| onboarding.plan.task | Start with one task you want to finish today. |
| onboarding.plan.routine | Start with one daily routine. |
| onboarding.plan.focus | Start with a task that will give you time to focus. |
| onboarding.plan.preview_title | What you'll see when an app is blocked |
| onboarding.plan.preview_body | Finish your locking item to open the apps you chose. |
| onboarding.plan.start | Set up blocking |

Omit summary rows with no answer. Display the projection only when positive, using the same scenario label. Preserve the order of unique distraction choices and display those choices as picker hints. Let the user select the actual apps and categories in Apple's picker. A routine goal defaults the first item to Every day. All other goals default it to Today. Both are editable. The preview is an example inside the app.

### 6. Screen Time permission and picker

| Key | English |
| --- | --- |
| onboarding.setup.title | Turn on app blocking |
| onboarding.setup.body | {appName} uses Apple Screen Time to block apps system-wide. Apple will ask you to allow access. |
| onboarding.setup.privacy | {appName} never sees which apps you use, or for how long. |
| onboarding.setup.control | You pick exactly which apps get locked. |
| onboarding.setup.local_data | Your tasks and routines stay on this iPhone. |
| onboarding.setup.access | Allow Screen Time access |
| onboarding.setup.retry | Try again |
| onboarding.setup.denied | Screen Time access wasn't allowed, so {appName} can't block apps yet. Tap “Try again” to allow it — if no prompt appears, check Settings › Screen Time. |
| onboarding.setup.picker_title | Choose apps to lock |
| onboarding.setup.picker_body | Pick the apps that pull you away most. You can change them anytime on the Blocker tab. |
| onboarding.setup.picker_action | Choose apps |
| onboarding.setup.change_apps | Change apps |
| onboarding.setup.selected | Selected apps and categories: {count} |
| onboarding.setup.picker_cancel | Cancel |
| onboarding.setup.picker_done | Done |

Preserve [the #27 authorization contract](../../src/lib/screenTimeAuth.ts). A resolved approval or the refreshed approved state wins. Cancellation and the legacy denied-status fallback use the denial copy above. A known failure uses its existing English recovery message from `authFailureMessage`, with its stable native code. Unknown failures use the generic recovery message. Keep the English error text and its recovery directions as catalog source, using the following keys. Retry and Set up later remain available after denial or failure.

| Key | English |
| --- | --- |
| onboarding.setup.error.no_passcode | Apple requires a device passcode before granting Screen Time access. Set one in Settings › Face ID & Passcode, then try again. |
| onboarding.setup.error.unauthorized | Screen Time hasn't authorized {appName} on this device. Tap “Try again”, or check Settings › Screen Time. |
| onboarding.setup.error.restricted | Screen Time access is restricted on this device, for example by a parent or a device management profile. |
| onboarding.setup.error.conflict | Screen Time is already being managed by another app or by Family Sharing on this device. |
| onboarding.setup.error.invalid_account_type | Screen Time access needs you to be signed in to iCloud. Check Settings › [your name], then try again. |
| onboarding.setup.error.network | Couldn't reach Apple to confirm Screen Time access. Check your connection and try again. |
| onboarding.setup.error.unavailable | Screen Time isn't available on this device right now. Please try again later. |
| onboarding.setup.error.default | Something went wrong while asking for Screen Time access. Please try again. |

After approval, render the picker button. Present the picker only on that separate tap, after the system permission sheet is dismissed. Cancellation keeps the previous selection. Verify approved status and a positive saved selection count before continuing as configured. Set up later goes to the first item without claiming an active block. Replay follows the same permission and picker behavior, then returns to the previous screen.

### 7. First locking item

| Key | English |
| --- | --- |
| onboarding.first_item.title | What will you finish first? |
| onboarding.first_item.body | Your chosen apps stay locked until this is done when blocking is set up. |
| onboarding.first_item.deferred | You can finish setting up app blocking later from the Blocker tab. |
| onboarding.first_item.placeholder | Something you want done |
| onboarding.first_item.ideas | Ideas |
| onboarding.first_item.homework | Finish my homework |
| onboarding.first_item.project | Work on my project for an hour |
| onboarding.first_item.kitchen | Clean up the kitchen |
| onboarding.first_item.routine | Morning routine |
| onboarding.first_item.when | When |
| onboarding.first_item.today | Today |
| onboarding.first_item.daily | Every day |
| onboarding.first_item.starts_at | Locks from |
| onboarding.first_item.time | Start time |
| onboarding.first_item.save | Lock until it’s done |
| onboarding.first_item.failed | That couldn't be saved. Please try again. |

Port [P1-14's first item contract](../../src/lib/firstSession.ts) for validation, today versus daily, the daily time and typed versus suggested origin. Creation goes through the web store (see [One writer per key](#one-writer-per-key)), so the current task and daily rules, free limits, stable IDs and their events apply unchanged. Disable submission while the save is pending and advance only after a successful save. Keep Not now. Whenever Screen Time access is approved, this step shows Choose apps or Change apps and the selected count, as React does, including after Set up later. After saving the item or choosing Not now, read P1-14's live Try Now eligibility. `none` ends onboarding with `unavailable`. Any other state goes to Try Now, even if setup was deferred earlier.

### 8. Try Now

| Key | English |
| --- | --- |
| onboarding.try_now.title | Try a lock now |
| onboarding.try_now.body | Lock your chosen apps for a short while, then try opening one to see what happens. It ends on its own. |
| onboarding.try_now.duration | Lock length |
| onboarding.try_now.start | Lock for {duration} |
| onboarding.try_now.locked | Your apps are locked |
| onboarding.try_now.locked_until_done | Open one of them to see the block screen. They open again when your locking item is done. |
| onboarding.try_now.running | Open one of them to see the block screen. This lock ends on its own. |
| onboarding.try_now.remaining | Time left |
| onboarding.try_now.end_early | End lock early |
| onboarding.try_now.ended_title | Lock ended |
| onboarding.try_now.ended_body | Your apps are open again. Next time they lock until your first item is done. |
| onboarding.try_now.failed | The lock couldn't start. You can start one anytime from Focus Session on the Blocker tab. |

If the first item already blocks, show its result immediately and finish as `locked_by_item`. Otherwise use the existing focus lock with the 30, 45 and 60 minute choices from P1-14. Claim `started` only on a successful native start. A refusal stays on the offer and displays the failure copy. Not now finishes as `declined`. When the step opens, preset the outcome as React does (`initialTryNowOutcome`): a focus lock that is already running counts as `started`, an item that already blocks as `locked_by_item`, and an untaken offer as `declined`. When the short lock runs, show the timer, Continue and End lock early. Keep the outcome as `started` once it has run. The normal home flow resumes after onboarding.

## Opening-structure additions

The flow now follows the category's established structure in full: an opening screen, a quiz of one question per screen with a reply to every answer, a short beat that plays the answers back while the plan is "put together", the plan, Screen Time, then reminders, then the first item and Try Now. Every sentence and visual is this app's own. The step order and positions are in [telemetry.md](../telemetry.md); the rules are in `OnboardingFlow` and its fixture.

- Each question has a reply that appears under the choices once an answer is given; Continue moves on. The estimate's reply depends on the guess: under two hours, under four, or more. "I'm not sure" gets no reply.
- The priority and the self description are optional (Skip this question). They are local only, like every other answer: they add a row to the plan and put the most fitting idea first on the first-item step (`OnboardingFlow.orderIdeas`: the priority's idea, then the self description's, then the rest).
- `building` lists the given answers, ticking one row at a time, then moves on by itself (faster with Reduce Motion). It has no Back or Skip, and Back from the plan passes over it.
- `notifications` turns reminders on through the app's one `ReminderScheduler` (`source: onboarding`), which asks iOS. It is passed over unseen when reminders are already on or iOS has them turned off, and never shown in a replay. It has no Back: setup's writes are already done.

### Opening (`welcome`, step 1)

| Key | English |
| --- | --- |
| onboarding.welcome.title | Finish first. Then scroll. |
| onboarding.welcome.body | {appName} keeps your distracting apps locked until the things you planned are done. |
| onboarding.welcome.start | Get started |

### Replies to the distractions (step 2)

| Key | English |
| --- | --- |
| onboarding.distractions.reply_social | Feeds are built to keep you scrolling. A lock that waits for a finished task breaks that loop. |
| onboarding.distractions.reply_other | Good to know. You'll pick the exact apps in a moment. |

### What matters most (`priority`, step 3)

| Key | English |
| --- | --- |
| onboarding.priority.title | What matters most to you right now? |
| onboarding.priority.body | Pick one. It shapes the ideas we suggest. |
| onboarding.priority.focus | Getting focused work done |
| onboarding.priority.sleep | Sleeping better |
| onboarding.priority.presence | Being there for people |
| onboarding.priority.calm | A calmer mind |
| onboarding.priority.reply_focus | Deep work needs a quiet phone. Your locks will guard that time. |
| onboarding.priority.reply_sleep | Late scrolling costs sleep. An evening routine that locks your apps can help. |
| onboarding.priority.reply_presence | The people around you will notice. Fewer taps, more time with them. |
| onboarding.priority.reply_calm | Less checking, less noise. A calmer day starts with fewer pulls on your attention. |
| onboarding.skip_question | Skip this question |

### Self description (`identity`, step 4)

| Key | English |
| --- | --- |
| onboarding.identity.title | Which describes you best? |
| onboarding.identity.body | This helps us suggest a first task. |
| onboarding.identity.student | Student |
| onboarding.identity.working | Working |
| onboarding.identity.creative | Creative |
| onboarding.identity.caregiver | Parent or caregiver |
| onboarding.identity.other | Something else |
| onboarding.identity.reply_student | Homework first, scrolling after. That's exactly what locks are for. |
| onboarding.identity.reply_working | Finishing the important task before the feed is a habit that pays off. |
| onboarding.identity.reply_creative | Time to make things is worth protecting. Your apps can wait. |
| onboarding.identity.reply_caregiver | Your time is in demand. Locks help keep some of it yours. |
| onboarding.identity.reply_other | Whatever your days look like, the rule is the same: finish first, then open. |

### Replies to the estimate and the goal (steps 5 and 6)

| Key | English |
| --- | --- |
| onboarding.estimate.reply_low | That's already moderate. A few well placed locks will keep it that way. |
| onboarding.estimate.reply_mid | That's a typical day for many people. Small locks add up fast. |
| onboarding.estimate.reply_high | That's a big part of your day. Let's take some of it back, one finished task at a time. |
| onboarding.goal.reply_finish_task | One finished task is the quickest way to feel the difference. |
| onboarding.goal.reply_build_routine | Routines stick when there's a reason to do them. Your apps will be that reason. |
| onboarding.goal.reply_make_focus_time | Focus time works best when the phone can't interrupt it. |

### Building the plan (`building`, step 8) and the plan's new row

| Key | English |
| --- | --- |
| onboarding.building.title | Putting your plan together |
| onboarding.building.lock | Preparing your first lock |
| onboarding.plan.priority | What matters most: {label} |

### Reminders (`notifications`, step 11, first runs only)

| Key | English |
| --- | --- |
| onboarding.notifications.title | Get a heads up before a lock |
| onboarding.notifications.body | A reminder when a timed routine starts, so a lock never catches you off guard. |
| onboarding.notifications.routines | Only about your own tasks and routines |
| onboarding.notifications.settings | Turn them off anytime in Settings |
| onboarding.notifications.turn_on | Turn on reminders |

### New first-item ideas

| Key | English |
| --- | --- |
| onboarding.first_item.wind_down | Get ready for bed |
| onboarding.first_item.call | Call someone I care about |


### The full flow (P3-12, second pass; replaced by P3-16 below)

The flow now covers every part of the category's established onboarding,
in this app's own words and visuals. In order:

1. `welcome`, with a restore-purchases link (first runs).
2. `attribution`: where the user heard of the app. The only answer sent
   anywhere: the person property `acquisition_channel`, once.
3. `install_reason`, `distractions`, `priority`, `identity`, `age`, each with
   a reply.
4. `screen_time_estimate`, `goal`, `projection` (years of the rest of a life
   counted to 80 when the age is known, days a year otherwise).
5. `good_news` (the user's own figure as the bad news, then the good news) and
   `facts` (hours a week, days a year, months a decade, from the estimate).
6. `building`, `personal_plan`, `commitment`, `how_it_works` (three pages),
   `screen_time_intro` (what the permission is for), then `setup`.
7. After setup, first runs only and without Back: `block_wizard` (a first
   scheduled block from a preset or the user's times) and `sleep` (a nightly
   lock from bedtime to wake-up), both passed over after Set up later;
   `streaks`, `milestone` (the "Day one" badge, revealed), `notifications`,
   `widget` (how to add it).
8. `first_item`, `try_now`.

Not built, because the app has no accounts or server: sign-in and account
restore, friends and contacts, referrals, and the school flow (school list,
school email check, rewards).

### The other app's structure (P3-16)

Ali, 2026-12-19: the P3-12 flow was too crowded. It now follows the other
app's onboarding screen for screen, in this app's own words and visuals: one
question or one idea per screen, no reply under the answers. In order:

1. `welcome` (restore link on first runs), `attribution`, `install_reason`,
   `age`, `screen_time_estimate` (a slider from 1 to 10 hours with a selection tick per half hour, or "I'm not sure").
2. `screen_time_permission`: access asked early, over a drawn stand-in for
   Apple's prompt; a refusal shows why and can be passed.
3. `building` (a ring that fills, then on by itself), `good_news`,
   `projection` (years of life at this pace), `saving` (the years, or days a
   year, won back), `commitment`, `how_it_works` (three pages), `facts`.
4. First runs only, no Back: `paywall` (Premium, can be closed; replaces the
   offer at the end) and `notifications`.
5. `app_selection` (the picker; access again if still missing), then
   `first_item` on first runs.

Left out of the onboarding, kept in the app: distractions, priority, self
description, goal, personal plan, the Screen Time explainer, the schedule and
sleep wizards, streaks, the first milestone, the widget guide and Try Now.

### Opal 3.145's structure (P3-22)

Ali, 2026-12-20: the first run takes Opal 3.145's onboarding as its reference
(its screens, order, density, button placement and feel; never its name,
wording, images or features), in a dark, cinematic look of this app's own:
the category's standard skeleton in the atmosphere of a dark cinema. The
screens are `OnboardingScreens.swift` and the model `OnboardingModel.swift`,
in the kit; the App target does what only it can (`AppOnboardingServices`).
In order:

1. `welcome`: the tagline types itself out ("Finish first. Scroll later."),
   the padlock sits shut in the beam, Get started, Skip, the restore link.
2. `get_done`: what you would like to get done, eight rows, several allowed.
3. `questions`: three questions on one screen (tasks left unfinished in a
   week, the screen time slider, the occupation), or "I'm not sure".
4. `projection`: the time you could win back this year, counted up.
5. `attribution`, `screen_time_permission` (access asked; a refusal can be
   passed).
6. First runs only: `paywall` (once, right after access, as the reference
   places it), `how_it_works` (two cards, the first a looping demo),
   `first_item` (the first locking task with the app picker),
   `first_lock_check` (try a blocked app; then the yes-or-no rating ask),
   `notifications`, `widget`.

A first run saves its screen (`tl_onboarding_progress`) and returns to it
after a kill, never to the paywall or the lock check. Left out since P3-22:
the install reason, the age band, the calculating beat, the good and bad
news, the saving and facts screens and the commitment.

## P1-17 RevenueCat milestones

| Moment | Values sent |
| --- | --- |
| Skip on the first-run plan | `tl_onboarding: skipped` immediately |
| Finish a first run | `tl_onboarding: completed` if the plan was followed, or `skipped` if Skip was used. `tl_first_item: typed`, `suggestion` or `none`, based on the saved first item. `tl_try_now: started`, `declined`, `locked_by_item` or `unavailable`, based on the final outcome. |
| Settings replay | No milestone update, including when Skip is tapped. |

The first value per key wins. Finishing after Skip adds the first-item and Try Now outcomes without changing `tl_onboarding` to `completed`. The Skip decision lives in the native onboarding state, which a WebView reload does not reset, and its `skipped` value is delivered when Skip is tapped. If no item was created, send `none`. If Try Now was omitted, send `unavailable`. The TypeScript reference `onboardingMilestones` returns the completion payload from the final state and item origin. Send only these three enum values.

Until P2-05 moves RevenueCat configuration into Swift, P2-04b should add a native-to-web bridge event named `onboardingMilestones`. Register its listener during web initialization, even when native owns the onboarding screen. Deliver Skip and completion in order. Hold the payload until the JS listener is ready and acknowledge each receipt after the existing `revenueAttributes.setOnce` has recorded it. On a WebView reload, redeliver any unacknowledged payload before later milestones. Keep the JS helper as the single writer to `tl_rc_attributes`, using its existing sanitization, serialized first-value handling and pending RevenueCat writes. It can record an update before RevenueCat connects and retry the write later. Its existing PostHog mirroring forwards the same values as `onboarding`, `first_item` and `try_now` through the P2-08b telemetry entry point. Do not configure a second RevenueCat client or send a separate PostHog update from Swift. Include this bridge and its readiness and replay tests in P2-04b.

## What P2-04b builds

Port the state machine and copy into a SwiftUI flow hosted by the existing application. Native owns onboarding presentation. The web layer keeps writing every persisted key involved (below) until P3-01 moves the store (P3-02 since P3-01a; `tl_tasks` in P3-01b, where `create_first_item` still reaches the one writer through the web layer's `addTask`, see [the native Tasks plan](native-tasks-plan.md#2-one-writer-for-tl_tasks)). Start a native first run only after reading `tl_onboarded` and `tl_starter_done` through the shared store and after the backup check below. Preserve both flags on replay and for already-onboarded installs. On new installs, mark each flag only once its corresponding work is complete or explicitly skipped. Keep the existing starter routine builder reachable when it is still due, with its skip behavior, then verify old persisted fixtures before removing the replaced React onboarding screens.

### Step 0: the iCloud backup check

React asks to restore `Documents/tasklock_auto_backup.json` before the intro when `tl_onboarded` is false (`App.tsx`, `checkForExistingBackup`). The web layer keeps that check and its restore path unchanged, and asks native to present onboarding only after the check resolves (`firstRunEntry`). If no backup exists, the user declines, or the restore fails, the web layer requests a native first run. A successful restore saves `tl_onboarded` and reloads without presenting onboarding. Never present native onboarding while the check is pending. The first item would start the auto-backup (`useStore`), which overwrites the backup the user was about to restore, and a restore with its reload would run under a native screen that is still sending writes. Test the case where a backup is present and the flags are missing.

### The switch (P2-04b4)

On iOS, App.tsx calls the `Onboarding` plugin's `present({ mode })` where it used to show the React intro: after the backup check for a first run, and from Settings for a replay. If native can't present, the React intro opens instead. After a web view reload the page first asks `isPresented()`: a native onboarding still on screen stays, the backup check is skipped and the page holds its prompts back. The React intro remained in the browser build only (development and the Playwright suite, which runs in a browser) until P3-08 removed the web layer; from then on it is gone, and a refused onboarding presentation is retried at the next foreground (`FirstRunLaunch.presentDueOnboarding`).

### One writer per key

The native screens send commands over the bridge, and the web layer performs every write with its existing code. That keeps one writer per key, so the two orderings from the #69 review (an echo from an earlier setter in the same passive flush, and a `Store.set` already in the bridge that lands after a native write) cannot occur. It also leaves a third ordering out of reach: a native change event that arrives between a web render and its passive write effect clears the hook's pending flag and drops that web edit. The existing events also keep their props.

| Key | Writer in P2-04b | How native reaches it |
| --- | --- | --- |
| `tl_onboarded` | web (`finishIntro`; the backup restore) | `finish` command with the first item kind and the Try Now outcome |
| `tl_starter_done` | web (`finishIntro`; the starter builder) | through `finish`. The starter builder stays a React screen. |
| `tl_tasks`, `tl_dailies` | web (`addTask`, `addDaily`) | `createFirstItem` command with title, today or daily, time and origin. Await the reply before advancing. |
| focus session (Try Now) | web (`startFocus`, `cancelFocus`) | `startFocus` with 30, 45 or 60 minutes and `source: try_now`, and `endFocus`. Await the result before claiming `started`. |
| `tl_screentime_enabled` | web (`setEnabled`) | `apps_chosen` with the count and whether a selection existed before; the web layer applies React's first-selection rule (`blocking_enabled`, source `auto`) |
| `tl_rc_attributes` | web (`revenueAttributes.setOnce`) | the `onboardingMilestones` event (P1-17 section) |
| `tl_first_locking`, `tl_telemetry_once` | as P2-08b leaves them | unchanged, because the web store fires `first_block_created` |

> **Amended by P3-02b.** `tl_onboarded` and `tl_starter_done` are native's (`FirstRunFlags`), and so is the end of a first run: `onboarding_completed`, the flags, the landing tab and the native routine builder (`FirstRunCompletion`, `StarterScreen`). The `finish` message now only asks the web layer for the milestones (`tl_rc_attributes`, whose one writer stays `revenueAttributes`). See [the Dailies and Habits plan, section 6](native-dailies-habits-plan.md#6-what-p3-02b-moves-the-starter-builder-the-first-unlock-watch-the-first-run-flags).

The commands use the same ordered, acknowledged delivery as `onboardingMilestones`, and P2-04b may carry both on one channel. If a later task moves one of these keys to a native writer, hand it over explicitly. Unmount or disable the web setter, await its in-flight `Store.set`, then let native write. Test all three orderings above for that key.

### Visibility for the first-unlock offer and the review prompt

The first-unlock offer (D11, `paywallTiming.ts`) and the review prompt (`reviewPrompt.ts`, which also needs the close time) are held back while `onboardingVisible` is true. React derives it from `showIntro || showStarter`. The native host reports `onboardingVisibility` (visible or closed) to the web layer, and `onboardingVisible` includes it. Otherwise the shield sync could offer a purchase or a review over native Try Now. D11 was unchanged here: there was no paywall step at the end of setup. Since #127 (Ali, 2026-12-11) the end of a first run offers the paywall once (`onboarding`, `proactive`), after the onboarding cover is gone.

### Back

Back moves to the previous plan step, and from `setup` to `personal_plan`. After Skip there is no Back from `setup`. There is no Back after `setup`, so a first item is never created twice. React's step dots also jump forward to setup without Skip. Native has no forward jump. Leaving the plan early is Skip and records `skipped`.

### Resume and users mid-onboarding at the update

Until P3-21 native did not persist the onboarding step; since P3-22 a first run saves it (`tl_onboarding_progress`) and returns to it after a kill, never to the paywall or the lock check. A WebView reload left the native screen in place. A process kill restarts the first run at `distractions`, with `tl_onboarded` still false. Native onboarding never sets `resumed`. The `onboardingStep` and `firstRun` slots that a React build left in `tl_page_session` are ignored after the switch and are never read as native positions (React's 3 is `setup`, native's 3 is `projection`). A user who was mid-onboarding at the update starts the native flow from step 1. A first item they already created is kept, and they may be offered a second one.

### Event checklist

| Event | Sent by | Props |
| --- | --- | --- |
| `onboarding_started` | native | first run only |
| `onboarding_step_viewed` | native | `step` (position), `name`, `replay` |
| `onboarding_skipped` | native | `from` (step name), `replay` |
| `screen_time_auth_requested` / `_granted` / `_denied` / `_failed` | native | `source: onboarding`, `code` on denial and failure |
| `screen_time_apps_selected` / `_apps_picker_dismissed` | native | `source: onboarding`, `type: tasks`, `count` when selected |
| `addTask` / `addDaily` | web store | `isLocking`, `source: chip` for a suggestion, `form` when typed |
| `first_block_created` | web store | `type`, `source`, `user_set: true`, and the `tl_first_locking` marker |
| `focus_started` / `focus_ended` | web store | start: `duration_min` 30, 45 or 60, `source: try_now`. End: `reason` (`start_failed`, `cancelled` for an early end, `completed`), `duration_min`, `elapsed` on an early end |
| `first_shield_applied` | web | `try_now: true` for the Try Now lock |
| `onboarding_completed` | native from P3-02b (`FirstRunCompletion`; web `finishIntro` before) | `screen_time`, `apps_selected`, `blocking_on` read live at the end, plus `first_item`, `user_set`, `try_now`. Never sent for a replay. |

Use the existing Screen Time adapter and App Group flows. Call the P2-08a telemetry entry point for the events marked native above, with the contract in [telemetry.md](../telemetry.md#activation-and-monetization-funnel). Keep answers local and exclude all typed text and app identities. Exercise authorization recovery, picker cancellation, first-item creation, one-off lock and replay on iOS, including an install with existing completion flags. P2-04a has no runtime integration and uses Vitest as the reference for the Swift port.
