# Onboarding and paywall patterns in screen-time and app-blocker apps

Research for roadmap tasks P2-04 (native onboarding), P2-05 (native paywall
with trial reminder) and P2-06 (weekly report with the day-7 trial offer).
Public sources only. Everything was read on 2026-12-04 unless a source states
its own date.

This is a study of patterns, which AGENTS.md rule 7 allows. No sentence,
screenshot, logo, icon or brand voice from another app is to be reused. The
prices below are the competitors' own, recorded only to describe their pricing
structure; none of them is a proposal for ours. Flows and offers in this
category change every few weeks and differ by account, region and trial
eligibility, so re-check before building on a detail.

## How the five apps were picked

The App Store has no screen-time category. These apps are listed under
Productivity, Utilities, Health & Fitness or Lifestyle, so Apple's public chart
feeds for the US store were read for those four categories (top free, and top
grossing where the feed exists) [G1]. The feeds return the first 100 positions
only. Five screen-time and app-blocker apps were in the Productivity charts
that day: Opal, BePresent and SocialLite in both the free and the grossing
chart, Brick and Brainrot in the free chart. No app in the other three
categories belonged to this category. Apps ranked below position 100 were not
visible, which is why some familiar names (one sec, Jomo, ScreenZen, Forest)
are absent; one sec appears only where a cross-app source mentions it.

What this research could and could not do:

- Read: App Store product pages (description, the in-app purchase list with
  prices, screenshots, the reviews shown on the page), the vendors' own pages,
  review articles and third-party recorded-flow teardowns.
- Not done: installing or running the apps. Where two sources disagree, both
  are given and the point is marked as unverified.

Every statement carries a source tag in brackets, resolved in the sources
table at the end. The recorded-flow teardowns [O2, B2, L2] list screens in
order, so most statements about sequence rest on them.

## Summary

| | Opal | BePresent | Brick | Brainrot | SocialLite |
| --- | --- | --- | --- | --- | --- |
| Model | Free tier plus subscription [O1] | Free tier claimed; reviewers call it fully paid [B1, B4] | One-time hardware purchase; app free [K1, K2] | Subscription only [R1] | Subscription only [L1, L3] |
| Question flow | Quiz of roughly four to eight questions, one per screen, each with a personalized reply [O2, O4] | Quiz after a name and sign-in form [B2] | None; a setup wizard [K3] | About seven question screens [R2] | At least six questions plus an attribution survey [L2] |
| Projection | Days a year and years of life on the phone, then years back [O2, O4] | Years lost, then years back [B2] | None found | Years on the phone; life drawn as dots [R2] | Share of waking hours, minutes, then hours back [L2] |
| Screen Time permission | After the quiz, before the paywall [O2, O4] | After the quiz, before the paywall [B2] | Right after account creation [K3] | Not verified [R2, R3] | After purchase [L4] |
| Paywall | Closable; trial required; monthly downsell [O2] | After the quiz; two trial routes [B2] | None in the app [K1, K2] | Hard [R2, R3] | Hard [L2] |
| Trial | A free week or a paid 30-day intro; reminder choice [O2, O3] | A free week or a paid 30-day trial [B2, B3] | 30-day money-back on the device [K2] | Three days on the yearly plan in one recording; many reviewers saw none [R2, R3] | Not guaranteed [L3] |
| Plans seen | Yearly, monthly, weekly [O1] | Yearly at several prices, monthly, family [B1] | Device, a Night variant, a case [K2] | Yearly, monthly, weekly, one-time [R1] | Yearly, monthly [L1, L3] |

## 1. Opal

**What it is.** A long-running screen-time app with sessions, schedules and
limits, weekly reports, streaks and leaderboards. Free to download; the
stricter features need a subscription [O1]. The product page leads with time
saved per day and makes the block screen the hero image, next to an Apple
design award badge and a rating line [O1].

### Question flow

- A cinematic opening: a short animated story that conveys the idea of slowing
  down, about fifteen seconds long [O4]; a June 2026 recording starts on a
  mood line with no logo or pitch [O2].
- The app-tracking prompt appears before anything else in the November 2026
  hands-on [O4].
- The quiz: one question per screen with a conversational reply after each
  answer. Questions seen across the two sources: first name, what matters most
  (focus, sleep, being present, mental health), age, self-description (for
  example entrepreneur, student, creative, caregiver), a guess of daily screen
  time with an explicit note that a best guess is fine, and the biggest
  distractions (social, games, shopping) [O2, O3, O4]. The November count is
  about four questions; the June recording has more, so length varies by
  build.
- Personalization: the daily guess and the other answers are echoed back in
  first person, with the user's name, on a loading screen, and reused on the
  plan and paywall screens [O2].
