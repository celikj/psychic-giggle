---
name: Steadlock
description: One native SwiftUI app with two looks, the plain system look of the tabs and covers, and the house of the first run, dark in both appearances, on one palette.
colors:
  house: "#12100F"
  house-raised: "#211D1C"
  house-screen: "#FBF1E8"
  page-dark: "#12100F"
  page-light: "#E8E5E3"
  grouped-page-light: "#E8E5E3"
  surface-light: "#FFFFFF"
  card-dark: "#211D1C"
  card-light: "#FFFFFF"
  inset-dark: "#2E2827"
  inset-light: "#DFDAD7"
  control-light: "#EFEDEB"
  mark-dark: "#3A3332"
  mark-light: "#CAC4C1"
  accent-dark: "#FF6B7D"
  accent-light: "#D4213D"
  lock: "#D4213D"
  lock-text-dark: "#FFB3BC"
  lock-text-light: "#FFFFFF"
  peek-dark: "#E5304C"
  peek-light: "#D4213D"
  accent-text-dark: "#FF6B7D"
  accent-text-light: "#B3152F"
  visitor: "#FFD27A"
  visitor-glow: "#F59A4A"
  orange-dark: "#F97316"
  orange-light: "#EA580C"
  done-dark: "#34D399"
  done-light: "#046C4E"
  warning-dark: "#F59E0B"
  warning-light: "#92400E"
  danger-dark: "#EF4444"
  danger-light: "#B91C1C"
  streak-dark: "#FB923C"
  streak-light: "#9A3412"
  sky-dark: "#38BDF8"
  sky-light: "#075985"
  amber-dark: "#FBBF24"
  amber-light: "#92400E"
  purple-dark: "#A855F7"
  purple-light: "#7E22CE"
  muted-dark: "#6B7280"
  muted-light: "#4B5160"
  on-accent-dark: "#1E0A11"
  on-accent-light: "#FFFFFF"
  alert-dark: "#FBBF24"
  alert-light: "#92400E"
  caution-light: "#92400E"
  text-secondary-light: "#5E5355"
  text-tertiary-light: "#675B5E"
  text-secondary-dark: "#BDB0AB"
  text-tertiary-dark: "#A3968F"
typography:
  title2:
    fontFamily: "system-ui, -apple-system, sans-serif"
    fontWeight: 600
  largeTitle-rounded:
    fontFamily: "ui-rounded, system-ui, -apple-system, sans-serif"
    fontWeight: 700
  headline:
    fontFamily: "system-ui, -apple-system, sans-serif"
    fontWeight: 600
  body:
    fontFamily: "system-ui, -apple-system, sans-serif"
    fontWeight: 400
  subheadline:
    fontFamily: "system-ui, -apple-system, sans-serif"
    fontWeight: 400
  footnote:
    fontFamily: "system-ui, -apple-system, sans-serif"
    fontWeight: 400
  caption:
    fontFamily: "system-ui, -apple-system, sans-serif"
    fontWeight: 400
rounded:
  pill: "999px"
  row: "16px"
  card: "20px"
  toast: "12px"
  celebration: "24px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "12px"
  lg: "16px"
  xl: "20px"
  xxl: "24px"
  xxxl: "32px"
components:
  house-pill-button:
    backgroundColor: "{colors.house-screen}"
    textColor: "{colors.house}"
    typography: "{typography.headline}"
    rounded: "{rounded.pill}"
    height: "54px"
    padding: "0 12px"
  house-text-button:
    textColor: "{colors.house-screen}"
    typography: "{typography.body}"
    height: "44px"
    padding: "0 16px"
  house-row:
    backgroundColor: "{colors.house-raised}"
    textColor: "{colors.house-screen}"
    typography: "{typography.body}"
    rounded: "{rounded.row}"
    height: "54px"
    padding: "0 16px"
  house-row-chosen:
    backgroundColor: "{colors.house-screen}"
    textColor: "{colors.house}"
  house-chip:
    backgroundColor: "{colors.house-raised}"
    textColor: "{colors.house-screen}"
    typography: "{typography.subheadline}"
    rounded: "{rounded.row}"
    height: "48px"
    padding: "0 8px"
  house-chip-chosen:
    backgroundColor: "{colors.house-screen}"
    textColor: "{colors.house}"
  house-field:
    backgroundColor: "{colors.house-raised}"
    textColor: "{colors.house-screen}"
    typography: "{typography.body}"
    rounded: "{rounded.row}"
    height: "52px"
    padding: "0 16px"
  house-card:
    backgroundColor: "{colors.house-raised}"
    textColor: "{colors.house-screen}"
    rounded: "{rounded.card}"
    padding: "16px"
  house-title:
    textColor: "{colors.house-screen}"
    typography: "{typography.title2}"
