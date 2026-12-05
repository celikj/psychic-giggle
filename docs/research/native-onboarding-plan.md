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

Port [P1-14's first item contract](../../src/lib/firstSession.ts) for validation, today versus daily, the daily time and typed versus suggested origin. Creation uses the current task and daily rules, including free limits and stable IDs. Disable submission while the save is pending and advance only after a successful save. Keep Not now. If setup was deferred or blocking is no longer available, end onboarding after this step. Otherwise read P1-14's live Try Now eligibility after saving the item or choosing Not now.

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

If the first item already blocks, show its result immediately and finish as `locked_by_item`. Otherwise use the existing focus lock with the 30, 45 and 60 minute choices from P1-14. Claim `started` only on a successful native start. A refusal stays on the offer and displays the failure copy. Not now finishes as `declined`. When the short lock runs, show the timer, Continue and End lock early. Keep the outcome as `started` once it has run. The normal home flow resumes after onboarding.

## P1-17 RevenueCat milestones

| Moment | Values sent |
| --- | --- |
| Skip on the first-run plan | `tl_onboarding: skipped` immediately |
| Finish a first run | `tl_onboarding: completed` if the plan was followed, or `skipped` if Skip was used. `tl_first_item: typed`, `suggestion` or `none`, based on the saved first item. `tl_try_now: started`, `declined`, `locked_by_item` or `unavailable`, based on the final outcome. |
| Settings replay | No milestone update, including when Skip is tapped. |

The first value per key wins. Finishing after Skip adds the first-item and Try Now outcomes without changing `tl_onboarding` to `completed`. Keep the Skip decision in the first-run state across a WebView reload. If no item was created, send `none`. If Try Now was omitted, send `unavailable`. The TypeScript reference `onboardingMilestones` returns the completion payload from the final state and item origin. Send only these three enum values.

Until P2-05 moves RevenueCat configuration into Swift, P2-04b should add a native-to-web bridge event named `onboardingMilestones`. Register its listener during web initialization, even when native owns the onboarding screen. Deliver Skip and completion in order. Hold the payload until the JS listener is ready and acknowledge each receipt after the existing `revenueAttributes.setOnce` has recorded it. On a WebView reload, redeliver any unacknowledged payload before later milestones. Keep the JS helper as the single writer to `tl_rc_attributes`, using its existing sanitization, serialized first-value handling and pending RevenueCat writes. It can record an update before RevenueCat connects and retry the write later. Its existing PostHog mirroring forwards the same values as `onboarding`, `first_item` and `try_now` through the P2-08b telemetry entry point. Do not configure a second RevenueCat client or send a separate PostHog update from Swift. Include this bridge and its readiness and replay tests in P2-04b.

## What P2-04b builds

Port the state machine and copy into a SwiftUI flow hosted by the existing application. Keep one owner for onboarding presentation and completion. Start native first run only after reading existing `tl_onboarded` and `tl_starter_done` state through the shared store. Preserve both flags on replay and for already-onboarded installs. On new installs, mark each flag only once its corresponding work is complete or explicitly skipped. Keep the existing starter routine builder reachable when it is still due, with its skip behavior, then verify old persisted fixtures before removing the replaced React onboarding screens.

Use the existing Screen Time adapter and App Group flows. Call the P2-08a telemetry entry point with the contract in [telemetry.md](../telemetry.md#activation-and-monetization-funnel). Keep answers local and exclude all typed text and app identities. Exercise authorization recovery, picker cancellation, first-item creation, one-off lock and replay on iOS, including an install with existing completion flags. P2-04a has no runtime integration and uses Vitest as the reference for the Swift port.