- A sign-in wall (Apple, phone or email) appears before any value is shown in
  the June recording [O2].

### Projection

- The daily guess is turned into days per year on the phone, then into an
  animated counter of years of life, footnoted as a projection of current
  habits [O2, O4].
- The loss is then flipped into a recoverable gain: years back, a percentage
  reduction, days back this year [O2, O4].
- The input is a guess, not measured data. One teardown flags that a crisp
  projection makes an estimate look measured and recommends labelling numbers
  as estimate, measured or goal [O3]. The other notes that the real screen time
  figure only appears on the home screen after the paywall [O4].

### Screen Time permission

- Requested after the quiz and before the paywall in both recordings [O2, O4].
  Where the projection sits relative to the permission differs between builds:
  before it in November [O4], after it in June [O2].
- A pre-prompt frames the permission as a secure connection to Screen Time
  settings and states that the data stays on the phone [O2, O4]. In the
  November build the pre-prompt imitates Apple's own dialog [O4].
- The notification permission follows immediately, framed as gentle nudges
  that can be turned off later [O2, O4].

### First value moment

- After the paywall: the home screen shows the real daily total with the apps
  responsible [O4], and a setup card points to the next step [O2].
- A walkthrough asks for up to three distracting apps and then invites the
  user to try opening one, to see the block work [O3].
- Two ambiguities were observed: a coach screen said apps were being blocked
  while the block list showed none [O3]; a proposed schedule blocked the
  reviewer's work app, and category selection in Apple's picker swept in far
  more apps than intended [O4].

### Social proof

- Product page: a rating badge with a six-figure rating count, a design award
  badge, outcome percentages, hours-saved totals and short testimonials,
  including one from a public productivity creator [O1].
- Onboarding and paywall: a round user-count claim next to a review-count
  claim on the paywall lead screen [O2]; press names in the web funnel [O5];
  a share of similar users claimed to succeed with a proposed rule [O4].

### Paywall