---

# Design System: Steadlock

## Overview

**Creative North Star: "A dark room with someone in the keyhole"**

Steadlock is one native SwiftUI app (iOS 17 and later) with two looks, and every rule here says which look it belongs to. The first is the repository's own name for the tabs and the covers, **the plain system look** (PR #124): the system typeface, platform controls, grouped lists, no gradients, one dynamic palette with a dark and a light value per token, one motion vocabulary and one haptics helper. The adjectives this record adds to that name (plain, flat, system) are derived from the code, not from a user's words. The second is **the house**, the first run's twelve screens, which depart from that look by the owner's choice (Ali, 2026-12-20): dark in both appearances, on three tokens of the same palette (`house`, `houseRaised`, `houseScreen`), laid out in the category's standard skeleton, flat and dark.

The house's skeleton is fixed: a flat near-black ground, a bright centrepiece (the cherry padlock, Peek), short centred titles, one light pill button at the bottom of every screen and a plain-text line above it. The atmosphere is what makes it this app's: the tagline types itself out, each answer brings Peek closer to the keyhole and fills the thin progress line, and when the practice task is checked off Peek jumps out. The house refuses nothing of the platform's accessibility: Reduce Motion turns every animation into a plain state change while haptics stay, and every control carries its VoiceOver label.

The plain system look shares the palette but not the dark ground. Its screens draw with `Form` and `NavigationStack` over `Palette.groupedPage`, tint with `Palette.accent`, and take their buttons from `Glass.swift` (Liquid Glass styles on iOS 26, bordered styles before). What the two looks share is the rule of one source: every colour is a `PaletteToken`, every animation goes through `Motion`, every tap gives its haptic through `Haptics.swift`.

This record was written from the built code without a user in the loop. The North Star is the direction brief's own sentence; where the brief and the build differ, the build wins and the prose says so.

**Key Characteristics:**
- One palette, two looks: `Palette.swift` holds every token; the house uses seven of them and nothing of its own.
- The house is `#12100F` whatever the Appearance setting says; the rest of the app follows Light or Dark.
- System type throughout (SF Pro through SwiftUI text styles); rounded design only on the counting figure.
- One button per house screen: a 54 point pill of `houseScreen` with `house` text, and a plain-text line above it.
- Cherry (chosen by Ali over orange, 2026-12-28) is `accent` for what is touched or active, `lock` under white text and `peek` for Peek and the progress line; `done` appears for "open" and for the swipe that completes.
- No shadows anywhere: depth is tonal (`house`, `houseRaised`); the plain system look uses materials and glass.
- Every animation passes `Motion.adjusted(_:reduceMotion:)`; haptics are not motion and stay.

## Colors

One palette with two kinds of entry: the house tokens, which have a single value, and the app tokens, which have a dark and a light value. Every hex below is a literal in `Palette.swift`.

### The house (first run)

