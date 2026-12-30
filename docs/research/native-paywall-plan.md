# Native paywall plan

Roadmap task P2-05, first half (P2-05a). This plan fixes what the native paywall shows and does before any Swift is written: the layout, the English source copy, the trial timeline and its day-5 reminder, the purchase and restore rules, the telemetry, and what moves from the web layer to native. The pure decisions are TypeScript with Vitest tests: new in P2-05a, [`trialTimeline.ts`](../../src/lib/trialTimeline.ts), [`trialReminder.ts`](../../src/lib/trialReminder.ts) and [`paywallActions.ts`](../../src/lib/paywallActions.ts); already there and reused, [`introEligibility.ts`](../../src/lib/introEligibility.ts), [`subscriptionCopy.ts`](../../src/lib/subscriptionCopy.ts), [`purchases.ts`](../../src/lib/purchases.ts), [`paywallTiming.ts`](../../src/lib/paywallTiming.ts) and [`dismissReason.ts`](../../src/lib/dismissReason.ts). Their cases are what P2-05b's Swift port is held to. Until the screen is native, [`PaywallView.tsx`](../../src/components/PaywallView.tsx) and [`useMonetization.ts`](../../src/hooks/useMonetization.ts) are the behaviour, and this plan changes none of it.

Decisions used: D3 (a custom SwiftUI paywall), D5 (annual and monthly; annual-only and annual plus monthly must both work), D15 (AdServices attribution on), D17 (quiet hours), and ADR 0001 sections 2, 4, 6 and row 5 of section 9. Research: [items 9 to 16 of the teardown](onboarding-paywall-patterns.md). Patterns only (AGENTS.md rule 7): every sentence below is this app's own.

