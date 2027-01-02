# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

## Users

Anyone who is losing time to their iPhone. There is no fixed persona: Steadlock is for
a general iPhone owner who wants their time back, and the first run adapts to whoever
arrives (it asks what they want to get done and builds a plan from the answer), so copy
and screens stay broad. Confirmed by Ali, 2026-12-20.

Most installs come from the US and from Western and Central Europe (roadmap, "Why this
plan"). The app ships in English, Turkish, German, Spanish and French; Dutch was
declined for now (decision D14). Ali holds the exact audience and conversion figures;
they are not in the repository.

## Product Purpose

Steadlock makes the to-do list the key to the phone. A to-do or a daily routine marked
**Locking** keeps the apps the user chose blocked system-wide, through Apple's Screen
Time frameworks, until that item is checked off. It exists because a timer can be
waited out and a blocker dismissed: the only way back into a distracting app is to
finish the job.

Success, as the roadmap states it: a first session that ends with a working block
(`first_block_created`, `first_shield_applied`), activation that turns into trials,
streaks that last, and the German, Spanish and French markets, all on a native app in
which no user ever loses data, a streak or a subscription.

## Positioning

"Earn your apps back." Task-based locking is the hero and stays the hero: apps open
again the moment the work is done, with no timer to wait out and no "five more
minutes". The sleep lock, the screen time report, streaks and milestones exist to make
that one promise stick, not to sit beside it (confirmed by Ali, 2026-12-20). A
time-based blocker promises less screen time; Steadlock ties access to a finished
task.

## Operating Context

- **First run.** The user answers a few questions, allows Screen Time access, picks the
  apps to block and saves a first locking task, so the first session ends with apps
  actually blocked. A backup found in iCloud is offered for restore before the
  questions.
- **Every day.** Dailies and to-dos are checked off on the Today tab; a blocked app
  shows the shield instead of opening; the widget shows what is still locked from the
  Home Screen and the Lock Screen; reminders arrive as notifications. Timed routines,
  scheduled blocks, focus sessions and the sleep lock cover the rest of the day.
- **Enforcement is Apple's.** Blocking needs Screen Time authorization and keeps
  running with the app closed (a DeviceActivity monitor re-applies it). A mistake here
  can lock a user out or leave it unblocked.
- **Devices.** iPhone first. iPad shows a sidebar and can block too. On a Mac (the
  iPad app on Apple silicon) the lists work and blocking does not.
- **No account, no server of Steadlock's own.** Items, streaks and history stay on the
  device and merge across devices through iCloud sync. Which apps are blocked, and
  every blocking setting, is per device.
- **Paying context.** Steadlock earns money by subscription, with a free trial. People
  from before 1.3 keep the free plan; from 1.3 a test decides whether new users have
  one. Either way the first run also has to sell Premium honestly.

## Capabilities and Constraints

What exists today:

- **Locking items.** Locking to-dos and locking dailies with optional start times;
  per-day streaks and streak freezes; an optional barcode scan as proof a routine is
  done.
- **Time-boxed locking.** Focus Sessions, Scheduled Blocks (pausable, with schedule
  templates), a calendar lock for the timed events of the next seven days, any of which
  can be left out, and a nightly sleep lock.
- **Ways out, deliberately narrow.** Strict Mode; an Emergency Pass (fifteen minutes,
  once a day; three a day with Premium) behind a waiting room; "Prevent uninstall
  while blocking".
- **Seeing progress.** Five tabs (Today, Blocks, Stats, Sleep, Profile), a screen time
  report, block statistics, a weekly report and milestones.
- **Reminders.** One switch per kind of notification.
- **Data.** Export, import and an automatic backup; iCloud sync that merges and never
  overwrites; "Reset app data" removes the lists and settings and nothing else.
- **Widgets** for the Home Screen and the Lock Screen, with "mark done" where no scan
  is required.

Free and Premium (who has the free plan: `docs/paywall-test.md`):

- **Free:** one open locking to-do a day (finished ones stop counting), one locking
  routine, one streak freeze a month, one Emergency Pass a day.
- **Premium:** no limits on locking items, three freezes a month, three passes a day, a
  custom shield message, shield color themes and the per-day weekly breakdown.
- **Plans:** monthly and yearly from RevenueCat (`default` offering, entitlement
  `premium`); the 7-day trial of the yearly plan shows only to users RevenueCat
  reports eligible. The paywall is Steadlock's own SwiftUI screen, not a store kit.
- **When Premium is offered:** once in the middle of the first run, right
  after Screen Time access is granted and before anything is set up (decision
  D11 as amended by P3-16 and P3-22; Ali: "as Opal does it"), once right after the
  user's first unlock, when a free limit is hit, from Profile, and in the
  weekly report on day 7. New users without a free plan see it once the first run is
  finished instead, and again whenever their Premium has ended.

What every change must preserve:

- User data, streaks and subscriptions survive every change: a change to stored state
  ships with a migration and a test that loads the old format.
- Telemetry event names from PR #27 never change; events go through one entry point
  and carry no personal data, no app names and no typed content.
- The app is called **Steadlock** (formerly TaskLock) in every user-facing string,
  from one source; internal identifiers keep "tasklock".
- No paid services, no heavy dependencies, no accounts.
- App Review rejects a binary that links a Screen Time framework without the Family
  Controls entitlement, and subscription metadata that leaves out terms, length or
  price.
- An app Ali saw elsewhere is a reference only when a task names it. Then its screens,
  order, step count, density and feel are matched, while the wording and the visuals
  are written fresh, and its name, images and features are never taken (confirmed by
  Ali, 2026-12-20).
- Everything written in the repository, UI strings in the base language included, is
  English.

## Brand Commitments

- **Name.** Steadlock, renamed from TaskLock (decision D6). The name is never typed
  into a string: it comes from `AppBrand.displayName` in Swift and the
  `APP_DISPLAY_NAME` build setting.
- **Legal and support.** The support page and the privacy policy are hosted at
  `celikj.github.io/tasklock-legal`; the contact address is `celik@alifirat.xyz`. The
  `tasklockapp.com` domain is not Steadlock's and is never used (decision D8).
- **Private by design is part of the promise.** The app never learns which apps were
  picked, because Apple's Screen Time holds the selection; content stays on the device
  and in the user's iCloud; analytics run on a random ID per install.
- **Nobody is locked out by a paywall.** When Premium ends for someone without a free
  plan, every lock opens, the uninstall lock and Strict Mode let go, and their items
  stay readable and can be exported. When the store can't answer, the app stays usable.
- **Honest numbers and prices.** A trial is called free only when it is free for that
  user; the weekly report says "about N times"; an approximate count is labelled
  approximate.
- **Voice** (inferred from the shipped store copy and What's New; not yet confirmed):
  direct, second person, short sentences, firm and on the user's side ("Finish the
  job", "Prove it"); no hype and no shame. Per language (glossary): formal `siz` in
  Turkish with bare-form button labels, informal `du` in German, `tú` in Spanish, `tu`
  in French; "Premium" stays untranslated.
- **Terminology** (`docs/i18n/glossary.md`): locking item, daily, streak, freeze,
  Emergency Pass, Strict Mode, Focus Session, Scheduled Block, shield. Each term names
  one feature only.
- **Look on the tabs and covers.** The plain system look since PR #124: system
  typeface, platform controls and grouped lists, no gradients. Its parts are shared,
  not per screen: one palette with Light and Dark values (`Palette.swift`), one motion
  vocabulary (`Motion.swift`) that honors Reduce Motion, one haptics helper. The app
  follows the system's Light or Dark Mode unless the user picks one.
- **The first run is the one departure from that look** (Ali's choice of
  2026-12-20, from four dealt looks): the category's standard skeleton (a near-black
  ground, a bright centrepiece, short centered titles, one light pill button at the
  bottom of each screen and a plain-text line above it) in the atmosphere of a dark
  cinema (a warm beam from the top, a tagline that types itself, the orange padlock
  that reacts to answers, apps opening when the practice task is checked off). Dark
  in both appearances, on the palette's own house tokens. The rest of the app keeps
  the plain system look.
- **Assets.** The app icon and the launch padlock in `ios/App/App/Assets.xcassets`;
  the shield's own themes in the shield extension.

## Evidence on Hand

- **Store copy** in five languages: `docs/app-store/metadata/` (name, subtitle
  "To-Do Focus & Screen Time Lock", description, keywords, promotional text) and the
  What's New drafts in `docs/app-store/whats-new/`.
- **Telemetry**: the event table and the activation and monetization funnels in
  `docs/telemetry.md`. Aptabase and PostHog (EU) hold the live figures, which Ali
  reads.
- **Research**: teardowns of onboarding and paywall patterns of other screen-time
  apps, and the native plan of each screen, under `docs/research/`.
- **Quality record**: `docs/qa/regression.md`, a device checklist of everything the
  app does; `docs/app-store-review.md`, the record of two App Review rejections and
  their fixes.
- **Privacy**: `PRIVACY.md` and the App Privacy section of `docs/telemetry.md`.
- **Language**: `docs/i18n/` (glossary, string inventory).
- **Not at hand, not to be invented:** testimonials, review quotes, press, awards,
  usage statistics and benchmarks. App Store screenshots are not in the repository.

## Product Principles

1. **Earn your apps back.** The lock is the promise. Every surface, the first run
   before all, teaches "task, lock, unlocked when done", and nothing in the product
   undercuts it.
2. **Nothing is lost, ever.** Data, streaks and subscriptions outrank any redesign.
3. **Adapt to whoever arrives.** No persona is assumed: the plan comes from what the
   user answers, and the copy speaks to anyone.
4. **Say exactly what is so.** Prices, trials and numbers are stated as they are, and
   the app knows as little about the user as it can.
5. **One native system.** SwiftUI and the platform's patterns first; one palette and
   one motion vocabulary, extended rather than forked; feel (haptics, motion) is what
   makes it premium, not decoration.

## Accessibility & Inclusion

No standard is named. The practice is set by the device checklist
(`docs/qa/regression.md`, section 5), which every screen is expected to pass:

- Light and Dark Mode, and the largest type size, on every screen.
- Reduce Motion turns every animation into a plain state change; haptics still fire.
- VoiceOver labels, reading order and custom actions.
- English, Turkish, German, Spanish and French all hold at the largest size (long
  German and French labels).