- **House** (#12100F, `house`): the ground of every first-run screen, a near-black with a little warmth. The same value in dark and light.
- **House Raised** (#211D1C, `houseRaised`): a row, a chip, a field, a card and the prompt preview on the house ground.
- **House Screen** (#FBF1E8, `houseScreen`): the screen, as in a cinema screen. Text on the house and the one pill button of each screen. At reduced alpha it is the second and third rank of text: 0.72 and 0.68 for detail lines, 0.6 for Skip and footnote notes, 0.55 for a placeholder, 0.52 and 0.5 for the quietest lines, 0.3 for the sheet's grabber, 0.14 for the progress track, 0.07 for an unchosen check's fill.
- **Accent** (#FF6B7D in dark, the house's only value since it is always dark, `accent`): the padlock, the check of a chosen row or chip, the progress line, the typed caret, the estimate figure and the slider tint.
- **Visitor** (#FFD27A, `visitor`; #F59A4A, `visitorGlow`): Peek, the light that lives in the padlock, and the room behind the keyhole. The same in both appearances, and used elsewhere only for the lit stars of the star window.
- **Done** (#34D399, `done`): only "open": the practice task's check once it is off and the pile's "Open" label. The practice screen's app pile takes its own colours.
- **Alert** (#FBBF24, `alert`): the refusal line under the Screen Time permission and the first item's save failure, in footnote.

### Brand and status (plain system look)

- **Accent** (#FF6B7D dark, #D4213D light, `accent`): fills, icons and tints on the tabs; the active tab bar pill at 0.14 alpha.
- **Accent Text** (#FF6B7D dark, #B3152F light, `accentText`): the accent as small text, where it must pass WCAG AA on the light page.
- **Orange** (#F97316 dark, #EA580C light): the paywall badge's and the upgrade card's gradient ends. No tab or cover draws a gradient of its own.
- **Done** (#34D399 dark, #046C4E light): done, unlocked, the barcode; the Blocks tab once everything is done.
- **Lock** (#D4213D in both, `lock`): the ground under white text, on filled buttons, the plus, the count badge and the locked card in light; `lockText` (#FFB3BC dark, #FFFFFF light) is the second line on that card. **Peek** (#E5304C dark, #D4213D light, `peek`): Peek's body and the progress line.
- **Danger** (#EF4444 dark, #B91C1C light): delete and the high priority.
- **Warning** (#F59E0B dark, #92400E light), **Amber** (#FBBF24 dark, #92400E light), **Streak** (#FB923C dark, #9A3412 light), **Sky** (#38BDF8 dark, #075985 light), **Purple** (#A855F7 dark, #7E22CE light), **Muted** (#6B7280 dark, #4B5160 light): one meaning each, as the names in `PaletteToken` say.
- **On Accent** (#1E0A11 dark, #FFFFFF light, `onAccent`): text and glyphs on an accent or status fill.
- **Alert** and **Caution** (#FBBF24 dark, #92400E light): an error line, a caution tag.

### Neutrals (plain system look)

- **Page** and **Grouped Page** (#12100F dark, #E8E5E3 light): a screen's background and a grouped screen's background (Settings, Blocker, Stats, Sleep). The light page is a cool stone, dark enough for a white card to stand out.
- **Surface** and **Card** (#211D1C dark, #FFFFFF light): a card on a modal screen and a card on a tab. White on the stone page so a card stays visible.
- **Inset** (#2E2827 dark, #DFDAD7 light): a field inside a surface.
- **Control** (#2E2827 dark, #EFEDEB light): a chip, a field, a quiet button. **Mark** (#3A3332 dark, #CAC4C1 light): an empty day, a bar's track.
- **Text of the second and third rank** (`PaletteText`): #BDB0AB and #A3968F in dark; #5E5355 and #675B5E in light, where the system's grey does not reach AA.

### Named Rules

**The House Is Dark Rule.** The first run is #12100F in both appearances. Nothing from the light palette lands on it, and its cover is shown in the dark style whatever the Appearance setting says.

**The Cherry Rule.** `accent` is for what the user's hand touches and for what is active or locked. In dark it is light enough to read on the page, so it carries dark `onAccent` marks; white text goes on `lock` instead. Red does not also mean trouble: errors and warnings are amber (`alert`, `warning`), and `danger` is only for delete and the high priority.

**The Token Rule.** A screen names `Palette` tokens and holds no literal of its own. The house's screens do this today; the dark neutrals are warm values of our own, not the system's, and lists set their rows to `card`.

## Typography

**System type, one face:** SF Pro through SwiftUI's text styles. There is no custom family, no bundled font and no point size written in the code; sizes are the text styles' own and scale with Dynamic Type. Rounded design appears in one place, the counting figure (`.largeTitle` rounded bold, monospaced digits).

The house caps Dynamic Type at `xxxLarge` (as the tab bar's labels do), so the labels keep their cells and the house's footer keeps its place at the largest sizes.

### Hierarchy

- **Title** (`title2`, semibold, `houseScreen`): a house screen's title, centred unless a list of rows follows it; the tagline that types itself; the "Apps Unlocked!" title (bold) on the tabs.
- **Figure** (`largeTitle`, rounded, bold, monospaced digit): the counting figure of the projection screen only.
- **Headline** (`headline`): the pill button's label (one line, scaling down to 60 percent); a house card's title; the billing banner's title.
- **Body** (`body`): rows, fields, the plain-text button (medium weight), Skip, the back chevron and row icons (semibold).
- **Subheadline** (`subheadline`): a title's detail line (regular), chips and the estimate figure (medium and semibold), the practice task (semibold), a card's text, the toast's title (semibold), the "days this year" line (`title3`, semibold).
- **Footnote** (`footnote`): the source line under the figure, restore notes, a row's detail, a settings row's second line, a refusal.
- **Caption** (`caption`, bold for the check glyph, semibold for the practice screen's state label) and **Caption 2** (semibold): the tab bar's labels, the tag, the toast's body.

### Named Rules

**The System Face Rule.** Text is SF Pro at the text styles above. Rounded design belongs to the figure alone; nothing else changes family, and nothing fixes a point size.

## Layout

**The house.** Designed on 390 by 844 points. Every screen is one frame, `HouseScreen`: a header, a scrolling column and a footer. The header holds Back (44 by 44), the 30 point padlock centred, Skip (44 by 44 minimum) and, 8 points under them, a 3 point progress line (a `houseScreen` track at 0.14, an `accent` fill never narrower than 10 points); it is inset 8 horizontally and 4 from the top. The column is inset 20 horizontally, 8 from the top and 16 from the bottom. The footer is inset 16 horizontally and 8 top and bottom, and holds the plain-text button and the pill 8 apart, the pill always last. The welcome, lock-check, notification and projection screens fill the height with their words (spacers of 24 to 48); the list screens sit under the header. The padlock is 150 points on the welcome, 130 on the lock check, 64 in the rating sheet, 99 in the practice pile and 30 in the header. Rows stack 12 apart, chips fill a two column grid 8 apart, cards 16 apart, the title block is 8 between its lines and 16 under it. The rating sheet is a medium or large detent with 24 horizontal and 20 vertical padding.

**The plain system look.** Grouped lists (`Form`) with the scroll background hidden over `Palette.groupedPage`, `NavigationStack` per tab, centred groups on iPad (`.readableWidth(nil)`, 600 for the Today segment), 16 horizontal padding on scroll pages, 20 between cards. The tab bar: three tabs, a 22 point symbol over a caption 2 label 3 apart, and the 58 point plus beside them; on iOS 26 a floating glass capsule (6 and 12 point insets), before that a full width bar with a divider. The three tabs draw their own title row in the page (`ScreenHeader`), and a thin bar with the title takes its place once it has scrolled away (`compactBar`). On a regular width the tabs become a sidebar. The streak-saved toast sits 16 from the sides and 84 from the bottom.

## Elevation & Depth

**No shadows.** Neither look draws a drop shadow. The house is flat with tonal layering: `house` under `houseRaised`. The padlock has no halo: its light is the visitor behind the keyhole.

The plain system look takes its depth from the platform: `.regularMaterial` for a floating card and `.ultraThinMaterial` for the celebration card before iOS 26, `glassEffect` on it; a 1 point divider on the bar; the system's grouped list separation. Buttons are platform buttons (`.borderedProminent` and `.bordered`, or `.glassProminent` and `.glass`), never custom fills.

### Named Rules

**The No Shadow Rule.** Depth is a darker or a lighter tone, never a cast shadow.

## Shapes

Continuous corners throughout the house: 16 points for a row, a chip, a field, the practice task and the prompt preview; 20 for a card; 24 for the celebration card and 12 for the toast in the plain system look. The pill button, the progress line and the tag are capsules. A chosen row keeps its shape and inverts (off-white on the house); a check is a 24 point circle, unchosen `houseScreen` at 0.07 under a 1.5 point stroke at 0.5, chosen solid `accent` with a bold check in `house`. The shackle is a capsule stroke of 10.5 percent of the padlock's size. The tab bar's active pill is a capsule of the tab's colour at 0.14.

## Components

**House parts (first run).** Every one is a `.plain` button with `buttonHaptic()`, so the control sinks to 0.96 over 0.12 seconds the moment a finger lands, and gives a solid impact at 0.8 once the finger has rested for 0.1 seconds, or as it lifts from a quicker tap (still under Reduce Motion, silent and still when disabled). A touch that turns into a scroll before that is not felt, and a finger that slides off lets the control up.

- **Pill button** (`HouseButton`): the one way forward. A full width capsule, 54 tall, 12 horizontal padding, `houseScreen` fill, `house` text in `headline`, one line. Disabled: 0.28 opacity and no touch.
- **Plain-text button** (`HouseTextButton`): the quiet way out above the pill. `houseScreen` text in medium `body`, centred, 44 tall, 16 horizontal padding. Disabled: 0.4 opacity.
- **Row** (`HouseRow`): a choice in a list. `houseRaised`, 16 radius, 54 tall, 16 horizontal padding, an optional 24 wide SF Symbol in semibold `body`, the title, a 24 point check circle at the end. Chosen: `houseScreen` fill, `house` text, the circle solid `accent` with a bold check; VoiceOver adds "selected".
- **Chip** (`HouseChip`): a shorter answer in a two column grid. `houseRaised`, 16 radius, 48 tall, 8 horizontal padding, medium `subheadline`, one line scaling to 70 percent. Chosen: as the row, with a bold `house` check before the title.
- **Field**: a text field (and the feedback editor) on `houseRaised`, 16 radius, 52 tall (96 to 150 for the editor), 16 horizontal padding, `houseScreen` text in `body`.
- **Card** (`HouseCard`): `houseRaised`, 20 radius, 16 padding, an optional drawing on top, a `headline` title and a `subheadline` text at 0.72.
- **Title block** (`HouseTitle`): `title2` semibold in `houseScreen` with, 8 under it, a `subheadline` detail at 0.68. Centred by default, leading when rows follow. Marked as a header for VoiceOver.
- **Header** (`HouseHeader`): Back, the small padlock (which swells to 1.22 for 240 milliseconds when light changes) and Skip on one line, the progress line under it. Back and Skip fade to 0 and leave the accessibility tree when the model forbids them.
- **Typed title** (`TypedTitle`): the welcome's two line tagline, one character every 48 milliseconds with an `accent` caret; its place is reserved so nothing moves. Under Reduce Motion the whole text is there at once.
- **Counting figure** (`CountingFigure`): counts from zero over 1.1 seconds after a 250 millisecond pause, with a numeric text transition and one light haptic as it lands; at once under Reduce Motion.
- **Practice** (`LockPractice`, 2026-12-31): the app pile at 176 points over one task on `house`, 60 points or taller, 16 radius, that the user checks off before Screen Time access is asked for. It uses Today's own swipe (`RowSwipe`), so what is learned here holds there; a `done` ring fills with the finger, then the check lands in the same colour, Peek jumps out and the pile opens. A fingertip shows the swipe up to three times and stops at the first touch. Behaviour borrowed from Open UI's recordings 1643 (a coachmark shows the drag), snippet 069 (the ring follows the finger) and 0463 (the value beside the ask).
- **Prompt preview**, **widget steps**, **notification badge**: drawn stand-ins in `houseRaised` with `houseScreen` shapes.
- **Rating sheet** (`OnboardingRatingSheet`): the house as a sheet, a 36 by 5 grabber at 0.3, the padlock at 64, one question, a pill and a text button.
- **Star window** (`PreRatingSheet`, design chosen by Ali from three, 2027-01-01): the same house as a sheet, as tall as what it holds (`PreRatingHost`), dark in both appearances. Peek at 104 points, in the clothes he wears elsewhere, over the question, five filled stars of 36 points on 52 point targets (`houseScreen` at 0.35, `visitor` once lit), one line in `visitor` that says what the stars mean, and Not now. Peek's face follows the stars: stern, hidden in the dark, hands on the edge, at the keyhole, out of the lock. No star is lit at the start. The stars rest for 0.9 seconds before the next step, and another tap in that time changes the answer. Peek stays in place through the later steps while only the words under him change; he leaves the feedback step to the keyboard.
- **Feedback window and Peek's gift** (`FeedbackPromptSheet`, `GiftPeek`, design chosen by Ali from three, 2027-01-01): the same sheet as the star window (`HouseSheetHost`). The question has a text field, Send, "It works well for me" and Not now; Peek stands over it at 72 points and leaves while the keyboard is up. For someone who was given Premium two steps come first: Peek's lock at 124 points with a gold bow on the shackle, which opens at a tap on it or on the button, then Peek out of the lock between twelve pieces of confetti, the end date in `visitor` and the signature in Snell Roundhand, the only text outside SF Pro. The bow takes the place of a hat, a beanie or a crown, and Peek has it on again once he is out. The main button here is `lock` red with `houseScreen` text (`HouseButton(red:)`). Under Reduce Motion the bow and the confetti only fade.

**Plain system look parts.**

- **Prominent and secondary buttons** (`Glass.swift`): `.glassProminent` and `.glass` on iOS 26, `.borderedProminent` and `.bordered` before, both with the button haptic.
- **Tab bar** (`ShellTabBar`, written anew on 2026-12-28, asked by Ali): one floating capsule of glass with Today, Blocks and Progress, 20 points from the sides, and the plus beside it as a circle of tinted glass. On iOS 26 it is Liquid Glass, before that `ultraThinMaterial` with a hairline edge and a soft shadow, solid under Reduce Transparency and with a stronger edge under Increase Contrast. The page fades out behind it; there is no divider. The highlight is neutral (`primary` at 0.1) and only the active tab's icon and name take `accent`, or `done` on Blocks once everything is open.
  - It answers on touch-down: the highlight goes to the pressed tab and lifts. A slide moves it with the finger, a selection tick at each tab; past the ends it gives softly; dragging 70 points off the bar cancels. On release it goes where the finger was heading (`TabSlide.carry`), at the finger's own speed.
  - It gets out of the way: 24 points of scrolling down takes the names away and shrinks the plus, 12 points back up, or the top of the page, brings them back (`BarScroll`). The page keeps the full bar's room, so nothing jumps.
- **Settings row** (`SettingsTitle`): a title with a `footnote` second line in `textSecondary`, 2 apart; `Label` icons from the app's set (`AppIcon`).
- **Tag** (`SettingsTag`): caption 2 semibold in the tint on a capsule of the tint at 0.12, 6 by 2 padding.
- **Switch** (`HapticSwitchStyle`): the system switch with a selection tick when it flips, set once at the root.
- **The header buttons** (`ShellChrome`): top right on every tab, Peek in the clothes the streak has earned opens the profile, which is a sheet, and "Get Premium" stands beside it on `accent` at 0.16 for people on the free plan, once the store has answered. Settings and the account live in the profile; what is looked at every day stays on the tabs.
- **The plus** (`AddBarButton`): a 58 point `accent` circle beside the tab bar on every tab, where a thumb reaches it. It offers a to-do or a daily and opens the form at the top of Today. On iPad it is in Today's header.
- **Today** (`TodayScreen`, chosen by Ali on 2026-12-28): one list for the to-dos and the dailies. The header is the date, which opens the other days, then Peek at 104 points beside what is left in 44 point bold and the first of the locked apps, and a 6 point line of flat `accent`. It shrinks and fades as the page scrolls. The ground is plain. The sections follow the lock: "Unlocks your apps" holds exactly the items the title counts, then "Also today", "Done" and "Not scheduled today".
- **Today's row**: one row for both kinds, 56 points or taller, in a card of 20 radius with dividers. The check, the title, and a daily's time or days with its streak; nothing else. A tap opens the form, which also holds delete and a daily's stats, and VoiceOver has every action on the row. Holding a to-do lifts it, and it takes the place of the to-dos it is dragged over inside its own section, with a tick at each. A swipe right checks it, a swipe left deletes it. The row stays under the finger, gives way softly past 108 points, and its icon grows with a selection tick at 72, where letting go acts. The release follows the finger (`RowSwipe`): a short flick counts, a flick back takes it back, and the row springs home at the finger's own speed. As the row is swiped right, a 3 point ring in the check's own colour fills with the finger. Until anything was ever checked off, the first locking row says how in `footnote` and slides 52 points to show it, three times at most (`FirstCheckTip`).
- **Tomorrow's card** (`TomorrowCard`): once the day's locks are open, Peek at 48 points asks what unlocks the apps tomorrow, over up to three rows of 44 points or taller, 12 radius on `control`, that are swiped right (Today's own swipe) or tapped. `lock` fills behind a row at up to 0.2 while it is pulled, and Peek ducks in once it is far enough. The answer is a card with Peek asleep, the sentence and Undo.
- **Blocks**: one card says it all: while the apps are held back it is cherry glass in dark (`peek` from 0.3 to 0.16 with an `accent` edge at 0.28, chosen by Ali because the full cherry was too loud) and `lock` in light and under Reduce Transparency; a plain card once they are open, during a pass, or while the lock is switched off, with the locked apps' own icons on it, Change, and the same line as on Today. Then the lock's switch, the emergency pass and six equal tiles: focus, sleep, schedules, Strict Mode, the calendar lock and the waiting room. The day's locking items are on Today, not here.
- **The calendar lock** (`CalendarLockPage`, asked by Ali, 2027-01-02): a grouped page of its own. The next events come first, each with its calendar's dot, its title, when it locks, and a padlock at the end: closed in `accent`, open in the third text rank once a tap has left the event out. The calendars come under them. While an event runs, the Blocks card holds as for an open task and says until when; leaving the running event out, its calendar or the switch goes through "Ending a lock early".
- **The setup's calendar step** (`CalendarStepScreen`, 2027-01-02): a drawn day of three rows (`HouseEventRow`, 64 points, 16 radius) instead of an icon: two events on `houseRaised` with an `accent` bar and "Locked", and the hours between them as an outline with "Open" in `done`. Once the calendar is connected, the same rows hold the user's own next events, three at most.
- **Ending a lock early** (`EarlyStop`, asked by Ali, 2026-12-30): the waiting room, with "End the lock" in place of the pass. The wait is 15, 30, 60, 120, then 300 seconds, counted per day. Strict Mode refuses with an alert. The sleep lock's two levels are rows with a circle, `purple` when chosen; during an all-night lock the card shows only until when it holds.
- **The app list** (`AppListScreen`): our own sheet for choosing apps. The chosen ones are in a list with a cross on each, the ones picked before are offered below it with one tap, and Apple's list opens inside the same sheet. Apple shows an app's name and icon only after it was picked in its own list once, so an app never picked can't be offered.
- **What closes with a pull** (`PullDownHost`, 2026-12-31): a screen the user opened and can leave with a cross is a page sheet with the grabber, so a pull down is its cross: the paywall, the weekly report, the scanner and the intro when it is replayed (a cross in Skip's place). It stays a sheet with the phone on its side. Full screen is for what must be finished or answered: the first run with its paywall, the paywall that has to be answered, the routine builder. A waiting room is a sheet that does not follow the finger.
- **Progress** (`StatsTabScreen`): cards to look at, not a settings list: screen time, two figures, Peek's clothes, the week and the streak freezes. The screen time card (chosen by Ali from four, 2026-12-28) has today's time, the last seven days as bars with today in `accent`, and today's three most used apps, each with a bar and its time. A locked app has a small lock and its bar in `accent`; the others are grey. The report extension draws it and alone may see the numbers; it reads the locked apps from the App Group (entitlement approved by Ali, 2026-12-29), and where it can't, all three bars are `accent`.
- **Screen time page** (`ScreenTimePage`): the report extension needs seconds to draw, and iOS tells the app nothing about it. A grey sketch of the page (`ScreenTimeSketch`, `mark` at 0.9, a slow pulse that stops by itself) stands behind each report, and the report paints the page's own colour, so it covers the sketch once it is there. The other period loads 1.5 seconds after the first and both stay open while the page is up, so a switch does not load again. The Progress card has a sketch of its own. The Progress tab is loaded 2 seconds after launch (not in Low Power Mode or before access is given) and is kept behind the other tabs, so its card is not drawn anew on every visit; what is shown is read again once it is five minutes old or from another day (`ReportFreshness`). The axis has whole steps (4 hours, not 4 hours 10).
- **What another process draws** (`keepsBackSwipeOverSystemView`, 2027-01-01): the screen time report and Apple's app list run outside the app and take every touch on them, so no gesture of the app's works there. A strip of 20 points along the leading edge stays the app's, for the system's back swipe. Its white at 0.005 cannot be seen; a clear view would let the touches through to the other process. A drag up or down on the strip ends there, so it cannot pull the app list's sheet down and lose the choices.
- **Where a confirmation opens** (2027-01-01): iOS 26 draws a `confirmationDialog` as a bubble that points at the view it is attached to, on the iPad every version does. So it is attached to the button that asks, never to the page or the card around it. The share sheet of "Export data" points at its row the same way (`ShareAnchor`).
- **Waiting for Apple's window** (`AccessWaitStatus`, chosen by Ali, 2026-12-29): iOS can need half a minute before it asks. No button that looks stuck and no made-up progress: the button gives way to what is happening, with a new line at 3 and at 12 seconds and another once the person is back from Apple's window. The drawing of the window glows line by line, its hourglass turns and the arrow nudges, and the three privacy points take turns. Reduce Motion keeps the words only.
- **Card surface** (`CardSurface`): every card on the tabs is `card` with a hairline edge (`primary` at 0.07) and a faint light from above in dark.
- **The unlock**: the celebration card waits for the row to land (0.4 seconds), then grows out of the header's padlock into the middle, the app's padlock opens on it with a light haptic and Peek jumps out; it goes back into the same padlock. Where that padlock is not on screen (another tab, a scrolled list) or cannot be found the card grows in place.
- **Peek** (`PeekLock.swift`): the padlock is a character. `LockMood` says what it shows: two eyes in the dark (locked), wide eyes and hands on the edge (started), the whole face at the keyhole (almost), out of the lock with its arms up (open), a bolt and a stern look (Strict Mode), asleep (the Sleep tab). It blinks every few seconds, and on Today, Blocks and Sleep it ducks and wobbles when it is touched; under Reduce Motion it keeps still and only changes its mood. It is one picture (`compositingGroup`): the Peek that waits behind the lock must not show through while a screen fades.
- **The streak's hold** (`StreakIntroHoldStep`): the ring is worked out from the moment the finger landed (`HoldRun`) at every frame the screen draws, so it fills evenly at any refresh rate; letting go drains it from where it is.
- **What Peek wears**: `LockWear` follows the best streak: a scarf from 7 days, a beanie from 30, a crown from 100. The celebration of those three streaks shows Peek with the new piece instead of the badge.
- **The Christmas hat** (asked by Ali, 2026-12-31): whoever opens the app on a January day, in their own time zone, earns the milestone `january_hat` for good, and so does a routine kept in January, which is how iCloud brings the hat to another device. Peek wears it instead of the streak's clothes until the end of January, in the app, the widget and the block screen; after that one row on the Milestones page chooses between the hat and the streak outfit. The hat is a darker red (#A50F2A) than Peek, with a cream trim and a sand edge (#D9B79A), so that it stands apart from the padlock in both appearances. Its moment is the milestone sheet, once, only while nothing is locked or open and never on the day of the first run. A beanie, a crown and the hat stand out above Peek's frame: where a list row or a fixed frame holds Peek, `withHeadroom()` keeps the room for them.
- **The app pile** (`AppPile`, chosen by Ali, 2026-12-28): on the welcome screen Peek's padlock sits on a heap of grey, locked apps (invented, never a real app's icon); on the paywall it opens by itself after 0.9 seconds and the apps take their colours and fly up around Peek, 0.025 seconds apart, on a spring with a little bounce (`Motion.fly`, chosen by Ali from three motions). It is the one place where the palette's other colours meet on the house ground. The question screens stay plain. The plan page, the block screen page and the reminder's banner draw Peek alone.
- **Peek outside the app** (`PeekArt.swift`, compiled into the widget and the block screen too): the Home Screen widget draws the same figure (a plain symbol when the system tints the widget). The block screen draws a still picture in the theme's accent for locking items; a focus session and a schedule keep their own symbols. Fixed colours live in `PeekColors`, since those targets do not have the palette.
- **The block screen's buttons**: the main one, in the theme's accent, opens the app; "Close app" sits under it in the system's quiet style. A label says what the tap does on that iPhone (`ShieldOffer`): before iOS 26.5 only a notification can open the app, and without the permission "Close app" stands alone.
- **Streak-saved toast** and **unlock celebration**: `glassSurface` cards (12 and 24 radius) with a 0.3 and 0.4 stroke of their colour, leaving after four seconds, at a tap or pulled down (the toast); nothing to touch (the celebration).

**Haptics** (`Haptics.swift`): a light impact on tabs, rows, paging and sharing; a selection tick on switches, slider steps and the bar's slide; success when the sleep lock turns on and on a milestone; an error buzz when a purchase or restore fails; the solid 0.8 press on every house control; a selection tick when a pulled row reaches the point where letting go acts.

### Named Rules

**The One Button Rule.** A house screen has exactly one pill at its foot and at most one plain-text line above it. Nothing else on the screen is filled.

**The Plain State Rule.** Every animation that moves something is `Motion.adjusted(_, reduceMotion:)`. With Reduce Motion on, the change happens and nothing moves: the tagline is there whole, the figure shows its value, the practice task shows no fingertip and jumps to its end. Outside the first run's steps, what appears fades in over 0.2 seconds instead of sliding (`orFade` for a layer, `orFadeIn` for something inside a list, Ali, 2026-12-28), and the check fades without its overshoot. What a finger drags still follows the finger. Haptics still fire.

## Do's and Don'ts

### Do:

- **Do** take every colour from `Palette` by token name; the house names `house`, `houseRaised`, `houseScreen`, `accent`, `done` and `alert`, and holds no literal.
- **Do** give a house screen one `HouseButton` (54 tall, `houseScreen` on `house`) and at most one `HouseTextButton` (44 tall) above it.
- **Do** run every animation through `Motion.adjusted` with the environment's Reduce Motion value, and keep the haptic on the state change.
- **Do** keep the first run dark in both appearances and show its cover in the dark style.
- **Do** use `done` only for open or unlocked in the house, and `accent` for what the user's hand touches.
- **Do** draw every glyph with `AppIcon.image` (Phosphor Icons, duotone for outline icons, solid for filled; SF Symbols only for chevrons, crosses and checks; a new icon goes into `scripts/icons/map.json`) and the system text styles for every line; cap Dynamic Type at `xxxLarge` in the house and on the bar.
- **Do** use the platform's controls on the tabs and covers: `Form`, `NavigationStack`, the bordered or glass button styles, the system switch with `HapticSwitchStyle`.
- **Do** keep text at AA on both the light page and a light card with `accentText` where the accent is small text.

### Don't:

- **Don't** draw the first run in Light Mode or put a light-palette value on the house ground.
- **Don't** add a gradient to the tabs or covers; the locked card's glass, a card's faint light and the page's fade behind the tab bar are the only ones.
- **Don't** cast a shadow in either look; depth is `houseRaised` on `house`, or the platform's material and glass.
- **Don't** animate a house moment without the Reduce Motion gate, and don't drop a haptic under Reduce Motion.
- **Don't** use a second filled control on a house screen, or a filled control that is not the `houseScreen` pill.
- **Don't** type the app's name into a string; it arrives as `appName` or `AppBrand.displayName`.