Nothing in P2-05a runs. P2-05b builds from this document; its device and sandbox checklist is [section 9](#9-needs-device-or-sandbox-verification).

## 1. Layout

> **Superseded by P3-23 (#161).** The cover is now in the structure of the reference paywall: a lead page, five dotted pages over a pinned plan card, start pill, fine print and links, an "Other plans" sheet and a reminder step before the purchase. Its decisions are in `PaywallStructure` (TaskLockKit) and its screens in `ios/App/App/PaywallScreen.swift`; section 6 of `docs/qa/regression.md` lists what to check. The rules below (honest trial, 3.1.2 disclosures, notices in place, the resolution contract) still hold; the layout below is the old one.

A full-screen cover over the Capacitor view controller (ADR section 1), presented by the native router when the web layer calls `Shell.present('paywall', …)`. It scrolls, it closes from the top right, and it never waits for the web view. Top to bottom:

1. **Close button.** Top right, inside the top safe area (below the status bar or the Dynamic Island): a 32 pt glyph in a 44 pt hit target. Enabled from the first frame, including while a purchase or a restore is running.
2. **Header.** The Premium icon, the title (`{premiumName}`) and one line that depends on what opened the paywall (the `source`):
   - `locking` or `daily` (a free limit): the limits card, "Free tier is limited to:", with both limits and their free counts;
   - any other source: when the shield counted block screens this week, "This week your shield stopped you about {count} times."; for `first_unlock`, before that, "Your apps just opened because you got something done.";
   - always last: the tagline.

   The count is P1-04's: `TaskLockShared.loadBlockedAttempts()` from the App Group, summed over the last seven local days as `blockedAttemptTotals` does. It is approximate in both directions, so the line always says "about" and never a minimum or a maximum. The total is free to show (D4); the per-day breakdown stays Premium and stays with P2-06. Zero, unreadable or absent shows no line.
3. **Trial timeline card.** Only for a plan whose product has a free trial this Apple ID can still get, with a length in whole days (`trialOffer` in `trialTimeline.ts` says yes; a month- or year-long trial gets no card). Three rows and a closing line, with dates from `prospectiveTrialTimeline(now, trialDays)`: day 1, the reminder day (day 5 of a 7-day trial) and the safe cancellation deadline, then the price and the day it starts. When the trial has no reminder (`reminder` is `none`, a trial under four days) the reminder-day row and the permission ask are left out. Section 4.2 has the rules and section 3 the text.
4. **What Premium changes.** The five features of the React paywall, each with its free-tier detail. Nothing else: habits and plain dailies are unlimited on the free tier.
5. **Plan rows.** `orderPackages`: the annual plan first, highlighted, with the "Best Value" badge; the monthly plan second; anything else after them in the store's order. A row shows the plan name, the offer note, the price (the most prominent type on the row) and the cadence under it. The offer note is always smaller and dimmer than the price (guideline 3.1.2(c), which once rejected this app). The annual row is selected when the paywall opens (`defaultPackage`); tapping a row selects it and updates the timeline card and the purchase button. For VoiceOver a row is one element read in that order, with its selected state; the purchase button reads both its lines.
6. **Purchase button.** One button for the selected plan, so the trial and the billed amount are stated once, where the tap happens. With a free trial: "Start free trial" over "Then {price} {cadence}". Without: "Subscribe" over "{price} {cadence}". The second line is never smaller or dimmer than the first. Disabled while an action runs, when it reads "Waiting for the App Store…".
7. **The limit's way out.** At a limit only: a secondary button with the label the web layer sent ("Add without locking", "Save without locking"; it can quote the item's title, which stays on the device).
8. **Status and notices.** "Restoring…" while a restore runs; then the last result's notice, information or error, in place, announced to VoiceOver. Never an alert.
9. **Restore Purchases.** A text button, available whenever nothing is running.
10. **Terms.** One full-sentence disclosure per package, "Annual: …", "Monthly: …", built by `offerCopy`; the generic sentence while no package is loaded; then "Privacy Policy" and "Terms of Use", the URLs of `links.ts`.

States of the body, in place of items 3 to 6: **loading** ("Loading plans…") while RevenueCat has not answered since launch or a fetch is running; **unavailable** once it has answered and a plan of three attempts ended with no package, with the store's sentence in small dim type for whoever holds the device, and "Try again"; **confirmed**, after a purchase or a restore, a screen of its own: "{premiumName} is unlocked", for a trial "Free until {date}." and the reminder line of section 4.3, and one button, "Done".

**What differs from the React paywall, and why.** In React each plan row is the purchase button. Here the rows select and one button purchases: the trial and the amount billed after it are then stated once, on the button, in type that satisfies 3.1.2(c) by construction, and the double-tap guard has one place to live. The timeline card is new (research item 10). The header line with the week's count is new (item 9, "in the user's own numbers"; item 14, "only what is true"). The web mock button and the `data-*` attributes are not carried over: the browser build kept the React paywall (section 7) until P3-08 removed it, and the native cover is checked on a device.

## 2. What the research contributes

| Item | Recommendation | Decision | Why |
| --- | --- | --- | --- |
| 9 | Outcome header, features, yearly plan first and highlighted, monthly second, purchase button with trial and billed amount, restore, terms | Adopt, in that order | The React paywall already has the order; the header gains the week's measured count and the purchase button becomes its own control (section 1) |
| 10 | Trial timeline (day 1, day 5, day 7) with the renewal date in sight; ask for the notification permission before promising a reminder; cancel the reminder when the subscription will not renew | Adopt | The roadmap asks for it; a promised reminder that never comes is the category's most damaging review. Sections 4.2 and 4.3 |
| 11 | Stay closable | Adopt | The free tier is part of the listing; the close button is never disabled |
| 12 | No urgency mechanics: no countdown, no discount on closing, no strikethrough anchors | Adopt | They conflict with the honest-trial goal. "Best Value" stays as it is in React, with no percentage and no comparison price |
| 13 | No weekly plan | Nothing to build | D5: the paywall shows what the offering has; any other package sorts after the monthly one |
| 14 | Social proof only what is true and current; no hard-coded rating or count | Adopt as: no rating line; the proof is the product | A number in the repository would be a business figure (AGENTS.md). The measured week count is honest and needs no maintenance. Whether to show a store rating is a question for Ali (section 10) |
| 15 | A paid introductory period for users without trial eligibility | Not in P2-05 | It needs new RevenueCat products, which agents may not create (rule 2). Question for Ali |
| 16 | Retention messaging on the cancellation sheet | Out of scope | Purchases are a high-risk area; a later task |

## 3. English source copy

Use the keys below as the source for P2-07's String Catalog. Text in braces is a format argument. Resolve `{appName}` from P1-07's `AppBrand.displayName` and `{premiumName}` as "{appName} Premium"; never spell the name out (AGENTS.md rule 10). Dates are the locale's medium date without a year ("Dec 11"; "Dec 11, 2026" when the year differs from the current one); `{price}` is StoreKit's formatted price; plural variants are marked `one` and `other`. Keys without a variant are single strings. The purchase-flow notices are ports of `purchases.ts` and keep the wording that ships.

### 3.1 Chrome and header

| Key | English |
| --- | --- |
| paywall.close | Close |
| paywall.title | {premiumName} |
| paywall.tagline | Keep your apps locked behind every task that matters — not just one a day. |
| paywall.header.stopped_week.one | This week your shield stopped you about {count} time. |
| paywall.header.stopped_week.other | This week your shield stopped you about {count} times. |
| paywall.header.just_unlocked | Your apps just opened because you got something done. |
| paywall.limits.title | Free tier is limited to: |
| paywall.limits.tasks.one | {count} open locking to-do per day |
| paywall.limits.tasks.other | {count} open locking to-dos per day |
| paywall.limits.tasks.note | finished ones don't count |
| paywall.limits.dailies.one | {count} locking daily in total |
| paywall.limits.dailies.other | {count} locking dailies in total |

`{count}` in the limits is `LIMITS` of `monetization.ts`.

### 3.2 Trial timeline

Shown only while `trialOffer` answers `free_trial` with a whole number of days. `{day}` is "Day {number}" (`paywall.timeline.day`) or `paywall.timeline.today`; `{date}` the formatted date.

| Key | English |
| --- | --- |
| paywall.timeline.title | How your free trial works |
| paywall.timeline.day | Day {number} |
| paywall.timeline.today | Today |
| paywall.timeline.first_day | Full access, free. |
| paywall.timeline.reminder_day.promised | {date}: we'll remind you before anything is charged. |
| paywall.timeline.reminder_day.opt_in | {date}: get a reminder before anything is charged. |
| paywall.timeline.reminder_day.off | {date}: a good day to decide. |
| paywall.timeline.cancel_before | Cancel before {date}, {time} to avoid the charge. |
| paywall.timeline.then | Then {price} {cadence} from {date}. |

The reminder-day row picks one of three texts by the notification permission: `promised` when it is granted (the reminder will be set at purchase), `opt_in` when iOS has not been asked (the row carries the action button below), `off` when it was denied (the date is shown and nothing is promised).

### 3.3 The reminder's permission

Shown inline before iOS's own dialog, and only then: iOS asks once per app, so the ask is a tap on the user's side, never automatic.

| Key | English |
| --- | --- |
| paywall.reminders.action | Turn on reminders |
| paywall.reminders.title | One reminder, on day {dayNumber} |
| paywall.reminders.body | {appName} will send a single reminder before your trial ends. Nothing else, unless you turn on other reminders. |
| paywall.reminders.allow | Allow |
| paywall.reminders.not_now | Not now |

### 3.4 What Premium changes

| Key | English |
| --- | --- |
| paywall.feature.locking_todos | Unlimited locking to-dos |
| paywall.feature.locking_todos.detail | Free: {count} open per day |
| paywall.feature.locking_routines | Unlimited locking routines |
| paywall.feature.locking_routines.detail | Free: {count} |
| paywall.feature.stats | Full stats history |
| paywall.feature.stats.detail | Browse every past month |
| paywall.feature.freezes.one | {count} streak freeze a month |
| paywall.feature.freezes.other | {count} streak freezes a month |
| paywall.feature.freezes.detail | Free: {count} |
| paywall.feature.support | Support indie development |

The freeze counts are `computeFreezeInventory`'s totals: three for Premium, one on the free tier.

### 3.5 Plans, purchase button, the limit's way out

| Key | English |
| --- | --- |
| paywall.plan.best_value | Best Value |
| paywall.cta.trial | Start free trial |
| paywall.cta.trial_price | Then {price} {cadence} |
| paywall.cta.subscribe | Subscribe |
| paywall.cta.subscribe_price | {price} {cadence} |
| paywall.cta.waiting | Waiting for the App Store… |
| paywall.plans.loading | Loading plans… |
| paywall.plans.unavailable | Packages are not available at this moment. Please check your App Store connection. |
| paywall.plans.try_again | Try again |
| paywall.without_locking.add | Add without locking |
| paywall.without_locking.save | Save without locking |

Plan names, cadences, offer notes and the per-plan terms are not catalog keys: they are computed by `subscriptionCopy.ts` ("Annual", "Monthly", "per year", "7 days free, then {price} per year", and the terms sentences), and the Swift port of that module is their single source. P2-07 moves its unit words into the catalog. The limit's label arrives from the web layer, which may quote the item's title ("Add “{title}” without locking"); the two keys above are for the day the limit itself is native (P3-01).

### 3.6 Restore and terms

| Key | English |
| --- | --- |
| paywall.restore | Restore Purchases |
| paywall.restoring | Restoring… |
| paywall.terms.plan | {plan}: {terms} |
| paywall.terms.generic | Subscriptions renew automatically until cancelled. Manage or cancel anytime in your App Store account settings. |
| paywall.privacy | Privacy Policy |
| paywall.terms_of_use | Terms of Use |

### 3.7 Notices after a purchase or a restore

Each is shown in place, as information (`info`) or as an error (`error`). The pending notice is information; a restore that finds nothing is information.

| Key | Tone | English |
| --- | --- | --- |
| paywall.notice.pending | info | Your purchase is waiting for approval (for example Ask to Buy). Premium unlocks automatically once it's approved. |
| paywall.notice.restored | info | Premium restored. |
| paywall.notice.nothing_to_restore | info | No active {premiumName} was found for this Apple Account. |
| paywall.notice.offline | error | You appear to be offline. Check your connection and try again. |
| paywall.notice.not_allowed | error | Purchases are turned off on this device (Settings › Screen Time › Content & Privacy Restrictions). |
| paywall.notice.product_unavailable | error | This plan isn't available right now. Please try again later. |
| paywall.notice.already_purchased | error | This Apple Account already has {premiumName}. Tap Restore Purchases to unlock it here. |
| paywall.notice.in_progress | error | A purchase is already in progress. Please wait a moment. |
| paywall.notice.store_problem | error | The App Store ran into a problem. Please try again. |
| paywall.notice.not_configured | error | The App Store isn't reachable right now. Please try again in a moment. |
| paywall.notice.not_entitled | error | The App Store finished, but Premium didn't unlock. Tap Restore Purchases, or try again in a moment. |
| paywall.notice.failed | error | The purchase couldn't be completed. Please try again. (error {code}) |
| paywall.notice.restore_failed | error | Purchases couldn't be restored. Please try again. (error {code}) |

### 3.8 Confirmed

| Key | English |
| --- | --- |
| paywall.done.title | {premiumName} is unlocked |
| paywall.done.trial_until | Free until {date}. |
| paywall.done.reminder_set | We'll remind you on {date}. |
| paywall.done.reminder_action | Remind me on {date} |
| paywall.done.cancel_by | To avoid the charge, cancel before {cancelDate}, {cancelTime}. |
| paywall.done.reminder_off | Cancel before {cancelDate}, {cancelTime} if you change your mind. |
| paywall.done.restored | Premium restored. |
| paywall.done.continue | Done |

The three reminder lines appear only when the trial has one (section 4.2): `reminder_set` when it is scheduled, `reminder_action` (a button) while iOS has not been asked, `reminder_off` when the permission was denied. In `reminder_set` and `reminder_action`, `{date}` is the reminder day; in `trial_until`, the day the trial ends. `reminder_off` names `cancelBefore` (the end minus 24 hours) as a date and a time, as every text about avoiding the charge does (section 3.9).

### 3.9 The reminder notification

| Key | English |
| --- | --- |
| paywall.reminder.title | Your free trial ends on {date} |
| paywall.reminder.body | Unless you've cancelled, {premiumName} renews on {date} at {price} {cadence}. To avoid the charge, cancel before {cancelDate}, {cancelTime} in your App Store settings. |
| paywall.reminder.body_no_price | Unless you've cancelled, {premiumName} renews on {date}. To avoid the charge, cancel before {cancelDate}, {cancelTime} in your App Store settings. |

`{date}` is the billing day. `{cancelDate}, {cancelTime}` is `cancelBefore` (the trial's end minus 24 hours, Apple's renewal notice), as a localized date and time: a day name alone ("cancel by Sunday") would be false for a cancellation on that Sunday evening. The text stays true for a user who already cancelled outside the app, because the app cannot know that until its next customer info update (section 4.3). `{dayNumber}` in `paywall.reminders.title` is `reminderDayIndex + 1` of the timeline, so a 14-day trial reads "day 12". The body with the price is used when the purchased product's price and period are known when the reminder is scheduled; otherwise the second, which promises nothing about the amount.

## 4. Rules

### 4.1 Who sees the trial copy and who sees the plain price

P1-02's rule, unchanged. `introEligibility.ts` maps RevenueCat's answer per product: `ELIGIBLE` is `eligible`; `INELIGIBLE` and `NO_INTRO_OFFER_EXISTS` are `ineligible`; `UNKNOWN`, a failed check, and a product missing from the answer are `unknown`. `offerCopy` states an offer only for `eligible`. Everyone else, including a check still running, gets the plain price: no offer note, the plain terms.

`trialOffer` in `trialTimeline.ts` answers the same question for the two new controls, and a test holds it to `offerCopy` on every product and eligibility: `free_trial` only for `eligible` and an introductory price of zero; a paid introductory price is not a free trial and gets neither the timeline nor the trial button, only `offerCopy`'s note. With `free_trial`:

- `trialDays` a number (a trial in days or weeks): the timeline card and "Start free trial".
- `trialDays` null (a month or a year, which have no fixed number of days): "Start free trial" with the price line, and no card.

Eligibility is checked when the offerings arrive and again each time the paywall opens. An earlier answer stands until the new one lands; when checks overlap, only the newest answer is applied (`useMonetization.ts`; the Swift port keeps both rules). A restore needs no eligibility: an Apple ID with a subscription is converted whatever it was shown.

### 4.2 The trial timeline

`trialTimeline.ts`; the Vitest cases are the reference.

- Days are **calendar days** in the device's time zone, because that is how a trial is read. Day 1 is the day the trial started; `dayIndex` counts from 0.
- **Before a purchase** there are no store dates. `prospectiveTrialTimeline(now, trialDays)` assumes the purchase happens now and the trial lasts its nominal time: day 1 is today, the reminder day is `trialDays − 3` days out, day 7 is the day before `now + trialDays` days. The dates are a preview, and the confirmation after the purchase shows the store's.
- **After a purchase** every date is RevenueCat's: `startedAt` is the entitlement's latest purchase date and `endsAt` its expiration date. The arithmetic never replaces them.
- For a 7-day trial: `totalDays` is 7; the reminder day is day 5; `lastTrialDay` is day 7, the trial's last full day and not a cancellation deadline; `cancelBefore` is the end minus 24 hours (`CANCEL_NOTICE_MS`), the deadline every text about avoiding the charge uses; the first charge lands on `billedDay`, the day after, at the time of day the trial started. A trial started just before midnight is therefore still free on the morning of its eighth day (`stage` is `billing_day` there).
- The reminder is three days before the billing day (`TRIAL_REMINDER_DAYS_BEFORE_BILLING`) and never on the first day: a trial under four days gets none. A trial under a day (the sandbox renews in minutes) is on its billing day from the start.
- Day arithmetic uses calendar components: `trialEndsAt` adds calendar days at the same local time, so a preview across a daylight saving change keeps its days (a test runs in America/New_York). `cancelBefore` is an instant, the end minus 24 hours, because Apple's notice is a duration.

What is special about each day (`stage`), and what the user meets there:

| Day of a 7-day trial | `stage` | In the app | The reminder |
| --- | --- | --- | --- |
| 1 | `first_day` | Before the purchase: the timeline card. After it: the confirmation, "Free until {date}." and the reminder line | Scheduled at the purchase when the permission is granted |
| 2 to 4 | `trial` | Nothing new; Settings (web) shows Premium | Pending |
| 5 | `reminder_day` | Nothing in the app | Delivered at 10:00 |
| 6 | `trial` | Nothing new | The reminder was a day ago; the charge is one or two days out |
| 7 | `last_trial_day` | Nothing in the app in P2-05b; the day is on the timeline so the user has seen it. A note here is a candidate for P2-06 and P3-06 | Apple may charge within the last 24 hours: cancelling today may already be too late, which is why the reminder is on day 5 and every text names `cancelBefore` |
| 8 (the billing day) | `billing_day` until `endsAt`, then `ended` | The next customer info update carries a paid period (`plan` becomes `premium`) or, if the renewal was turned off, no entitlement (`free`); the reminder is cancelled | Cancelled |

A subscription that will not renew keeps its days and loses its reminder (next section). "Billed on day 7" in the roadmap is this table read loosely: day 7 is the trial's last full day, and the charge follows it; the safe deadline to cancel is 24 hours before the end.

### 4.3 The day-5 reminder

`trialReminder.ts` decides; P2-05b's scheduler carries the decision out.

**The request.** One local notification, identifier `"3000000000"` (`TRIAL_REMINDER_ID`, the lowest id of the native range of ADR section 2), a non-repeating calendar trigger with the full date and time, the default sound, no badge, the text of section 3.9. Adding a request with an identifier that is already pending replaces it, so the scheduler may always "make the device match the decision". Tapping it opens the app and nothing else; no action buttons, no routing (a "Manage subscription" action is a candidate for a later task). The content is fixed when the request is added, so the price and cadence come from the purchased product if the offerings are loaded, and the text without the price otherwise.

**When it is scheduled.** `reconcileTrialReminder` runs on every customer info update and whenever the notification permission changes while the app is open. `PurchaseService` asks RevenueCat for the customer info at launch, when the app comes to the foreground, after a purchase and after a restore, and each answer is an update (an Ask to Buy approval that arrived while the app was closed is seen at the next of these). It also reads the notification settings when the app comes to the foreground, so a permission granted in iOS Settings is noticed without a relaunch.

| Subscription | Reminder time | On record | Permission | Action |
| --- | --- | --- | --- | --- |
| Not an active trial this Apple ID bought that will renew, or no dates | any | any | any | `cancel` |
| Active trial, will renew | none, or passed | any | any | `cancel` |
| Active trial, will renew | ahead | the wanted reminder | any | `keep` |
| Active trial, will renew | ahead | absent or another one | granted | `schedule` |
| Active trial, will renew | ahead | absent or another one | not granted | `blocked` |

`cancel` removes the pending request and the record, also when there is no record: the request can outlive it ("Clear data", a record write that failed after scheduling), and removing nothing is harmless. `keep` does not look at the permission: a reminder already scheduled stays when the permission is taken away later, because iOS then simply doesn't show it (tested). `blocked` removes whatever is on record and adds nothing: nothing may be promised that will not be delivered. `schedule` adds the request and writes the record.

**When it is cancelled.** Whenever the subscription will not renew (the roadmap's rule: the user cancelled, so nothing will be charged), when the trial is over (converted at the end of the period, expired, refunded), when its time has passed, when the store reports dates that place it differently (then it is scheduled anew for those dates), and when the store gives no dates.

**Family Sharing.** Only a subscription RevenueCat reports with ownership `PURCHASED` gets a reminder (`wantsTrialReminder`). The Swift port reads it from the `premium` entitlement's `EntitlementInfo.ownershipType` (`.purchased`, `.familyShared`, `.unknown`). A family member's entitlement can carry the owner's trial and renewal while that member is never charged; an unknown ownership gets no reminder either.

**What the app cannot see.** A cancellation made in iOS Settings is seen only at the next customer info update, so a user who cancels on day 1 and does not open the app until after day 5 still gets the reminder. Its text is written to stay true then ("Unless you've cancelled").

**Permission.** The reminder follows the system's notification permission only; the in-app reminders switch (`tl_notifications_enabled`) governs task reminders and leaves this one alone, and turning reminders off does not cancel it. iOS asks once per app, so the ask is always a tap on the user's side and never automatic: the timeline's reminder-day row or the confirmation's "Remind me on {date}" button, both only while the status is `prompt` (`mayAskReminderPermission`). The tap shows the inline explanation of section 3.3 and then the system dialog; the answer is tracked as `notification_permission_result` with `source: trial_reminder` (section 5). Granted: the decision runs again, the reminder is scheduled, and the copy becomes `promised` or `reminder_set`. Denied or "Not now": the date stays on screen and nothing is promised. A permission granted later in iOS Settings is picked up by the next decision.

**The quiet hours.** The reminder fires at 10:00 local (`TRIAL_REMINDER_HOUR`), well outside the 00:00 to 00:30 window of D17; the hour must stay out of it.

**The record.** `tl_trial_reminder`, new in P2-05b and native's alone (the web layer never names it). Compact JSON, versioned so a later field is additive:

    {"v":1,"trialEndsAt":1765706400000,"remindAt":1765447200000}

`trialEndsAt` is the trial's end and `remindAt` the reminder's instant, both epoch milliseconds. With both, the next decision tells the pending request it wants from one left over from another trial. An absent or unreadable value, or one of another version, reads as "nothing scheduled", which only makes the decision run its course again. It is not part of a backup (those carry items only), and "Clear data" removes it like any `tl_` key while the request itself, which the operating system owns, stays until the next decision, which cancels it unless the reminder is still wanted.

**The web layer's resync.** `useNotifications` cancels everything pending and reschedules. From P2-05b it cancels only what `isWebReminderId` says is theirs (below 2,100,000,000: `hashId(id) * 10 + weekday` and the two fixed ids), or every sync would remove the trial reminder. Capacitor's `getPending` lists the native request too, and its `cancel` removes by identifier.

### 4.4 Purchase, restore and the double-tap guard

`paywallActions.ts` holds what was inline in `PaywallView.tsx`; `purchases.ts` maps the store's results and errors. On a device the codes are the same numeric strings, read from the SDK's error code, and a user cancellation is also recognised by the SDK's own flag.

**The guard.** One store action at a time, purchase or restore (`createPaywallActionGate`). The gate is taken synchronously before the store call, because two taps in one frame both see stale state and each would open its own App Store sheet, and it is released on every path, success, cancel or failure. While it is taken the purchase button, the plan rows, the limit's way out and Restore are disabled and ignored; Close is not.

**A purchase that completes** (`trial` or `purchased`): the customer info is applied, `trial_started` or `purchase_completed` is tracked, the confirmed state is shown, and "Done" resolves `{ outcome: 'converted' }`. The same customer info update runs the reminder decision.

**A cancelled purchase is silent.** No notice, no alert, no change of selection; `purchase_cancelled` is tracked and the buttons are enabled again. (An earlier build showed "Purchase failed" on every plain cancel.)

**Ask to Buy, pending.** The pending notice (information) explains that Premium unlocks by itself once approved; `purchase_pending` is tracked; the paywall stays open and usable. The flag is sticky for the life of the paywall, so a later close never leads into the dismiss-reason question (`shouldAskDismissReason`). When the approval arrives while the paywall is open, Premium arriving closes it as converted; when it arrives later, the next customer info update sets Premium, and the reminder decision schedules the reminder only if the permission was already granted, since nothing was promised.

**A failed purchase.** The notice for its code, as an error; `purchase_failed` with `package` and `code`; the paywall stays open and the button can be tapped again. `not_configured` is the case of a build without the RevenueCat key: purchases are off and the app runs on the free tier, as on the web today.

**Restore.** `restore_started`; then `restored` (the confirmation says "Premium restored.", then converted), `nothing_to_restore` (the information notice; the paywall stays open), or `failed` (the error notice). `restore_completed` carries `premium` true or false, `restore_failed` the code. A restore can move the app to another app user ID (P1-18): native identifies telemetry again afterwards.

**Close while an action runs.** Allowed. The action completes in the background and still updates Premium, `plan` and the reminder; nothing is shown for it. The resolution carries `purchaseInFlight`, so no dismiss-reason question follows.

**Premium arriving while the paywall is open**, by any route (Ask to Buy, a purchase that finished after Close, a restore elsewhere): the confirmed state is shown when the arriving entitlement is a trial, so the reminder can be offered; otherwise the cover closes as converted at once.

**Live entitlement updates.** RevenueCat's customer info listener is the only driver of `isPremium` and `plan`. The service asks for the customer info at launch and whenever the app comes to the foreground (section 4.3), and a purchase or a restore delivers its own; a renewal, an expiration, a refund or an Ask to Buy approval is therefore seen when it happens in the app, or at the next of those moments. The web layer receives each update through the bridge (section 7).

### 4.5 Plans

`orderPackages` sorts annual first, monthly second, the rest in the store's order; `defaultPackage` selects the first row. An offering with only an annual plan, only a monthly one, or both, all work (D5); a weekly or lifetime package, should the dashboard ever add one, sorts after them. The order rule exists because the paywall shows what the offering has, and the store's order is not guaranteed.

### 4.6 Offerings unavailable

The offerings are read up to three times (`OFFERINGS_ATTEMPTS`), waiting 1.5 s after the first failure and 3 s after the second, because StoreKit is unreliable right after a launch and one attempt used to leave a permanently empty paywall. The paywall shows "Loading plans…" while no answer has come and the unavailable state after the last attempt, with "Try again" starting the same plan over. `offerings_unavailable` is tracked once per failed plan, with a stable code as `reason` (section 5). The store's own sentence stays on screen, small and dim, because without it an empty paywall looks the same whatever the cause on a device with no console.

### 4.7 Presentation, throttle and the bridge contract

- **The throttle stays in the web layer** for as long as the web layer opens the paywall (ADR section 4): `createPaywallThrottle`, per `source`, five minutes after a dismiss, never for a `trigger` of `user`; its `throttled` and `session_views` travel in the payload so `paywall_viewed` keeps its meaning of "this page session". It moves with the tabs that hit the limits (P3-01).
- **`usePaywall.show` stays synchronous.** On a device it asks the router to present the cover and keeps the request as the open paywall until the resolution; `false` still means "held back or already open", and the caller explains the limit inline as today.
- **The payload** is the request without its function: `{ source, trigger, itemType, throttled, sessionViews, withoutLocking: { label } }`.
- **The resolution** is `{ outcome: 'dismissed' | 'converted' | 'failed', via?, purchaseInFlight?, purchasePending? }`. `via` is `close` or `without_locking`; for `without_locking` the web layer runs the limit's own action when the resolution arrives (in React it ran just before the paywall closed).
- **One paywall at a time, never for a subscriber** (`presentPaywall`): a second request while one is open is refused silently; a request for a Premium user resolves `converted` without a cover.
- **A cover that failed to appear** (`failed`: something else is already presented) is not a close (`settlePaywall`): nothing is recorded in the throttle, so a user is not held back for five minutes by it; no dismiss reason is asked; no `paywall_viewed` is tracked, because the cover tracks it when it appears. The caller's inline explanation is not shown in that one case; it can only occur while another cover is up, which also blocks the taps that open the paywall.
- **Under the cover the web view is hidden but alive**, and WebKit may throttle its timers. Nothing in the paywall relies on a web timer.
- **A web view reload under the cover** (P1-13) loses the page's promise, not the paywall: the cover, and a purchase running in it, are native and complete as they would have. The reloaded page starts with no open paywall and an empty throttle, as after any reload today, so it records neither the dismiss nor the question; "Add without locking" chosen after the reload has no page action to run and only closes the cover. On the device checklist (section 9).
- **The review prompt** keeps its rule of never following a paywall (P1-17): `usePaywall` still knows when the cover closed, from the resolution.

### 4.8 The dismiss-reason question

It stays where it is, in the web layer (`useDismissReason`, `dismissReason.ts`): after a `dismissed` resolution the web layer decides as today whether to ask, from `via`, `purchaseInFlight`, `purchasePending`, the source and the once-per-install flag. The question sheet appears over the web view once the cover is gone. It moves when Settings does (P3-06).

## 5. Telemetry

The event names are those of PR #27 and P1-12 (AGENTS.md rule 5); nothing is renamed and no event is added. Native calls `Telemetry.shared.track` (P2-08a) and the web calls `telemetry.track`; after P2-08b both end in the same native sink, so each event has one owner and none is sent twice. `package` is the RevenueCat `packageType` in upper case (`ANNUAL`, `MONTHLY`; `unknown` when missing), as today. `code` is the SDK's error code as a decimal string, or one of the local codes `not_configured`, `not_entitled`, `in_progress`, `unknown`, as today.

| Event | Owner | Fired | Properties |
| --- | --- | --- | --- |
| `paywall_viewed` | native | once, when the cover has appeared | `source`, `trigger`, `throttled`, `session_views`, `item_type`: the payload's values |
| `paywall_dismissed` | native | Close tapped while not converted; the limit's way out | `source`, `trigger`, `via` (`close` or `without_locking`) |
| `offerings_unavailable` | native | a plan of three attempts ended with no package | `reason` |
| `purchase_started` | native | the guard admitted a purchase | `package` |
| `trial_started` | native | the purchase's customer info carries an active trial | `package` |
| `purchase_completed` | native | the purchase's customer info carries any other active entitlement | `package` |
| `purchase_cancelled` | native | the user cancelled the App Store sheet | `package` |
| `purchase_pending` | native | Ask to Buy or another deferred payment | `package` |
| `purchase_failed` | native | any other failure, `not_configured` and `not_entitled` included | `package`, `code` |
| `restore_started` | native | the guard admitted a restore | none |
| `restore_completed` | native | the restore call returned | `premium` (boolean) |
| `restore_failed` | native | the restore threw | `code` |
| `paywall_dismiss_reason` | web | unchanged | `reason`, `source`, `trigger`, `item_type` |
| `notification_permission_result` | native | the paywall's reminder ask got iOS's answer | `result`, `prior`, `source` |

Two property values are new. Both belong in `docs/telemetry.md` with P2-05b, which is the pull request that makes the app send them:

- `offerings_unavailable.reason` becomes a code, never a sentence: `no_offering` (there is no current offering: fix the dashboard), `empty_offering` (the current offering has no purchasable product: fix App Store Connect), `error` (the SDK threw). Builds before P2-05b sent the store's sentence, truncated to 120 characters; a dashboard groups the three codes and leaves the sentences to the older data.
- `notification_permission_result.source` gains `trial_reminder`, the paywall's ask, next to `prompt` and `settings`. Only `prior = prompt` still means that the system dialog was shown.

Everything else on these events (`plan`, the cohort properties, the build context) is added by the entry point, natively or on the web.

## 6. RevenueCat subscriber attributes (P1-17)

No attribute is added; the paywall touches one of the six, indirectly. `src/lib/revenueAttributes.ts` stays the single writer of the record `tl_rc_attributes` and the only caller of RevenueCat's attribute API, as [the native onboarding plan](native-onboarding-plan.md) asks. What changes in P2-05b is where its write goes: `connect(attributes => Monetization.setAttributes(attributes))` once the bridge's `configure` has resolved, instead of the plugin call. Each value is mirrored into PostHog person properties by the same helper (`telemetry.setPersonProperties`), which P2-08b forwards to native. Native writes no attribute itself, so the record cannot drift from RevenueCat.

| Attribute | Values | Set when | Owner after P2-05b |
| --- | --- | --- | --- |
| `tl_install_week` | ISO week, or `pre` | each launch, if it changed | Web: the monetization module asks `telemetry.installWeek()` and calls `revenueAttributes.set`, as `useMonetization` does today |
| `tl_onboarding`, `tl_first_item`, `tl_try_now` | the P1-14 enums | the first run ends: `App.tsx` and `Onboarding.tsx` today; the web layer through P2-04b's bridge once onboarding is native | Web helper; first value wins |
| `tl_first_shield` | `tasks`, `schedule`, `focus` | the install's first shield | Web (`useScreenTime`) |
| `tl_paywall_dismiss` | the dismiss reasons | the dismiss-reason question is answered or skipped | Web: the question stays in the web layer (section 4.8) |

## 7. What moves to native and what stays in the web layer

### 7.1 Keys

No existing key changes format. The one new key is additive, so an older build ignores it.

| Key | Today | From P2-05b |
| --- | --- | --- |
| `tl_trial_reminder` | does not exist | Native alone: the scheduler writes and reads it (section 4.3) |
| `tl_rc_attributes` | web | Web, still the single writer; its RevenueCat write goes through the bridge |
| `tl_paywall_reason_asked` | web | Web: the dismiss-reason question stays web |
| `tl_review_prompt` | web | Web |
| `tl_first_unlock_paywall_shown` | web | Web, until the first-unlock watch moves with the tabs (P3-01) |
| `tl_onboarding_paywall_shown` | web, read only | The same |
| `tl_notifications_enabled` | web | Web; it does not govern the trial reminder |

`StoredKey` in `TaskLockKit` gains the new key with its model and fixture in P2-05b (section 8).

### 7.2 Effects

One driver each (ADR decision 6):

| Effect | Today | From P2-05b |
| --- | --- | --- |
| RevenueCat configure | Web, through the plugin | Native `PurchaseService`, once per process, no app user ID |
| Customer info updates to `isPremium` and `plan` | Web | Native. `Telemetry.setPlan` is called by native only; the web reads the state through the bridge |
| PostHog identity (P1-18: `telemetry.identify` with RevenueCat's anonymous app user ID) | Web, `syncAnalyticsIdentity` | Native: after the configure, after a restore and on each update. The web kept it for the browser build, which went with P3-08 |
| AdServices attribution token collection (D15) | Web, through the plugin | Native, best effort, never awaited |
| Offerings and their retries; intro eligibility | Web | Native |
| Purchase and restore | Web | Native. The web layer never buys |
| The paywall screen | React | The native cover. React stayed for the browser build until P3-08 removed it |
| The throttle | Web | Web (section 4.7) |
| The dismiss-reason question | Web | Web |
| The day-5 reminder | Nothing | The native scheduler |
| Task reminders (`useNotifications` resync) | Web | Web, cancelling only ids below 2,100,000,000 |
| The review prompt, the first-unlock offer | Web | Web |
| The paywall events of section 5 | Web | Native, except `paywall_dismiss_reason` |

### 7.3 The bridge

Two Capacitor plugins, registered by hand in `MainViewController.capacitorDidLoad()` like the others. The names are P2-05b's to finalise; the contract is this.

**`Shell`** (ADR section 4). Added by whichever of P2-04b and P2-05b lands first; the other reuses it.

- `present('paywall', payload)` → a promise of the resolution of section 4.7.

**`Monetization`**:

- `configure({ apiKey })` → `{ configured }`. Configures RevenueCat once per process with no app user ID. A second call (a web view reload) is a no-op; a different key is refused and logged. An empty key, or one still holding the placeholder, leaves purchases off and the app on the free tier, as on the web today.
- `getState()` → `{ configured, answered, isPremium, tier, plan, packages, offeringsFailed, offeringsLoading, introEligibility }`, where `answered` says whether RevenueCat has answered since the configure.
- The event `monetizationChanged`, with the same state, on every customer info update and offerings change.
- `fetchOfferings()`, `refreshIntroEligibility()`, `purchase(identifier)` and `restore()` as thin passthroughs, so that the web's `MonetizationState` keeps its shape. Nothing calls `purchase` or `restore` on the web once the cover is native.
- `setAttributes({ attributes })`, for `revenueAttributes.connect`.

**The API key.** At the time `VITE_REVENUECAT_APPLE_KEY`, a public SDK key, was baked into the web bundle by the release and TestFlight workflows. Those workflows are not an agent's to edit (AGENTS.md rule 2), so the key travelled the way P2-08b's telemetry keys did: until P3-08 the web layer handed it to native through `configure` at page load, at the very place where it called the plugin's `configure`. That was the same moment in a launch as before, so no purchase path got slower or earlier. P3-08 moved both keys to `Info.plist` entries (ADR section 10, criterion 3): literal entries that ship as empty strings and are filled when a build is made — not build settings, which the app would not read — and `PurchaseService` and `Telemetry` read them at launch. The values are Ali's to set (the workflow secrets fill them once the TestFlight workflow is updated, which only Ali can do).

**The web hook.** `useMonetization` kept its public shape, so `App.tsx` and the screens did not change. On a device it became a thin hook over the bridge, and `isReady` stayed its own: it waited for the state's `answered`, at most its 2.5 s (`CUSTOMER_INFO_WAIT_MS`); in the browser build it stayed what it was, mocks included, until P3-08 removed the browser build.

### 7.4 The switch is one commit

After a native configure the plugin's own methods refuse to run, and a second configure would be a double configure (ADR section 11). So P2-05b adds `PurchaseService`, the bridge and the cover first, unused by the web layer, and then switches in one commit: `usePaywall.show` presents the cover; the device path of `useMonetization` reads the bridge; the plugin's `configure`, customer info listener, offerings, eligibility, purchase, restore, `getAppUserID` and `setAttributes` calls go; the reminders resync gets its id filter.

Two things stayed on purpose at the time. The npm package `@revenuecat/purchases-capacitor` stayed, because the App target then linked the SDK through its product in `CapApp-SPM`; P3-08 decided the final form (ADR section 10, criterion 6): the App target links `RevenueCat` directly from `purchases-ios-spm` (as it already did), `CapApp-SPM` is deleted, and `PaywallView.tsx` went with the browser build in P3-08.

## 8. What P2-05b builds

High tier, `pbxproj: yes`, after P2-05a and P2-08b. In commit order:

1. **The kit ports** (`TaskLockKit`, a package, so no project edit): `TrialTimeline`, `TrialReminder` and `PaywallActions`, the ports of the three Vitest files, with their cases as XCTest in `TaskLockTests`; and the ports of `introEligibility.ts`, `subscriptionCopy.ts` and `purchases.ts` that ADR section 8 lists, with their cases. `StoredKey.trialReminder`, a lenient `Codable` model of the record (a value of another version, or with a missing or non-integer date, reads as nothing scheduled), the fixture `Tests/Fixtures/tl_trial_reminder.json` holding the text `encodeTrialReminder` writes, and the web side's checks in `storedFixtures.test.ts` (thirty-five keys, a check for the new one, its reader). The ADR's counts follow.
2. **`PurchaseService`** (App target): `@Observable` and on the main actor; configure, the customer info listener, offerings with the retries, eligibility, purchase and restore, the events of section 5, `Telemetry.setPlan` and `Telemetry.identify`, AdServices. It imports RevenueCat directly, so the App target's package references gain the `RevenueCat` product (ADR section 6).
3. **The reminder scheduler** (App target): `reconcileTrialReminder` against `PersistedStore` and `UNUserNotificationCenter`; the triggers of section 4.3; the permission ask and its event.
4. **The bridge**: the `Monetization` plugin; `NativeRouter` and the `Shell` plugin if P2-04b has not added them.
5. **The cover**: `PaywallScreen` with its view model, the layout of section 1, the copy of section 3, the rules of section 4. The view model takes the store behind a small protocol so that its states (loading, unavailable, busy, pending, confirmed) are tested in `TaskLockTests` without StoreKit; the App scheme cannot build for the simulator, so the view itself is checked on a device. New files go into the existing `App` group (rule 8). `check:entitlements` must stay green: none of them imports a Screen Time framework.
6. **The web switch** of section 7.4, and `docs/telemetry.md` with the two property values of section 5.

If it outgrows a session, it splits along those commits (P2-05b: 1 to 3 and 6's resync filter, which change nothing the user sees; P2-05c: 4 to 6), recorded in the roadmap by the pull request that finds it so.

## 9. Needs device or sandbox verification

Nothing here was verified on a device. For Ali, on the TestFlight build of P2-05b, and in the sandbox:

- **The app user ID is unchanged.** `Purchases.shared.appUserID` logged before and after the native configure on one device, then compared (ADR section 3); a sandbox restore afterwards.
- **RevenueCat's side:** `platformFlavor` now reads as the iOS default instead of `capacitor` (section 10); AdServices attribution still collects, with no tracking prompt, in an App Store build.
- **A sandbox trial** on the annual plan: the confirmation's dates equal App Store's own; `trial_started`; the reminder decision ran.
- **A cancelled purchase** is silent: no notice, no alert, `purchase_cancelled`.
- **Ask to Buy** on a sandbox account that has it on: the pending notice; an approval while the paywall is open; an approval while the app is closed, Premium at the next launch.
- **Two quick taps** on the purchase button open one App Store sheet.
- **Restore** with and without a subscription on the Apple Account, and on a second device during a trial (the reminder is scheduled there too when its permission is granted).
- **Eligibility:** a second Apple Account that already used the trial sees the plain price and no timeline; one that never did sees the trial; an account offline at launch gets the plain price until the check lands.
- **Live updates:** a subscription cancelled or refunded while the app is open; the gates follow RevenueCat's next answer.
- **The reminder:** scheduled at purchase with the permission granted; delivered on day 5 with the text of section 3.9, its cancel-before date and time 24 hours before the trial ends; cancel in iOS Settings with the app closed, keep it closed past day 5, and check that the text that arrives is still true; still pending after the web layer's reminders resync and after a relaunch; cancelled after the renewal is turned off; not scheduled, and not promised, with the permission denied; scheduled after the permission is granted in iOS Settings and the app is reopened; its time after a time-zone change.
- **The permission ask** from the paywall shows the system dialog once; "Not now" leaves the row as it was; a second tap after a denial shows no dialog.
- **Offerings:** the unavailable state and "Try again" with the device offline at launch; `offerings_unavailable` carries a code.
- **The cover:** the close button clear of the Dynamic Island; VoiceOver order and labels; the long text of German and Turkish after P2-07; the cover refused while the onboarding cover is up, and the throttle then not holding the limit back.
- **A web view reload under the cover:** the cover stays, a purchase running in it completes, and the reloaded page behaves as section 4.7 says.
- **The sandbox cannot check the timeline itself:** its trials renew in minutes. A StoreKit configuration file run from Xcode on a device, with a slowed renewal rate, can.

## 10. Questions for Ali

1. **`platformFlavor`.** Configuring RevenueCat natively changes it from `capacitor` to the SDK's iOS default in RevenueCat's reporting (ADR section 12, question 3). Acceptable? **Answered by Ali (2026-12-09): accepted.** The split at the update is accepted and is to be dated in the dashboards.
2. **The API key's route.** The plan hands the key to native through the bridge, so that no workflow changes (section 7.3). If you prefer a build setting read from `Info.plist` now, the TestFlight workflow has to pass the secret to `xcodebuild`, which is yours to edit.
3. **A rating line on the paywall?** The plan shows none (research item 14). If you want one, it should come from store data at run time or from metadata you keep current, never from a figure in the repository.
4. **A paid introductory period** for users who cannot get the free trial (research item 15): new RevenueCat products, so your call; not in P2-05.
5. **The reminder and the reminders switch.** The plan lets the trial reminder follow the system permission only, so that turning task reminders off in Settings does not cancel a reminder the user was promised. Say if you want the switch to cover it.
6. **The tier of P2-05a.** It is placed in Medium with an Opus review: nothing in it runs, but it fixes purchase copy, billing dates and a persisted key's format. Move it to Low if you prefer the treatment P2-04a had.