- Type: closable ("soft paywall, trial required" in the recording's tags),
  placed after the quiz [O2].
- Lead screen: a before-and-after bar of daily screen time with a headline
  about the hours back, plus the user and review counts [O2].
- A screen asks when to be reminded before the trial ends (two or three days
  before), which doubles as the notification opt-in [O2]; the November build
  previews the reminder text including the cancel-by date [O4].
- Plan screen: a day 1, day 6, day 7 timeline (start today, a report around
  day six, the next step on day seven); two yearly options, one after a free
  week and one with a 30-day intro at a small price; the annual price with a
  daily equivalent; a note that nothing is due now under the trial button; a
  mention of family sharing [O2, O3, O4].
- Declining leads to a monthly downsell, still led by the trial button [O2].
- On Apple's cancellation sheet the app reminds that the paid features protect
  the streak [O6].
- A separate web funnel (13 browser screens: three questions, information
  screens, a prediction, an email gate, then the paywall) sells a three-day
  trial with a countdown for a reserved trial, a zero-due-today headline, three
  plans each led by a per-day figure, a money-back tile and a one-tap-cancel
  tile, charged on the web; the monthly plan is preselected there, unlike in
  the app [O5].

### Trial and pricing

- Trial presentation: the free week is sold as an experiment with a timeline of
  what happens during it; the reminder choice removes the fear of forgetting
  to cancel [O2, O3, O4].
- In-app purchase list (US, 2026-12-04): a yearly plan at about a hundred
  dollars, a monthly plan at about twenty, weekly plans at about five (one
  labelled for students), and an older annual product at a lower price; no
  lifetime [O1].
- The web funnel's prices differ from the in-app ones [O5].
- A free tier exists: the description calls the app free and a review visible
  on the page says blocking options remain without a subscription [O1].

## 2. BePresent

**What it is.** A screen-time app built around blocking sessions, a daily
goal, streaks, weekly leaderboards, group sessions and points redeemable for
partner rewards; the description also mentions a monetary stake on the goal
[B1]. The vendor's ad page claims basic blocking and tracking are free for
good, while many reviewers describe the app as entirely paid [B4].

### Question flow

Recorded October 2026, 46 screens in the tagline count [B2]:

- Opens on an outcome statistic (a weekly reduction claim) with a user count,
  before explaining what the app is.
- The app-tracking prompt comes second [B2].
- The mechanism in one line: blocking plus gamification (streaks,
  leaderboards, accountability) [B2].
- A social-proof screen with a user count, a five-star review count and a
  testimonial [B2].
- A name and email form, then Apple sign-in one screen later, before the quiz
  [B2].
- Demographic questions (the exact count is not given), one per screen with
  large buttons [B2, B5]. In the May version the daily goal and the most
  distracting app were asked in the quiz [B5]; in the October recording they
  come after purchase [B2].
- A loading screen that rotates user quotes [B2].
- After the paywall, about twenty setup screens: username, app selection, a
  daily goal pre-filled from the answers, the most distracting app, a
  fill-in intention sentence, an accountability buddy, when to disconnect
  (morning, before bed, at work), a named schedule, a never-block list with a
  skip, a widget, then a short tour [B2].

### Projection

- Years of life on the phone, then about half of that promised back [B2].
- The source says the projection uses the user's own data, but the Screen Time
  dialog appears later in the same recording. Whether the number is measured
  or computed from the answers is unverified [B2].
- The promise is restated in the user's numbers one screen before the paywall
  [B2].

### Screen Time permission

- After the quiz and the projection, softened by a privacy line (data never
  leaves the device), and before the paywall [B2].
- A reminder opt-in is shown as a sample notification rather than described
  [B2].
- The app-tracking prompt is the second screen, before anything is earned
  [B2].

### First value moment

- After purchase: a founder thank-you, then the setup screens that configure
  real blocks, ending with a confirmation that the settings are live [B2].
- The dashboard leads with the gap between today's usage and the goal, with
  the worst app broken out [B2].

### Social proof

- Product page: a top-of-category laurel, a testimonial card, the logos of
  reward partners [B1].
- Onboarding: the outcome statistic and user count first; a five-star review
  count and a testimonial; the founder story paired with a rating request
  before the paywall [B2].
- A first-person written pledge with the user's name and numbers right before
  the paywall [B2].

### Paywall

- Type: tagged soft with trial required, placed after the quiz [B2]; reviewers
  describe a gate immediately after onboarding [B4]. Not resolved.
- Reciprocity framing: the user has just promised, so the app offers a free
  week [B2].
- A screen offering two trial routes side by side: a free week, or a paid
  30-day trial at a small price; both lead to the same annual product [B2,
  B3]. RevenueCat cites it as an example of a trial reassurance pattern (give
  control, remove the fear of a surprise charge) and notes the paid trial is
  an introductory offer, not a monthly plan, because only an annual
  subscription exists [B3].
- In the recording the price appears only on Apple's purchase sheet [B2].

### Trial and pricing

- In-app purchase list (US, 2026-12-04): the annual plan at about sixty
  dollars with three-day, one-week, two-week and 30-day trial variants; annual
  products at lower price points; monthly products at two price points; a
  family product; no lifetime [B1]. The parallel variants indicate
  experimentation by eligibility, region or channel; what one user sees varies
  [B4].
- Reviews: the most common one-star story in a sample of recent written
  reviews is being charged after a short trial; some ask for a one-time
  purchase [B4]. A review visible on the product page says a promised
  trial-reminder never arrived [B1].

## 3. Brick

**What it is.** A small physical device plus a free companion app. Tapping the
phone on the device starts a block; tapping again ends it. A second product
blocks chosen apps automatically when the phone comes near it by Bluetooth
[K1, K2]. The app has no in-app purchase list on its product page [K1].

### Question flow

- None. First run is a setup wizard: account by email and a verification
  code, the Screen Time permission, then the first mode (what the mode helps
  with, then Apple's own app picker to choose the blocked apps), then tips
  [K3]. Android adds accessibility, alarm and notification permissions [K6].
- No quiz, projection, sign-in-with-Apple or paywall inside the app [K3].
- The product page shows a mode screen with the time blocked today, a timer of
  how long the phone has been blocked, the category picker, a schedule editor
  and a weekly activity chart [K1].

### Projection

- None found on the product page or in the support guides [K1, K3].

### Screen Time permission

- Immediately after account creation, before the first mode is configured
  [K3]. Apple requires a device passcode, which can be removed after the
  first block [K3].

### First value moment

- The first tap: the phone is blocked until the device is tapped again. The
  vendor's argument is that the block is physical, so it cannot be swiped away
  [K2].
- Five emergency unblocks are included; when all are used, more can be
  requested with a short survey and arrive within a business day [K1, K4].
  Strict mode prevents deleting the app during an active block [K5].

### Social proof

- The description lists press outlets that featured the product and claims a
  five-figure count of five-star reviews; it positions the device as a gift
  [K1].
- No social proof inside the app was found; the purchase happens on the
  website before install [K2].

### Paywall

- None in the app. The decision is made on the website, which lists device
  prices, a 30-day money-back guarantee and health-account payment [K2].

### Trial and pricing

- One-time hardware prices (device, Night variant, case, a gift set); the app
  is free; there is no subscription and therefore no lifetime plan to buy
  [K1, K2]. The guarantee plays the role a trial plays elsewhere [K2].

## 4. Brainrot

**What it is.** A gamified blocker: a cartoon brain avatar that decays with
scrolling and recovers with focus, plus blocking, a focus timer, schedules and
insights. The description states that every feature needs a subscription [R1].

### Question flow

Recorded flow of 38 screens, paywall included [R2]:

- A welcome stretch of about seven screens with the app's promise [R2, R5].
- About seven question screens in two blocks, including how screen time
  affects the user most, interleaved with short factual asides [R2, R5].
- An interactive slider that lets the user feel the brain character weaken
  [R2].
- An analyzing screen, then a personalized result stretch of about eight
  screens that names an attention profile [R2, R5].
- Benefit screens, a social-proof screen, a rating request, more benefits,
  then a hold-to-commit interaction [R2, R5].
- The founder describes relentless small experiments (moving a slide,
  reordering two screens) as the onboarding method [R6].

### Projection

- Years on the phone, with the remaining life drawn as dots [R2].

### Screen Time permission

- Not verified. A review says the paywall comes after setup, which implies the
  permission is requested earlier in the first run [R3]; the recorded flow
  shows the paywall as the final onboarding screens and annotates no
  permission screen [R2].

### First value moment

- The brain's score and the "top offenders" list on the home screen [R1]; a
  question from the brain before a blocked app opens [R1, R3].
- Themes unlock with streaks [R1, R2].

### Social proof

- University names as authority for the claims [R2, R5]; a five-star user
  review as a product-page screenshot [R1]; a rating request placed before
  the paywall [R2].

### Paywall

- Type: hard. Canceling shows no offer and returns to the paywall [R2]; some
  reviewers got a half-price offer on closing instead of access [R3].
- Layout: the yearly plan first and selected by default, with a save badge;
  the monthly plan second [R2].
- No plans-and-features tour; the paywall is the last onboarding step [R2].

### Trial and pricing

- One recording shows a three-day trial on the yearly plan and none on the
  monthly [R2]. The vendor's FAQ and the product description mention no trial
  [R1, R4], and several reviewers saw none [R3]; whether a trial appears
  depends on the account.
- In-app purchase list (US, 2026-12-04): yearly products at three price
  points, monthly at two, a weekly product, and one-time full-access products
  that the FAQ does not describe [R1, R4]. The FAQ names one monthly price and
  a yearly range, and mentions no lifetime plan [R4].
- Reviews in a sample of recent written reviews: most mention price; the main
  complaint is learning the cost only after setup; the weekly price is the
  most criticized; the discount on closing is called manipulative; some
  report charges after cancelling and schedules that did not start [R3].

## 5. SocialLite

**What it is.** An app that removes short-form video feeds and recommendation
tabs from social platforms while keeping direct messages. On iOS it loads the
platforms' websites inside itself and shields the native apps through Screen
Time, redirecting the user into its own version [L1, L3, L4]. Everything
requires a subscription [L1, L3].

### Question flow

Recorded October 2026, 30 screens in the tagline count [L2]:

- The app-tracking prompt is the first real screen, framed as helping the app
  reach more people [L2].
- A demonstration that the apps stay the same minus the algorithm; a fork
  between a plan for the user alone and one for the family; a before-and-after
  demonstration per platform [L2].
- An attribution survey (where the user heard of the app) [L2].
- Questions: hours spent scrolling daily, with a high average shown before the
  answer; age, to draw life in weeks; why not just delete social media; what
  the user tried before to cut back [L2].
- Scripted emotional pacing: a not-alone-but-bad-news screen, the life-in-weeks
  grid, the share of waking hours lost, a minute count, concrete equivalents
  of the time lost, a shame-removal screen, an insider quote, a positioning
  screen against other blockers [L2].
- Then hours back with a choice of how to spend them, a hold-to-commit pledge
  placed before account creation, sign-in reframed as a formality, Apple
  sign-in, an optional referral code, a family upsell, a before-and-after
  outcome screen, and three claims answering three objections [L2].

### Projection

- Share of waking hours on the phone, minutes and hours, then hours back in
  the first year and days back, with concrete equivalents [L2].
- The input is the user's answer to the scrolling question, anchored by a
  high average [L2].

### Screen Time permission

- After purchase, during setup: pick the apps, allow Screen Time, select the
  same apps again in Apple's picker, then toggle features [L4]. The recorded
  flow annotates no Screen Time screen before the paywall [L2].

### First value moment

- After purchase: a four-minute setup, then a tour, a widget offer and a sleep
  mode [L4]. Opening the real Instagram or YouTube shows a redirect screen
  into SocialLite [L4].
- The product page shows a picker with the platform icons around the app's
  mark and a seven-day bar chart [L1].

### Social proof

- First screenshot: a user-count claim in the millions and a rating with a
  review count [L1]. In the flow: an insider quote, expert quotes, a user
  count with the rating, and App Store reviews stacked on the paywall [L2].

### Paywall

- Type: hard [L2].
- Layout: the monthly plan framed as flexible, the annual plan shown per week
  with a save badge and a strikethrough anchor; no trial in the recording
  [L2].
- Objection handling right before: three claims (the apps keep working, no
  friends are lost, and so on) against three objections [L2].

### Trial and pricing

- Vendor's pricing page (US reference prices): monthly and yearly only, with
  the note that a free trial is not guaranteed and depends on eligibility,
  platform and region [L3].
- In-app purchase list (US, 2026-12-04): yearly products at three price
  points and monthly at two, with no "Pro" tier actually existing according to
  the FAQ [L1, L3]; no lifetime.
- Reviews visible on the product page: one says the unpaid account remains
  usable, just less conveniently; another lists features missing before a
  business user would subscribe [L1]. The vendor's description and FAQ state
  that everything requires a subscription [L1, L3].

## Patterns across the five

1. **A quiz precedes every ask.** The four subscription apps run one question
   per screen with large buttons and a visible reaction to each answer; the
   hardware product has none [O2, O4, B2, R2, L2, K3]. Every quiz answer is
   reused later (plan, paywall header, pre-filled goal); a question with no
   downstream effect is flagged as a waste by the teardown itself [O2].
2. **A projection turns time into a life number.** Years on the phone from an
   estimate or from data, then the same number offered back [O2, O4, B2, R2,
   L2]. Inputs are guesses or anchored answers more often than measurements;
   one source recommends labelling estimate, measured and goal [O3].
3. **The Screen Time permission sits after the quiz and before the offer** in
   the two long-established subscription apps [O2, O4, B2], after purchase in
   the redirect-based app [L4], immediately in the setup-only app [K3].
4. **A micro-commitment precedes the price**: a hold-to-commit button, a
   written pledge, a gesture on a personalized summary [O2, B2, R2, L2].
5. **Social proof is a lead element, not a footer**: a user count and a rating
   on the paywall's first screen; testimonials; authority from press,
   universities or insiders [O1, O2, B2, R2, L2].
6. **The trial is presented as controlled, not free**: a reminder choice, a
   timeline of what happens during the trial, a nothing-due-now line, or a
   paid longer trial [O2, O3, B2, B3]. The hard-paywall apps offer no such
   reassurance and their written reviews say so [R3].
7. **Yearly first, selected by default, with a save badge; monthly second as
   the anchor** [O2, R2, L2]. Weekly plans appear in two apps [O1, R1]; a
   one-time purchase in one [R1]; a paid introductory period in two [O2, B2].
8. **Parallel price points for the same plan** in all four subscription apps,
   which indicates experimentation by eligibility, region or channel [O1, B1,
   L1, R1].
9. **The first proof of blocking comes after the paywall** in Opal and
   BePresent, in a setup or walkthrough phase [O2, O3, B2]; the hands-on
   sources found that phase ambiguous (an empty block list, a wrong proposed
   rule) [O3, O4].
10. **The most common written-review complaint is the charge after a short
    trial, and the cost discovered late** [B1, B4, R3].
11. **Retention messaging on the cancellation sheet** is used by few apps in
    the category: Opal reminds users there that the paid features protect the
    streak, and one sec offers extra months of the yearly plan there [O6].
12. **Reports are a ritual**: a weekly ring against the usual, a daily review
    against the goal, a first report promised around day six of the trial
    [O1, O2, B1].

## What this app should adopt

The mechanism here is different from all five: apps open when a task is
finished, not when time passes. The quiz, the plan and the paywall should
therefore end on something to finish, not on a screen-time target alone. Each
recommendation names the roadmap task it feeds.

### For P2-04, native onboarding

1. **Three questions, one per screen, large buttons, each with a visible
   consequence** (roadmap: what distracts you, daily screen time estimate,
   goal). Adopt. Suggested set: what distracts you (category chips that
   pre-fill Apple's picker), what you want to finish first (the first locking
   item, typed by the user), and a daily screen time estimate with an explicit
   note that a guess is fine. Why: the quiz is the category's universal
   structure [O2, O4, B2, R2, L2]; P1-14 found that a first item the user
   typed themselves engages more than a preselected default; and Botsi's own
   annotation is that a question must change something downstream [O2].
2. **A plan screen that plays the answers back**: the chosen apps, the first
   item, the estimate and the goal, in the user's words. Adapt from the
   coach-style replay and the pre-filled goal [O2, B2]. No pledge, no hold
   gesture, no fist bump: one clear start button. The micro-commitment
   devices exist to raise paywall conversion [O2, O6]; our paywall is not in
   onboarding (D11), so the device has no job to do here.
3. **Honest numbers on the plan and anywhere they reappear.** If P2-02 can read
   total usage, show it as measured; otherwise show the estimate labelled as
   the user's own guess; never draw an improvement chart by subtracting a goal
   from a guess [O3]. No life-in-weeks grid and no minute-count precision [L2].
4. **Screen Time permission after the quiz and plan, before the first item.**
   Adopt the order [O2, O4, B2]. Keep the existing pre-prompt with its three
   reassurances (the app never learns which apps are used; the user picks what
   is locked; data stays on the phone); add one line on what denial means and
   keep the denied and failed handling from PR #27. Do not imitate Apple's
   dialog [O4].
5. **The first proof of blocking inside the first session, before any offer.**
   After the permission and the picker, land on the first locking item and the
   one-off short lock from P1-14, so the shield is seen once in session one.
   Why: the two leading apps defer this proof until after the paywall and their
   teardowns found that phase ambiguous [O2, O3, B2, O4]; D11 already places
   our paywall after the first unlock, which only works if the first unlock
   happens.
6. **Preview the shield before asking for the permission.** The shield is the
   screen users see most (P1-03); showing it once during onboarding sets the
   expectation of what a block looks like [O3].
7. **Always a way out.** Keep Skip (which lands on setup) and Set up later;
   none of the four subscription flows offers a skip [O2, B2, R2, L2].
8. **Telemetry.** Keep the PR #27 event names: one `onboarding_step_viewed`
   per new step with a new step name; the `screen_time_auth_*` events and
   `first_shield_applied` unchanged. Quiz answers are never sent: no app
   names, no typed text; at most a coarse estimate bucket and a count of
   chosen categories.

### For P2-05, native paywall

9. **Layout order**: outcome header in the user's own numbers, what Premium
   changes (the existing feature list with the free-tier detail), the plan
   rows with the yearly plan first and highlighted and the monthly second, the
   purchase button carrying the trial and the billed amount, restore, then
   the terms. Why: yearly first and preselected is the category norm [O2, R2,
   L2]; the paywall should not carry every plan and feature [O6]; the current
   React paywall already has this order and the guideline 3.1.2(c) rule that
   the billed amount is never smaller or dimmer than the trial
   (`src/lib/subscriptionCopy.ts`).
10. **The trial timeline from the roadmap** (full access on day one, reminder
    on day five, billed on day seven), with the renewal date in plain sight
    whether or not a reminder is set. Adopt from the day 1 / 6 / 7 timeline
    [O2, O3]. A reminder the user chooses is the category's strongest
    reassurance [O2, O4, B3], and the category's most damaging review is a
    promised reminder that never came [B1]. So: ask for notification
    permission before promising the reminder; if it is not granted, show the
    date and promise nothing; cancel the scheduled notification when the
    subscription will not renew (roadmap). The reminder text should carry the
    end date and the renewal price, as the November build previews [O4].
11. **Stay closable.** A safe-area close button is already on the parity list.
    Brainrot's written reviews are dominated by the cost discovered after
    setup [R3]; the free tier is part of this app's listing
    (`docs/app-store/metadata/en-US/description.txt`).
12. **No urgency mechanics**: no countdown for a reserved trial [O5], no
    discount on closing [R3], no strikethrough anchors [L2]. They conflict
    with the roadmap's honest-trial goal and draw exactly the reviews Brainrot
    gets [R3].
13. **No weekly plan.** Weekly exists at Opal and Brainrot [O1, R1] and is the
    most criticized price at Brainrot [R3]. D5 settled monthly plus annual.
14. **Social proof: only what is true and current.** A rating and a count are
    the category default [O2, B2, L2], but a hard-coded count is a business
    figure in the repository. If Ali wants a rating line, it should come from
    store data at run time or from metadata he updates, never from a
    developer's guess. Otherwise the proof is the product: a preview of the
    shield and one line on how a lock ends (the task is finished). A
    real-app demonstration beat copy in the SocialLite recording [L2].
15. **Paid introductory period for users without trial eligibility**: Opal and
    BePresent sell a 30-day intro at a small price next to the free week [O2,
    B2, B3]. Interesting, but it needs new RevenueCat products, which agents
    may not create (AGENTS.md rule 2). Question for Ali, not a P2-05 change.
16. **Cancellation path**: Apple's retention messaging on the cancel sheet is
    barely used in the category [O6]. Out of scope for P2-05 (purchases are a
    high-risk area); a candidate for a later task.

### For P2-06, weekly report

17. **One big number, one comparison.** The category's reports lead with a
    single figure and one comparison: a ring against the usual week, a daily
    review against the goal, a seven-day bar chart [O1, B1, L1]. Ours: the
    number of times the shield stopped the user this week (needs P1-04's
    counter), the locking items finished, and the streak; the breakdown per
    day is Premium (D4).
18. **Measured versus estimated, labelled.** The stopped count is measured by
    our own shield logic; any "time reclaimed" figure is an estimate and must
    say so [O3].
19. **The first report as a trial beat.** Opal promises the first report
    around day six of the trial [O2, O3]. The roadmap's day-7 report with the
    trial offer for non-subscribers is the same moment; the report itself
    should exist from the first week for everyone, with the offer only on that
    day and with its own `source` on `paywall_viewed`, as P1-12 did for its
    triggers.

### Device-only behaviour these recommendations depend on

Nothing here was verified on a device; the builders of P2-04, P2-05 and P2-06
should list these for Ali:

- The pre-prompt, the system permission sheet and Apple's picker in sequence,
  including a denial followed by a grant from Settings.
- The first shield seen in session one after the one-off lock.
- The day-5 local notification arriving, its text, and its cancellation when
  the trial is cancelled or the subscription will not renew.
- The report's numbers against what the shield actually showed.

## What not to copy

- **Text, visuals, icons, brand voice** of any app here (AGENTS.md rule 7;
  App Store guideline 4.1). The brain avatar, the gem, the ring, the badge
  styles and the named profiles are theirs; the shield and its copy stay ours.
- **The app-tracking prompt as the first screen** [O4, B2, L2]: it asks before
  anything is earned and the category's own teardowns flag it. Install
  attribution here uses Apple's attribution (D15), which needs no tracking
  prompt.
- **A name, an account or a sign-in wall before the value** [O2, B2, L2]. The
  app has no accounts and does not need them.
- **Fear and guilt framing**: life-in-weeks grids, a bad-news beat, shares of
  waking hours described as lost [L2, B2]. The product's tone is that
  finishing a task opens the phone; the projection, if shown, is time
  reclaimed.
- **A projection from a guess presented as measured**, or a before-and-after
  chart built by subtracting a goal from an estimate [O3, O4].
- **A rating request inside onboarding** [B2, R2, L2]. Not a step; the system
  review prompt belongs to a genuine moment decided separately.
- **Hard paywalls** [R2, R3, L2]: they conflict with the free tier. And
  **discounts offered on closing** [R3]: they conflict with the honest-trial
  goal and are called manipulative in reviews.
- **Countdown timers for a reserved trial** [O5] and **strikethrough anchors**
  [L2].
- **Weekly plans** [O1, R1].
- **Borrowed authority**: university logos, insider quotes, press names used
  as proof [R2, L2, O1]. Licensing and accuracy risks, and nothing to do with
  the mechanism.
- **Leaderboards, group sessions, referral rewards, partner rewards, monetary
  stakes** [O1, B1]: each is a product of its own and several are new paid
  services (AGENTS.md rule 6).
- **A web checkout funnel** [O5]: a separate project with its own compliance
  questions; not part of the SwiftUI migration.
- **Imitating Apple's dialogs** to raise permission opt-in [O4].

## Open questions for Ali

1. Paywall social proof: should the paywall show the App Store rating, and if
   so, who keeps the figure current?
2. A paid introductory period for users who cannot get the free trial (Opal
   and BePresent do it): worth new RevenueCat products, or keep the plain
   price?
3. A one-time purchase (Brainrot's purchase list includes one; BePresent's
   reviewers ask for one): wanted at some point? It would be a new product and
   a pricing decision, not an agent change.
4. Apple's retention messaging on the cancellation sheet: a later task?

## Sources

All URLs were reachable on 2026-12-04 unless noted. "Recorded" is the date the
teardown's flow was captured.

| Tag | Source | Type | Date | URL |
| --- | --- | --- | --- | --- |
| G1 | Apple App Store chart feeds, US store, genres 6002, 6007, 6012, 6013 | Public data | read 2026-12-04 | https://itunes.apple.com/us/rss/topfreeapplications/limit=200/genre=6007/json (same form for the other charts) |
| O1 | Opal: Screen Time Control, App Store product page (US): description, in-app purchases, screenshots, reviews | Store page | read 2026-12-04 | https://apps.apple.com/us/app/opal-screen-time-control/id1497465230 |
| O2 | Botsi, Opal onboarding flow: full teardown | Recorded flow | recorded 2026-06 | https://www.botsi.com/resources/flows/apps/opal |
| O3 | ScreensDesign, Opal onboarding and paywall: from Screen Time to the first real block | Teardown article | 2026-11-26 | https://screensdesign.com/articles/opal-onboarding-paywall-analysis |
| O4 | Eddy Bogomolov, Opal knew my screen time (but showed it after the paywall) | Hands-on teardown | 2026-11-09 | https://eddybogomolov.com/blog/why-a-screen-time-app-should-measure-before-it-asks |
| O5 | FunnelFox, How Opal makes money: the paywall and web-to-app funnel | Funnel teardown | undated; data tied to 2026-09 | https://funnelfox.com/web2app-funnels-library/opal |
| O6 | RoastMyApp, Mobile App Onboarding: 47 Screen Time Control Apps Ranked Into 5 Tiers | Cross-app study | 2026-11-18 | https://www.roastmyapp.co/mobile-app-onboarding/screen-time-control-apps |
| B1 | BePresent: Screen Time Control, App Store product page (US) | Store page | read 2026-12-04 | https://apps.apple.com/us/app/bepresent-screen-time-control/id1644737181 |
| B2 | Botsi, Bepresent Screen Time Control onboarding flow: full teardown | Recorded flow | recorded 2026-10 | https://www.botsi.com/resources/flows/apps/bepresent-screen-time-control |
| B3 | RevenueCat, Multi-Step Paywalls: Examples, Patterns and How to Test | Vendor blog | undated | https://www.revenuecat.com/blog/growth/multi-step-paywall |
| B4 | FOCO, BePresent App Review 2026 | Review with a sample of recent reviews | 2026-11-03 | https://www.tryfoco.com/bepresent-app-review |
| B5 | Kristen Berman, BePresent: Three things every product onboarding should have | Video teardown with notes | 2026-05-21 | https://kristenberman.substack.com/p/bepresent-three-things-every-product |
| K1 | Brick, App Store product page (US) | Store page | read 2026-12-04 | https://apps.apple.com/us/app/brick-ditch-distractions/id6448794069 |
| K2 | Brick, vendor website: products, prices, guarantee, how it works | Vendor page | read 2026-12-04 | https://getbrick.com/ |
| K3 | Brick support, Brick iPhone Setup Guide | Vendor support | read 2026-12-04 | https://support.getbrick.com/en/articles/10360513 |
| K4 | Brick support, What are Emergency UnBricks and how can I replenish them? | Vendor support | read 2026-12-04 | https://support.getbrick.com/en/articles/7950209 |
| K5 | Brick support, Brick Basics: Make Brick Stricter | Vendor support | read 2026-12-04 | https://support.getbrick.com/en/categories/1286465-brick-basics |
| K6 | Brick support, Brick Android Setup Guide | Vendor support | read 2026-12-04 | https://support.getbrick.com/en/articles/10398273 |
| R1 | Brainrot: Screen Time Control, App Store product page (US) | Store page | read 2026-12-04 | https://apps.apple.com/us/app/brainrot-screen-time-control/id6744338972 |
| R2 | Onbo-hub, Brainrot onboarding flow and paywall | Recorded flow | undated | https://onbo-hub.com/apps/brainrot |
| R3 | FOCO, Brainrot App Review | Review with a sample of recent reviews | 2026-10-29 | https://www.tryfoco.com/brainrot-app-review |
| R4 | Brainrot FAQ | Vendor page | read 2026-12-04 | https://thebrainrotapp.com/faq.html |
| R5 | RoastMyApp cross-app study (same page as O6) | Cross-app study | 2026-11-18 | https://www.roastmyapp.co/mobile-app-onboarding/screen-time-control-apps |
| R6 | Profitable Founder, Brainrot App: how the founder grew it | Interview summary | 2026-11-02 | https://www.profitablefounder.xyz/blog/brainrot-app |
| L1 | SocialLite-Block Reels and Shorts, App Store product page (US) | Store page | read 2026-12-04 | https://apps.apple.com/us/app/sociallite-block-reels-shorts/id6757661674 |
| L2 | Botsi, Sociallite Block Reels Shorts onboarding flow: full teardown | Recorded flow | recorded 2026-10 | https://www.botsi.com/resources/flows/apps/sociallite-block-reels-shorts |
| L3 | SocialLite website: pricing and FAQ | Vendor page | read 2026-12-04 | https://sociallite.app/pricing/ and https://sociallite.app/faq/ |
| L4 | Habit Doom, SocialLite Review: Does It Work, and Is It Safe? | Hands-on review (India store) | 2026-11-25 | https://habitdoom.com/blog/sociallite-review |

Not read in full, so not relied on: the founder's Reddit post about Brainrot
(blocked for automated readers), a Medium profile of the same founder
(blocked), Consumer Reports on Brick (paywall), the Wirecutter review of Brick
(blocked for automated readers).
