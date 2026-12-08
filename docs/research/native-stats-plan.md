# Native stats: plan (P3-03)

P3-03 moves the app's stats to native: the calendar strip of the Tasks tab, the monthly heatmap and the item stats sheet that the Dailies and Habits rows open, and the rules of the weekly stats card that Settings shows. The React components are the spec:

- [`CalendarStrip.tsx`](../../src/components/CalendarStrip.tsx), fed by `computeCompletedDates` in [`storeLogic.ts`](../../src/lib/storeLogic.ts) and the to-do dates in `TasksView.tsx`;
- [`MonthlyCalendarHeatmap.tsx`](../../src/components/MonthlyCalendarHeatmap.tsx) and [`ItemStatsModal.tsx`](../../src/components/ItemStatsModal.tsx), fed by `computeItemMonthlyStats` in [`monthlyStats.ts`](../../src/lib/monthlyStats.ts);
- `WeeklyStatsCard` in [`SettingsView.tsx`](../../src/components/SettingsView.tsx), fed by `computeWeeklyStats` and `computeLast7Days` in `storeLogic.ts`.

Where this plan and the React code differ, the React code wins unless this plan names the change. The pattern is the one of P3-01 ([native-tasks-plan.md](native-tasks-plan.md)) and P3-02 ([native-dailies-habits-plan.md](native-dailies-habits-plan.md), #93): the pure rules are ported into `TaskLockKit` and held with XCTest to a fixture the TypeScript writes; the SwiftUI views live in the kit too, so they need no project file entry (ADR 0001 decision 5: the kit imports SwiftUI and Observation, never Capacitor or a Screen Time framework).

P3-03 is delivered in two phases in one PR (#95):

- **Phase A:** this plan, `StatsRules` with `src/lib/__fixtures__/stats.json`, and the views and their model in the kit, with their strings in the catalog.
- **Phase B** (after #93, P3-02, merged into `swiftui-migration`): the native tabs show them (section 6). Neither phase needed a project file or storyboard edit.

Nothing here changes what is stored. Every view reads `tl_tasks`, `tl_dailies` and `tl_habits` and writes nothing.

## 1. The calendar strip

Shown by the Tasks tab only, under the header (the Dailies and Habits tabs have no strip). Since P3-01b the native Tasks tab has its own copy (`CalendarStrip`, private in `ios/App/App/TasksScreen.swift`); P3-03 moves it into the kit as a public view (`StatsCalendarStrip`), which the Tasks screen uses from phase B on.

- **Days:** the week before and the two weeks after the store's `today` (22 days, `-7…+14`), never the clock's, so the strip agrees with the rest of the app right after midnight.
- **Month line:** the selected day's month, long ("December"), with the year when the selected day's year is not today's ("January 2027"). Uppercase, dim.
- **Back to today** (`back.to.today`): a small accent capsule at the right of the month line, shown only while a day other than today is selected; it selects today.
- **A day cell:** the weekday, short (`weekdayLabels('short')`: "Mon"), the day of the month, and a dot.
  - The dot: green when the day is **done** (it has to-dos and all of them are done: `computeCompletedDates`), otherwise a dim dot when it **has to-dos** (brighter on the selected cell), otherwise none. Done wins over has to-dos.
  - Selected: accent fill, slightly larger, white text. Today (not selected): a faint fill and ring, the number in the accent colour. A future day: a dimmer number.
  - Tapping a cell selects it. The accessibility label is the full date (`weekday long, month long, day`), today's marked as the current date; the native one says "Today, …" and gives the day's "N / M tasks complete" as its value (P3-01b, kept).
- **Scrolling:** the selected day is centred, at once on the first layout (an animated first centring makes the strip slide on open) and animated after. The cells at the edges fade.

Pure rules (`StatsRules`): `stripCell(date:selected:today:completed:withTasks:)` (selected, today, future, the dot) and `TaskRules.completedDates` (P3-01b1, already ported). The days and the month line are `TasksFormat.stripDays` and `TasksFormat.monthLabel` (P3-01b).

## 2. The monthly heatmap

Shown inside the item stats sheet only.

- **Header row:** the seven narrow weekday letters (`weekdayLabels('narrow')`: "S M T W T F S"), Sunday first in every locale, as the web layer has it.
- **Grid:** seven columns; the month's first day sits under its weekday, the cells before it are blank. A month that cannot be read has no cells.
- **A day cell**, square with small rounded corners:
  - **done:** solid accent;
  - **frozen** (a streak freeze stood in for it) and not done: accent at 40 % with an accent border and a "❄" in the middle;
  - **otherwise:** a faint fill. A day the item is not due looks the same as a missed one.
- The web cells are buttons whose tap does nothing in the sheet (`onDayClick` is not passed) and whose tooltip is the date. Native cells are not buttons; each one is an accessibility element whose label is the full date and whose value says done, streak saved (frozen) or nothing (section 5).

Pure rules: `StatsRules.heatmap(_:)`: the leading blanks (the weekday of the 1st, 0 for Sunday) and, per day, its state (`done`, `frozen`, `none`).

## 3. The item stats sheet

Opened by a row's stats button on the Dailies tab (`view.stats.for`) and on the Habits tab. To-dos have no item stats; the Tasks header's "View your stats" opens the weekly card (section 4).

- **Header:** the item's emoji ("🎯" when it has none), its title (one line, truncated), "Detailed Statistics" (`detailed.statistics`) under it, and a close button (`close.statistics`).
- **Month navigation:** a previous button, the month ("July 2026": long month and year), a next button.
  - It opens on today's month.
  - **Next** (`next.month`) is disabled on today's month: it never goes past it.
  - **Previous**, Premium: one month back, with no lower limit. Its label is `previous.month`.
  - **Previous**, free: stays on the month and shows the upsell. Its label is `previous.month.premium`.
- **The upsell** (P1-12: it informs and never blocks; this month's stats stay usable below it), shown after a free user taps previous, and hidden again when the user is Premium:
  - "Past months are part of Premium" (`past.months.are.part.of.premium`);
  - "This month's stats are always free. Premium lets you browse every month." (`this.month.s.stats.are.always.free`);
  - "See Premium" (`see.premium`) opens the paywall with `source: 'stats'`, `trigger: 'user'`, `itemType: 'daily' | 'habit'`; the sheet stays open under it;
  - a close button (`dismiss.premium.note`) hides it.
- **The heatmap** of the shown month (section 2).
- **Three tiles:**
  - **Completion** (`completion`): the month's completion as a percentage (`formatPercent`, so "%40" in Turkish), and "{totalCompleted} of {totalDue} days" (`of.days`) under it;
  - **Best Streak** (`best.streak`): the longest run in the month, "In this month" (`in.this.month`) under it;
  - **Best Weekday** (`best.weekday`): the long weekday name (`weekdayLabels('long')`).
- The item is the one the row showed when the sheet opened; `today` is read live, so a sheet left open over midnight lets next reach the new month.

### The month's numbers (`computeItemMonthlyStats`)

Ported as `StatsRules.itemMonth(targetDays:completed:frozen:month:)`, with `Daily` and `Habit` overloads.

- **Which days are due.** A daily and a habit both carry `targetDays`, and the web code checks `'targetDays' in item`. Every stored habit has the field (the Swift `Habit` requires it), so both kinds are due on their `targetDays`. The "habit: due every day" branch is never reached and is not ported.
- **For each day of the month, oldest first:**
  - **due and done:** it counts as due and as done, the weekday counts both, and the run grows;
  - **due and frozen, not done:** it counts as due only, and the run is kept but does not grow;
  - **due, neither done nor frozen:** it counts as due only, and the run ends;
  - **not due and done:** it counts as done but not as due, the weekday counts both, and the run grows;
  - **not due, not done:** nothing changes.
- **The results:**
  - `bestStreak` is the longest run;
  - `completionRate` is done / due, or 0 with nothing due;
  - `bestWeekday` is the first weekday from Sunday with the highest done / counted rate (0 for a weekday never counted), so a month with nothing done gives Sunday.
- **Kept as the web has them:**
  - A day done when it was not due counts as done but not as due, so the completion can pass 100 % (a daily done on an off day). Changing this changes the numbers users see; it is listed under "findings not fixed".
  - The run is per month: it starts at zero on the 1st.
- **The percentage:** `formatPercent(rate × 100)` rounds half away from zero to a whole percent. `StatsRules.percent(_:)` computes it from the two counts in integers (`(200 × done + due) / (2 × due)`), never through a `Double`, so 1 of 8 days is 13 % on both sides. `NumberFormatter`'s default rounding is half to even and would say 12 %.
- **The month key:** `"YYYY-MM"`. Previous and next are calendar months (`StatsRules.shiftMonth`). Days come from the day numbers of P3-02's `ItemRules` (days since 1970-01-01 of the local `YYYY-MM-DD` key), never from a `Date` in a time zone, so a daylight saving change cannot drop or repeat a day. The fixture is generated in `America/New_York` and covers March and November 2026 (both changes), February 2028 (leap) and the turn of the year. A month the web layer cannot read (`2026-13`, `2026-00`, text) has no days; native agrees.

Navigation is a pure reducer, `StatsRules.navigate(_:_:)`, over `{ month, showUpsell }` with `previous(isPremium:)`, `next(today:)` and `dismissUpsell`, held to the fixture as well.

## 4. The weekly stats card

The Settings tab's card, and where the Tasks header's "View your stats" leads. Settings stayed web until P3-06 (#102), so phase B keeps sending that tap to the Settings tab (`TasksShell.openStats`, unchanged). The kit gets the card's rules and view now, for P3-06.

- **The days:** the last seven calendar days ending today, oldest first (`computeLast7Days`). For each day it counts the to-dos done on that day, the dailies and the habits whose `completedDates` hold it, and their total.
- **Bars:** one per day. The tallest is the highest total (at least 1). A day with 0 gets a 3 pt stub; any other day gets at least 8 % of the height.
  - Today's bar has the accent-to-amber gradient, the other days are accent at 45 %, and zero days are faint.
  - The count sits above a bar when it is above 0 (accent for today).
  - The narrow weekday letter sits under each bar.
  - The chart's accessibility label is "Completions per day this week: 1, 0, 2, …" (`completions.per.day.this.week`).
- **Tiles:**
  - the total, "Done this week" (`done.this.week`);
  - the best streak, "Best streak" (`best.streak.2`): the highest current streak over every daily and habit (`computeDailyStreak` and `computeHabitStreak`, P3-02's `ItemRules.dailyStreak` and `habitStreak`), 0 with none;
  - the active days as "N/7", "Active days" (`active.days`): the days with at least one completion.

Ported as `StatsRules.weekly(tasks:dailies:habits:today:)` and `StatsRules.barHeight(total:max:)`. `ItemRules.swift` is copied byte for byte from #93's branch; whichever of #93 and #95 merges second adds the identical file.

## 5. Free and Premium, telemetry, copy

- **Free:** the strip, the weekly card, and the current month of every item's stats, with its heatmap and tiles.
- **Premium:** browsing past months of an item's stats (`paywall.feature.stats`, "Full stats history", on the paywall). D4 (the per-day breakdown of the weekly report is Premium) is the weekly report's (P2-06), not this card's: the card shows the per-day bars to everyone, as the web layer does.
- **Telemetry:** these screens send no event of their own. The upsell's "See Premium" opens the paywall, whose `paywall_viewed` carries `source: stats`, `trigger: user` and `item_type: daily | habit`, exactly as from the web layer (P2-05b's `PaywallModel.Request(source: "stats", trigger: "user", itemType: …)`). The paywall throttle counts the view (a `user` trigger is never held back). No title, emoji or date is ever sent.
- **Copy:** every string is the web layer's, verbatim, under a `stats.*` catalog key in `scripts/native-strings/stats.json` with `{ "web": "<key>" }`, so tr, de, es and fr are the web layer's translations. The heatmap's accessibility values are "Done", the one new line (in the tone of `docs/i18n/glossary.md`), and "Streak saved" (`streak.saved`) for a frozen day, the glossary's word for what a freeze does. The weekday and month names come from the locale (`TasksText.locale`'s rule: the language the app is shown in).

## 6. Phase B: the wiring (as built)

#93 merged first, and `swiftui-migration` was merged into this branch. `ItemRules.swift` was the identical file and merged as one. No project file or storyboard edit was needed: every new Swift file is in the kit.

1. **Tasks:** `TasksScreen.swift` drops its private `CalendarStrip` for the kit's `StatsCalendarStrip`.
   - It takes the model's today, selected day, done days and days with to-dos, and each day's done and total to-dos for VoiceOver.
   - The layout and labels are the same.
   - "Back to today" moves from `tasks.calendar.back_to_today` to `stats.calendar.back_to_today`; the old key leaves the catalog.
2. **Dailies and Habits:** `DailiesModel.openStats` and `HabitsModel.openStats` set the tab's `stats`, an `ItemStatsModel` over the item as the row shows it. `DailiesScreen` and `HabitsScreen` present it as a SwiftUI `.sheet(item:)` with `ItemStatsSheet`; closing the sheet or swiping it down clears it.
   - **Today:** each tab's clock passes its new day to the open sheet.
   - **"See Premium":** calls the new `ItemsPaywall.presentStatsPaywall(itemType:…)`. The App target's `ShellPaywall` presents the P2-05b cover with `{ source: 'stats', trigger: 'user', itemType }` from the topmost presented controller, so the cover sits over the sheet.
     - It goes through the session's shared `TasksPaywallThrottle`: a `user` trigger is never held back, the view is counted, and a dismissal starts the repeat window, as `usePaywall` does.
     - When the cover closes, Premium is read again, so a purchase opens the past months at once.
   - **The paywall open event:** the `Shell` plugin's `paywall` open event now carries `itemType`, and the web mirror (`nativePaywallAfter`) keeps it. The dismiss-reason answer for a stats paywall therefore still has its `item_type`, as from the web's own sheet.
   - `HabitsModel` now takes the paywall, the shared throttle and `isPremium`. `ItemsShell`, which only carried the relay, is removed.
3. **The web relay:**
   - `parseRelayRequest` no longer reads `kind: 'stats'`, so a request from an older native build is answered as closed. `relayIsSheet` is the scanner only.
   - `App.tsx` no longer renders `ItemStatsModal` for the relay.
   - `ItemStatsModal` stayed for the browser build's `DailiesView` and `HabitsView` until P3-08 removed the web layer.
4. **Strings:** the catalog was regenerated after the merge (`node scripts/sync-native-strings.mjs`), and `nativeStrings.test.ts` also reads `StatsScreens.swift`.

The weekly card stayed web until P3-06 (#102) built Settings natively over `StatsWeeklyCard`. The Tasks header's "View your stats" still opens the Settings tab.

## 7. Device checks

- The Tasks strip: centred on today at launch without sliding; a tap on another day; "Back to today"; dots for done days and days with to-dos; across midnight.
- A daily's stats and a habit's stats from their rows:
  - free: previous shows the upsell, "See Premium" opens the paywall over the sheet, and closing it returns to the sheet;
  - Premium: back several months and forward to today's month, where next is disabled;
  - the heatmap's frozen days (❄) and done days;
  - the tiles in Turkish (percent sign first) and German.
- VoiceOver on the heatmap and the tiles.
- In `America/New_York` (or any zone with daylight saving), a daily's March and November stats show every day once.

## 8. Findings not fixed

- The completion can pass 100 % when a daily is done on a day it is not due (section 3). Fixing it means counting such a day as due, or not counting it as done; both change numbers users have seen, so it needs Ali's call.
- The best weekday falls back to Sunday for a month with nothing done. The tile then names a weekday that was not good at all; the web layer shows the same.
