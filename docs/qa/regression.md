# Regression QA checklist

One pass over everything the `swiftui-migration` branch changed since it left
`main`, ordered by what a user does, not by pull request. Run it on a device
before the next App Store release.

**Status:** aligned with #105 (the removal of Capacitor and React) merged.
The web view, its reload and its store writes are gone, so the rows whose
subject was the web layer are removed with it; the two behaviours that were
web-only — the App Store review prompt and the paywall's dismiss-reason
question — have native ports (#105's fix round) and rows of their own, with
the rules they inherit from the web originals (`reviewPrompt.ts`,
`dismissReason.ts` at the merge base). #107 (the follow-ups of the final
migration audit) made the file true to the merged code, mapped all fourteen
ended e2e specs, and added its own rows, which cite it. #110 (P3-10) added
the light theme and the Appearance setting, and its rows (section 5, the
widget, section 8) replace the dark-only row. #111 (P2-07b, the introduction of the renamed public brand) added the seven rows of "The name" in section 5. #113 (P3-10b) made
the launch screen follow the system's mode and the widget follow the app's
Appearance setting, replacing the two #110 rows that said otherwise, and
added the Turkish camera prompt to "The name".

**This pass:** build number ______ · device ______ · iOS version ______ ·
date ______

## How to read a row

- Every row is one checkbox: do the action on a device, compare against the
  expected result, and tick the row only when you saw that result. A row is
  not done because the code was reviewed or CI is green.
- The number in brackets at the end of a row is the merged pull request whose
  body lists the check. When two bodies list the same check, both are cited.
- Sections are ordered the way a tester meets the app: first run, items,
  blocking, reminders and backup, settings, purchases, telemetry, upgrades.
  Rows inside a section are ordered the way a tester reaches them.
- A check no pull request body lists is in the last section,
  "Not from any pull request body", so it is visible as added here.
- "Known gaps" collects what the bodies left unfixed, written as what a tester
  would observe, and where the automated coverage that ended with the web
  build now lives in this checklist.
- **When a row fails,** and its mismatch is not on the Known gaps list, it is
  a bug to file — not a row to reinterpret.

Prerequisites: a sandbox Apple Account for section 6, a second device for the
restore and Ask-to-Buy rows, a backup file exported by the old build and one
by this build, and an App Store Connect role for the App Review row's checks.

Also:

- **A TestFlight build of this commit, after `ios-testflight.yml` is fixed**
  (the last row of section 8). In a debug build PostHog is off by design, and
  a debug build from Xcode carries the empty key entries as committed, so
  nothing sends at all and purchases are off.
- **A second device left on the App Store 1.0 build** (and, if one is at hand, one on a TestFlight 1.1 web build) until section 8 is
  done: the upgrade rows need the old build installed.
- **The build submitted must be the one that was tested.** `MARKETING_VERSION`
  is `1.1` on the four shipping targets (Ali, 2026-12-10): the store has 1.0,
  and 1.1 was only ever on TestFlight, so App Store Connect still takes 1.1
  builds. The build number comes from the TestFlight workflow's input and must
  be higher than the 1.1 builds already uploaded (the first native one is 3).

## 1. First run

- [ ] **Install fresh, with no backup in the app's Documents.** The onboarding appears on first launch. (#102, #105)
- [ ] **Install fresh on a device whose Documents hold an automatic backup** (installed over the old version with data kept, then deleted and installed again). The backup question appears first; answering OK restores the backup and then runs the onboarding; Cancel acts as "Not now". (#102)
- [ ] **A restore that fails** at the backup question shows the failure note, then the onboarding. (#102)
- [ ] **The onboarding, whole.** All eight steps play; Back goes back; Skip works. (#80)
- [ ] **Screen Time permission in the onboarding:** Allow grants; Deny shows the denied state; Deny followed by Try again re-asks. (#80)
- [ ] **The app picker:** Done saves the selection; Cancel and a swipe down discard it. (#80, #98)
- [ ] **After the first selection**, blocking turns on by itself: the Blocker tab's switch is on. (#80)
- [ ] **Screen Time that never answers:** ask with the network cut (Network Link Conditioner, 100% loss) and wait: within a minute the screen says so and offers Try again and going on without blocking. An answer that comes later is still taken.
- [ ] **Access given outside the app:** refuse, open iOS Settings, allow Screen Time for Steadlock there if iOS offers it, come back: the refusal text is gone and Continue shows.
- [ ] **The lock check with nothing to lock yet:** pick a routine that starts later today: the screen says it is checking, never asks to try a blocked app, and goes on to the sleep lock.
- [ ] **The end without access:** refuse Screen Time and finish: the last screen says setup is not finished and points to the Blocks tab.
- [ ] **The first item, typed path.** Typing your own first item lands on it when the onboarding closes. (#80, #96)
- [ ] **The first item, suggestion path.** Accepting the suggested first item works the same way, and the telemetry tells typed from suggested. (#80, #96)
- [ ] **Try Now:** the one-off lock starts from the onboarding, the countdown runs on it, End lock early releases the apps, and a lock left alone ends by itself at its time. (#80, #98)
- [ ] **The onboarding closes** on the Tasks or Dailies tab; when no first item was made, it closes onto the routine builder. (#80)
- [ ] **The routine builder after a first run without a first item,** including its "due at the next foreground" path when another cover refused it the first time. (#96, #105)
- [ ] **Nothing interrupts the onboarding:** no first-unlock offer and no review prompt appear over it. (#80)
- [ ] **Replay the intro from Settings.** It runs to the end of setup, creates nothing, and sets no flags; a user who is already onboarded sees none of the onboarding unprompted. (#80, #102, #105)
- [ ] **Replay the intro from Settings while another sheet is mid-presentation or mid-dismissal:** the native onboarding appears or nothing happens — the screen is never left empty and no cover stays stuck. (#81, #105)
- [ ] **Screen Time denied, not determined, or approved with no app chosen, at the first run:** choose "Set up later" at the access step (or have access denied), then type a first item. It is still created and lands on the Tasks tab; no "Try a lock now" step is offered, since nothing can be locked; nothing is shielded and `first_shield_applied` is not sent; `onboarding_completed` carries `try_now` = `unavailable` and `screen_time` as it was. (#107)
- [ ] **Declining Try Now starts nothing:** "Not now" on the Try Now step ends the intro with no lock and no timer; no focus session is started, and `onboarding_completed` carries `try_now` = `declined`. (#107)
- [ ] **Try Now refused by the system:** when the system refuses the lock, the error line shows, "Try a lock now" stays, no timer runs, and `focus_ended` arrives with `start_failed`. (#107)
- [ ] **The routine builder's free limit:** as a free user, pick a second locking routine: it gets the tag "Locking needs Premium"; "Add" adds one locking routine and the rest unlocked, and no paywall opens. Unpick the first locking routine, and the lock moves to the other. (#107)
- [ ] **Onboarding in Turkish, German, Spanish and French** (device language set per run): no English text; long strings do not truncate (German and French titles especially); "Step N of M" and "Lock for 30 min" read right; the Screen Time denied message appears after a denial. (#86)
- [ ] **The first unlock.** Complete the last locking item of the day with blocking set up: the "Apps Unlocked!" celebration appears once, and about 3.4 seconds later the paywall opens (source first_unlock). Un-checking during the celebration cancels it. (#96, #103)
- [ ] **The first unlock within an hour of the onboarding's offer:** close the paywall in the onboarding, finish the run and complete the locking to-do at once: the celebration comes, no paywall does. An unlock more than an hour later brings the first-unlock offer. A free limit or the Settings row still opens the paywall during that hour.
- [ ] **The first unlock from a widget tap, with the app killed:** with the only open locking item, tap "Mark done" on the lock-screen widget. At the launch that drains the tap the first-unlock offer still comes (source `first_unlock`), and its flag is set once. (#96, #107)
- [ ] **The first unlock from a widget tap, with the app running:** with the only open locking item and the app in the background (not killed), tap "Mark done" on the widget and return to the app: the celebration and, about 3.4 seconds later, the first-unlock paywall (source `first_unlock`) come once, and its flag is set once. (#96)
- [ ] **The first unlock while the app is in the background** (a lock that ends or a widget tap with another app open): no offer is used up; it opens a few seconds after the app is on screen, if everything is still done.
- [ ] **The first-unlock offer happens once per install:** never a second time; never on installs that already saw the old end-of-setup paywall; never for subscribers. (#96)
- [ ] **An upgrade over an install with onboarding done** and its flags set: no intro, no routine builder, no first-unlock offer while the offer's flag is set. (#100)
- [ ] **A refused first-unlock cover** (the offer firing within 3.4 seconds of the unlock while another presentation is under way, for instance completing the last locking item and opening the Settings paywall at once): no first-unlock paywall, the flag stays unset, and the offer comes at the next unlock. (#100)
- [ ] **Dismissing a proactive paywall** (the first-unlock offer's, the day-7 report's): no dismiss-reason question follows it, and the close does not use up the install's one question — a later paywall the user opened themselves can still ask it. (#94, #96, #105)
- [ ] **The day-7 report, timing.** With the device clock moved forward across days 6 to 14: the report appears once, on the seventh day after the install date, not on the sixth; not again after a relaunch or later in that window; if day 7 is skipped, it appears at the first open on days 8 to 13; nothing on day 14. (#94)
- [ ] **The day-7 report keeps its offer for a free user:** leave it open for ten seconds after a cold launch; the offer note, the button and the locked chart stay.
- [ ] **The day-7 report, exclusions:** it does not appear after a restore that makes the user Premium, not while the intro is replaying, and not while the dismiss-reason sheet is up. (#94)
### The first run in Opal's structure (P3-22)

The rows above from #80, #96, #107, #127 and #152 that name the old screens (Try Now, Set up later, the step count, the end-of-run paywall) describe the flow before P3-22. These are the ones of the rebuilt first run.

- [ ] **The welcome:** a fresh install shows the dark first run. The orange padlock sits shut in the beam; "Finish first. Scroll later." types itself out and the keyhole lights when it is done; the line under it fades in. **Get started** goes on; **Skip** jumps to the paywall; "Already subscribed? Restore purchases" restores. With Reduce Motion on the title is there at once. (#160)
- [ ] **The goal:** eight rows; several can be chosen; a chosen row turns to the light with an orange check; Continue stays disabled until one is chosen. Back returns to the welcome. (#160)
- [ ] **The questions:** four answers as chips for the tasks left unfinished; the slider from 1 to 10 hours ticks at each half hour and its figure rolls; the occupation is optional; Continue stays disabled until the first question is answered; "I'm not sure" leaves and no time-won-back screen follows (Back from there returns to the questions). (#160)
- [ ] **Time won back:** the figure counts up from 0 with one light tap; the line under it counts in the goal's own unit (workouts, study sessions, nights of sleep, hours); the small print names the minutes a day; with Reduce Motion the figure is there at once. (#160)
- [ ] **Where did you hear about us:** answering and leaving sets `acquisition_channel` once in PostHog and `tl_acquisition_channel` once in RevenueCat, on a first run only. (#160)
- [ ] **Screen Time:** Allow access shows Apple's prompt; a grant moves on by itself; a refusal shows why, with Try again and Continue. On a Mac: the notice and Continue. (#160)
- [ ] **Premium right after Screen Time access,** once, closable; a subscriber, a store that has not answered yet, or someone who just refused Screen Time access sees none. On a Mac, and where access is out of reach, it still comes. (#160, #152)
- [ ] **Try it once, before Screen Time access is asked for (P3-56):** a task named after the goal sits under the pile of grey apps. Until it is touched a fingertip shows the swipe, three times at most, and never checks it. Swiped right, the ring fills with the finger, 72 points tick, letting go checks it off, Peek jumps out and the apps take their colours. A short drag, a flick back and a scroll that starts on the row leave it open; a tap does the same as the swipe, and doing it again locks it again. Continue never waits for it. With Reduce Motion there is no fingertip and the end is there at once. VoiceOver reads the task as a button with "Locked" or "Open" and says when the apps open.
- [ ] **The first locking task:** the suggestions follow the goal (and come with one you have been putting off); Choose apps opens Apple's picker; Done keeps the selection and the row shows the count; Cancel and a swipe down discard; Lock until it's done saves the task, blocking turns on, and its apps lock. (#160)
- [ ] **Access still missing on the first task:** Allow access (or Try again, with the reason); "Add it anyway" appears once a title is typed; "Not now" ends the run without a task, onto the routine builder. (#160)
- [ ] **Try it:** "Try opening a blocked app now." Leave the app, open a blocked app (the shield shows), come back: "Still locked? That's Steadlock." with Continue and a success tap. Without leaving, "I tried it" goes on too. When the lock is not up the screen is passed over. (#160)
- [ ] **The rating ask:** after the lock was seen: "Are you enjoying Steadlock so far?" Yes, then "Rate on the App Store" hands iOS the request (`review_prompt_requested` with trigger `first_lock`); Not really opens a note to support in the mail app (`onboarding_rating_answered` with `not_really`); Not now, or a swipe down, is `not_now`. Once per first run; not when the lock was not up; not asked again on the same version. (#160)
- [ ] **The rating ask's second step:** after Yes, `onboarding_rating_outcome` arrives once: `rated` after "Rate on the App Store", `not_now` after "Not now", `closed` after a swipe down. After Not really or Not now on the first question it does not arrive.
- [ ] **Reminders, then the widget:** Turn on reminders asks iOS; Not now goes on. The widget's three steps and Done end the run: `onboarding_completed`, then the landing tab, or the routine builder with no first task. (#160)
- [ ] **An interrupted first run:** kill the app on any screen before the end and relaunch: it returns to that screen with its answers, and that step view carries `resumed: true`. Saved at the paywall, it goes on from the first task (after Skip, from how locking works) with no paywall; saved at the lock check, from the sleep lock; the last screen still names the saved task. After the run ends `tl_onboarding_progress` is gone; "Reset app data" removes it too. (#160)
- [ ] **Replay the intro from Settings:** the questions, how locking works, Screen Time, the apps; no paywall, no lock check, no reminders, no widget; it ends after the apps with no event, no milestone and no flag, and saves nothing. (#160)
- [ ] **Dark in both appearances:** with Appearance set to Light the first run is still dark, and so are the paywall and the app picker shown from it; once it closes the app is in the chosen appearance. (#160)
- [ ] **Light and Dark at the largest type size,** in en, tr, de, es and fr, on every screen of the run and the rating sheet: nothing truncates; the long German and French rows wrap. (#160)
- [ ] **VoiceOver:** every row, button and field reads; the typed title reads whole; the figure reads its value; the padlock is silent. (#160)
- [ ] **Nothing else interrupts the run:** no first-unlock offer, no streak introduction, no dismiss-reason question over it; the system's back swipe does not dismiss it. (#160)
- [ ] **The day-7 offer.** The report's button opens the paywall over the report; closing the paywall returns to the report; `paywall_viewed` arrives with source `weekly_report` and trigger `proactive`; a trial started from there shows the report as Premium behind the cover. (#94, #90)

## 2. Items: tasks, dailies, habits, stats, the weekly report

### Tasks

- [ ] **Add a to-do** from the form. It appears in the list and in the header count. (#91)
- [ ] **Edit in place:** the editor replaces the row, the keyboard comes up, Return saves; the separate pencil control opens the same editor. (#91)
- [ ] **Check off and uncheck** a to-do; the ring and the counts follow. (#91)
- [ ] **Undo:** the delete's undo banner slides up and puts the item back. (#91, #103)
- [ ] **Undo for both kinds:** delete a to-do, then a daily within five seconds, and the other way round. Both banners stand one above the other, each Undo brings back its own item, and pulling one down leaves the other. With VoiceOver on, the deletion and its Undo are spoken, and the banner stays about 20 seconds.
- [ ] **Delete:** a plain swipe-left delete works; deleting an open locking to-do asks first. (#91)
- [ ] **Strict Mode refusing:** with Strict Mode on and a locking item pending, deleting and unmarking are refused, and the dimmed control says why. (#91)
- [ ] **Overdue to-dos:** one moves to today; "move all" moves the rest. (#91)
- [ ] **Drag to reorder** within a row's own group; a locking row cannot be dropped among the plain ones. (#91)
- [ ] **Swipe right** toggles done, **swipe left** deletes. (#91) The open check's ring fills with the finger and closes where letting go checks it off. (P3-57)
- [ ] **The first check-off (P3-57):** until anything was ever checked off, the first open locking row on today says "Swipe right when it's done." and slides a little to the right by itself, three times at most, never checking itself. Touching the row stops it; the first check-off, by swipe or by the circle, ends it for good; an open form hides it. A row that needs a scan never shows it. With Reduce Motion only the words show; VoiceOver's check button is unchanged.
- [ ] **Tomorrow's lock (P3-58):** with today's locks open and nothing locking tomorrow, the card offers up to three to-dos: what was finished last with the lock on, then ready ideas. A swipe right or a tap sets one; Peek ducks into the lock while a swipe is far enough, and letting go short of that sets nothing. Then Peek sleeps beside "Tomorrow, … unlocks your apps." with UNDO, which takes only that to-do back and brings the card back. After midnight there is no UNDO. Writing your own and the X work as before. Nothing locks today. With Reduce Motion nothing slides; VoiceOver reads each as a button that sets it for tomorrow.
- [ ] **The free limit.** A locking to-do over the limit opens the paywall and offers "Add without locking"; when the throttle holds the paywall back, the inline note appears in its place; "See Premium" opens the paywall. (#91)
- [ ] **Ordering:** open locking to-dos sit at the top of the open group, then the other open ones, then completed ones. (#82)
- [ ] **Feel of the Tasks tab:** the tick and delete haptics, the undo banner's slide spring, and the editor opening and closing feel as intended. (#103)

### The calendar strip

- [ ] **The calendar strip:** tapping a day selects it; the dots mark done days and days with to-dos; "Back to today" returns; the strip is centred on today at launch, without sliding; it behaves across midnight; VoiceOver reads the labels and values. (#91, #95)
- [ ] **The setup nudge:** with setup unfinished, the Tasks header shows the nudge; a tap opens the Blocker tab; it hides for one visit and comes back next visit. (#91)

### Dailies

- [ ] **Add, edit, check off, uncheck and delete** a daily, with and without a time. (#93)
- [ ] **A timed locking daily gates from its time** (the full lock behaviour is in section 3). (#93, #98)
- [ ] **A barcode daily:** a code registered in the editor is required before the daily checks off. (#93, #99)
- [ ] **The dailies' free limit** opens the paywall (source daily), and dismissing it brings the reason sheet after. (#93)
- [ ] **Strict Mode refusals** on a locking daily behave as on to-dos. (#93)
- [ ] **Strict Mode and today's lock:** with Strict Mode on and a locking item open, a due locking daily can't be saved with a later time or without today; an earlier time, a new title and other days are saved. The app list opens with a note: the apps on it have no remove button, unticking one in Apple's picker brings it back, and adding works. Once the locking items are done both are free again.
- [ ] **A row's actions sit behind one ⋯ button** on To-Dos, Dailies and Habits:
  - On Dailies and Habits the menu holds Stats, Edit and Delete; on To-Dos, Edit and Delete.
  - A long press on a Dailies or Habits card opens the same menu.
  - A long title such as "Read 10 pages before bed" shows whole on up to two lines, with no "…".
  - "Locks from 10:00 PM" next to a time goes on its own line when the two do not fit side by side, and is never cut short.
  - Check this on the smallest iPhone and in Turkish and German, whose words are longer.
  - Under Strict Mode, Delete on a locking item still says why it is refused.
  - VoiceOver reads the ⋯ button as "More actions for …", and each entry with the item's name.
  - (#120)

### Habits (removed in P3-19)

- [ ] **No habit anywhere:** no Habits tab, nothing in Stats, the weekly report, the milestones, the reminders or the block screen counts a habit. An install that had habits keeps them stored: export a backup before and after updating and compare its `habits` list, and with iCloud Sync on, a second device still on the old build still shows them. (P3-19)

### The three tabs and Profile (P3-46, P3-48)

Rows elsewhere in this file that name an older screen mean these: the Tasks,
To-Dos and Dailies tabs are lists on Today; the Blocker tab is Blocks; the
Sleep tab is a tile on Blocks; Stats is Progress; the Settings tab is Profile,
and its "This Week" card is the weekly card on Progress.

- [ ] **The bar** is Today, Blocks, Progress, in that order, with the plus beside it; the app opens on Today. Each tab change gives a light tap; Blocks carries the number of locking items left and turns red while something locks, green once all are done. (#195, #196)
- [ ] **Today** shows to-dos and dailies in one list. The plus adds either kind, and from another tab it goes to Today first. A widget "mark done" tap and the first run land here. (#195)
- [ ] **Blocks:** the lock card with the locked apps' icons, the switch, the emergency pass while something locks, and the tiles: Focus Session, Sleep, Scheduled Blocks, Strict Mode, Calendar lock and Waiting room. Each tile opens its page and Back returns to Blocks. The setup nudge on Today opens this tab. (#195)
- [ ] **Calendar lock,** from its tile (P3-70): the next seven days' events are listed with their names; a tap leaves one out and a second takes it back; the tile says when the next one locks. During an event a locked app's screen says "Calendar event" and until when, the Blocks card says the same, the emergency pass is offered, and switching the lock off, leaving the event out or dropping its calendar waits first and is refused under Strict Mode.
- [ ] **Calendar lock with the app closed** (P3-70): with six or more events in the next two days, open the app once, then leave it closed: the fifth and the sixth lock too.
- [ ] **The setup's calendar step** (P3-70): after the sleep lock, only with "study" or "work" among the goals or an occupation that means a job or a school. "Connect my calendar" brings iOS's question, then the next events; a refusal and "Not now" go on.
- [ ] **Sleep,** from its tile: the sleep lock turns on, changes and turns off; under Strict Mode a refused change says why. (#195, #201)
- [ ] **Progress:** the Screen time card, the block count, Milestones and the weekly card each open their page or the report, and the streak freezes count. Leaving the tab and coming back shows the same cards without loading them again. (#195, #197)
- [ ] **Profile** opens from Peek at the top right of every tab, as a sheet, and closes by its X and by pulling it down. It holds the billing banner, the subscription, the preferences, Backup & Data (with iCloud Sync) and About, with the version line at the bottom. "Get Premium" beside Peek shows on the free plan only. (#195)
- [ ] **A pull down closes what a cross closes (P3-62):** the paywall, the weekly report, the barcode scanner and "Replay the intro" are sheets with a grabber. A short pull springs back; a long one closes and does what the cross does: the paywall's reason question follows, the scanner answers nothing and the daily stays open. With the phone on its side too. A code being typed holds the scanner; its cross still closes it. The replayed intro has a cross where the first run has Skip, and with Strict Mode holding a lock its app list only adds. On an iPad a tap beside the sheet closes it as well. After buying, pulling the confirmation down is its Done.
- [ ] **What a pull never closes (P3-62):** the first run and the paywall inside it, the paywall that new users without a plan cannot close, the routine builder, the waiting room, the room before ending a lock early, and the streak introduction.
- [ ] **Pages go back with a swipe (P3-62):** every page of Blocks, Progress and Profile goes back from the left edge; on iOS 26 also from the middle of the page, except over the screen time report (the next row).
- [ ] **The pages Apple draws go back from the left edge too (P3-64):** the Screen time page over its report (Today and Last 7 days, once the numbers are there), and Apple's app list behind "Add an app or website". A swipe that starts further in, on the report or the list, does nothing, also on iOS 26. The report and the list still scroll, the app list's circles and arrows still answer a tap, and a drag down along its left edge does not close the sheet. A real phone only: a simulator has no report.
- [ ] **A daily with a barcode tapped on the widget while the paywall or the weekly report is open:** the scanner opens once it is closed. (P3-62)

### Confirmations open at their button (P3-65)

On an iPhone with iOS 26 and on an iPad, the bubble's arrow touches the button that was tapped. On iOS 18 an iPhone shows the same questions from the bottom edge.

- [ ] **Backup & data:** "Import data" and "Reset app data" each ask at their own row; on an iPad the share sheet of "Export data" points at its row.
- [ ] **Blocks:** the emergency pass asks at its button, and with the waiting room on the wait opens after "Unlock". Strict Mode asks at its switch.
- [ ] **Scheduled blocks, with two or more:** the trash of each one asks there; "Pause it for a while" opens the pause sheet and "Delete it for good" deletes that one.
- [ ] **Today:** deleting a to-do and a daily asks at its row after a swipe, and at the trash in its edit form; Cancel (a tap beside the bubble on iOS 26) keeps the form open.

### The January hat

- [ ] **Set the phone's date to a January day and open the app:** Peek wears the hat on Today, in the header button, in the profile, on the widget and on the block screen; the Milestones page lists "Christmas hat" with the row "Peek wears". On 31 December and on a first opening in February without a routine kept in January there is no hat.
- [ ] **The whole hat shows,** the pompom and its tip too, in the profile, the header button, Today, the sleep page, the tomorrow card, the Milestones row, the widget and the block screen; the same for a beanie and a crown.
- [ ] **The hat's sheet** comes once, only when nothing is locked and nothing else is open: not over a focus session, an emergency pass, the first run, a paywall or the keyboard.
- [ ] **On 1 February** the streak's clothes are back in the app, the widget and the block screen without opening the app; "Peek wears" puts the hat back on in all three. With VoiceOver the row reads its name and its value.

### Streaks and freezes

- [ ] **A missed day rescued by an automatic freeze:** the native note appears once, also when Premium arrives after the fact. (#93)
- [ ] **The freezes reset monthly,** with the app left open across midnight rolling over correctly. (#93)
- [ ] **A freeze on a fresh install:** use one, then see the next month's reset. (#93)
- [ ] **The streak-saved toast** slides up when a freeze saves a streak. (#103)

### Stats sheets

- [ ] **A daily's and a habit's stats from their rows.** Free: the previous month shows the note, and "See Premium" opens the paywall over the sheet; closing it returns to the sheet, and the dismiss-reason question shows after. (#95, #105)
- [ ] **Premium stats:** paging back several months and forward again works; "next" is disabled at today's month; the heatmap marks done days and frozen days. (#95)
- [ ] **The stats tiles in Turkish and German** read right (the Turkish percent sign comes first). (#95)
- [ ] **Daylight saving:** in a DST zone, a daily's March and November months show every day exactly once. (#95)

### The weekly report

- [ ] **The report's numbers against the shield:** trigger block screens through a week, on one app and on a category, and compare the report's screen, headline and bars with what actually showed. (#94)
- [ ] **Free view:** the chart is blurred with no readable value, in VoiceOver too; Premium view shows the values; a subscription arriving while the report is open turns it into the Premium one at once. (#94)
- [ ] **Block statistics, free view:** the week's and the month's totals and the scheduled time show; the seven bars are blurred with no value, in VoiceOver too, the busiest day is not shown, and "See Premium" opens the paywall. A subscriber sees every day; a purchase from there unlocks the days on return.
- [ ] **The report across edges:** a week that crosses midnight while the report is open; a change of time zone. (#94)
- [ ] **The report's offer note in each language:** on day 7, as a free user eligible for the trial, the report's offer note (how long is free, then the billed amount) is in the device's language, with the days, the price and the cadence filled. (#107)
- [ ] **The report's Close and "Not now" stay inert while the paywall's cover is up:** open the paywall from the report and tap Close or "Not now" during the paywall's dismissal. Nothing closes the report under a cover still attached; both work once the cover is gone. (#94, #100)
- [ ] **Resident memory does not grow over ten reports and paywalls:** open and close the report and its paywall ten times; the app's memory (Xcode's gauge) stays flat, with no fixed growth per viewing. (#94, #100)
- [ ] **The "This Week" card in Settings** is a button on a device (not in a browser build): same look as before, VoiceOver reads its label, a tap opens the report, Dark Mode included. (#94, #100)
- [ ] **Progress left behind:** open Progress, go to Today, and watch CPU in Xcode: nothing on the hidden Progress tab keeps animating; back on Progress, Peek blinks again.

## 3. Blocking: the switch, shields, schedules, focus, the pass, midnight, widget, barcode

### The shield and the switch

- [ ] **A lock shields at once.** With access approved and apps chosen, adding a locking to-do shields the chosen app immediately, from any tab; completing the last locking item releases it at once. (#98)
- [ ] **The block screen's reason is right in each case:** tasks (the remaining count and the next item), focus (the time left), a block (its end); the streak shows when there is one; the rotating line changes. (#98)
- [ ] **Premium shield extras:** a subscriber sees the Premium theme and custom message on the block screen, a free user the default (a lapsed subscription shows the default). (#98, #102)
- [ ] **The block screen in every language** (de, es, fr, tr, en): no truncation, no missing string, every placeholder filled. (#98)
- [ ] **"Open Steadlock" on the block screen, iOS 26.5 or later:** open a blocked app and tap it: Steadlock opens on Today, also when it was left on another tab or with Profile open, and also after a force-quit. The blocked app is still blocked when you go back. Try it from an app, an app blocked through its category and a blocked website, during a task lock, a focus session, a scheduled block and Strict Mode. (#238)
- [ ] **"Close app" under it** closes the blocked app and changes nothing else. (#238)
- [ ] **The block screen before iOS 26.5:** with notifications allowed the main button is "Open via notification": the blocked app closes, a notification arrives, and a tap on it opens Today. With notifications off in iOS Settings the block screen has "Close app" alone. (#238)
- [ ] **The new buttons in every language:** both labels fit on a small iPhone. (#238)
- [ ] **The block count:** a block screen shows, and the weekly report counts it approximately once per open. (#98)
- [ ] **The switch, off:** with a task lock, a block and a focus session on, turning "Lock until tasks done" off lifts the first two at once and leaves the session's shield; turning it on again brings them back. (#98)
- [ ] **The switch, off, and the app closed:** nothing re-locks past a timed start or midnight; force-quit right after a switch-off and reopening shows it still off, with nothing shielded but a session. (#98)
- [ ] **The app picker's first selection:** with no apps chosen and the switch off, choosing apps and tapping Done turns the switch on by itself and locks the apps when a locking item is pending; Cancel and a swipe down save nothing and lock nothing. (#98)
- [ ] **Changing the selection while a lock is on:** the new list is what is shielded, at once — with a task lock or a scheduled block shielding. (#98, #105)
- [ ] **Authorization:** "Allow Screen Time access" shows the prompt and, granted, moves the card to the picker; Don't Allow shows the denial message and "Try again"; a device without a passcode shows its own message; allowing in iOS Settings and reopening shows the right card without a relaunch. (#98)
- [ ] **The warning box in each language:** after a denial (or a failed request), the explanation under the Blocker tab's switch is in the device's language, the same sentence the onboarding shows; nothing of it stays in English. (#107)
- [ ] **A first selection, then the app killed at once:** with no apps chosen and a locking item pending, make the first selection in the picker and kill the app right after Done. The midnight and timed schedules are armed without a reopen: a timed locking daily still locks at its time with the app closed. (#98, #107)
- [ ] **A block registered while the switch is off does not shield:** with "Lock until tasks done" off, add a scheduled block over the next few minutes and leave the app closed. At its start the apps stay open (the monitor holds the block back), and the Blocker tab still lists the block. (#98, #107)
- [ ] **Strict Mode and the switch:** Strict Mode on with a locking item pending, the switch is dimmed and tapping it explains itself without moving; the emergency pass still works once; after the last item the controls return to "Armed". (#98)

### Schedules, midnight, focus, the pass

- [ ] **A timed schedule.** A locking daily set a few minutes ahead with the app closed: the apps lock at that time; checking the daily off after reopening releases them. (#98)
- [ ] **A timed locking daily that reaches its start time with the app open:** within about thirty seconds the app itself applies the shield — the Dailies row and the tab show locked, and the chosen app is blocked — without waiting for the system's own callback. (#107)
- [ ] **Midnight, app closed.** A locking to-do dated tomorrow with the app closed at 23:59: after midnight the apps lock for the new day (iOS delivers the callback at the first use of the device); today's lock ends at 23:59, not the next morning. (#98)
- [ ] **Midnight, app open:** the new day's lock comes on by itself at 00:00 on any tab, and yesterday's ends; the first screen of the day never shows yesterday's state past midnight. (#98)
- [ ] **A scheduled block over the next few minutes:** the apps lock at its start with the app closed and open at its end while nothing else is pending; inside the window the row reads "Active". (#98)
- [ ] **A block crossing midnight** (22:00–06:00) locks from 22:00 and opens at 06:00. (#98)
- [ ] **Editing the sleep times reaches iOS:** turn the sleep lock on, change bedtime to a few minutes ahead, close the app: the apps lock at the new time and not at the old one. Also over an install of 1.2 whose times were edited before the update: opening 1.3 once is enough.
- [ ] **A lock that starts during an emergency pass waits for it:** take a pass, close the app, and let a block or a timed locking daily start (or midnight pass) within the fifteen minutes. The apps stay open until the pass ends, then lock.
- [ ] **A block under 15 minutes** can't be saved: the form says why. A stored one shows the same line in its row.
- [ ] **A timed locking daily at 23:50** locks with the app closed.
- [ ] **After "Reset app data" with apps still chosen,** saving the first locking item in the setup turns the lock on by itself.
- [ ] **Disabling a block removes its schedule;** deleting it does the same — no lock left behind. (#98)
- [ ] **Focus inside a block:** with a block on and tasks pending, starting a focus session changes nothing for the apps; cancelling keeps everything locked; finishing the tasks inside the block keeps the block's lock; the block ending releases. Starting a session with no focus apps shows the error line, runs no timer, and reports `focus_ended` with `start_failed`; choosing focus apps opens the picker with the focus list. (#98)
- [ ] **A session running out with the app open:** the apps open at the countdown's zero, `focus_ended` (completed) arrives at that second (not twice, not 30 seconds late, not missing after a quick restart), and the Blocker tab shows the presets again. (#98)
- [ ] **The Try Now lock** on a fresh install with a first item and no focus apps: it starts with the task-lock apps, the countdown runs on the onboarding, the apps are locked, and the session ends on time with the app closed. (#98)
- [ ] **A lift due at launch:** completing every locking item from the lock-screen widget just before opening the app: at the launch the chosen app opens without backgrounding the app first. (#98)
- [ ] **The emergency pass:** with a lock on, Unlock opens the apps at once and the countdown runs; after fifteen minutes they lock again, at the second, with the app open. (#98)
- [ ] **The pass with the app force-quit right after:** the monitor re-locks at its end, and the "pass ended" note arrives. (#98)
- [ ] **A second pass the same day is refused;** the next day it is offered again. (#98)
- [ ] **Force-quit during each state** — a focus session, a pass, a block, a lock: after reopening, the apps open (or stay locked) at its time, with the right items. (#98)
- [ ] **A session that ended while the app was closed** is judged gone on the next open: it does not count, and the stored pass is read correctly. (#98)

### The widget

- [ ] **Widget mark-done:** completing a to-do from the widget with the app closed shows it done at the next open, nothing reopens it, and the app lands on the tab the tap asks for. (#91, #98)
- [ ] **The widget redraws:** completing an item on any tab redraws it; renaming a routine that has not started redraws it. (#98)
- [ ] **The widget in Light and in Dark:** with Appearance › System and the phone in Light Mode the home screen widgets (small and medium) show a light background, dark text and the orange accent; in Dark Mode they look as they always did. (#110, #113)
- [ ] **The widget follows the app's Appearance:** with the phone in Dark Mode, set Appearance › Light in the app and go home: the small and medium widgets turn light (background, text, the status tints, the Done button) within moments, without touching them; with the phone in Light Mode, Appearance › Dark turns them dark. Back to System, they follow the phone again; switching the phone's mode in Control Center then changes them. (#113)
- [ ] **The widget's Appearance after a relaunch and an upgrade:** with Appearance › Light set on the previous build, install this one and open the app once: the widget turns light. Killing the app keeps the widget as it is. (#113)
- [ ] **The widget on the Lock Screen and in the tinted styles:** with Appearance › Light or Dark, the Lock Screen widgets (circular, rectangular, inline) look as the system draws them, the same as with System; on iOS 18 or later, the home screen's Tinted (and Clear, on iOS 26) style still tints the widget the system's way, not the app's colours. StandBy shows the home screen widget as the system draws it. (#113)
- [ ] **The widget in StandBy with Appearance › Light:** charge the iPhone locked and in landscape with the small widget in the StandBy stack. Its title and subtitle are light and readable on StandBy's black, not dark text on black; with Appearance › Dark and System it looks the same. (#116)
- [ ] **The widget after "Reset app data"** with Appearance › Light on a dark phone: the widget follows the phone again (dark), as on a fresh install. (#113)
- [ ] **The widget after an upgrade** shows yesterday's state before the first open of the new build and today's after it. (#98)

### The barcode scanner

- [ ] **Registering a code:** the camera starts, the viewfinder sits over the feed, a product barcode is read and lands in the editor; the editor is inline in the Dailies list, so the cover presents over that tab and the code lands in the open editor. (#99)
- [ ] **Verifying:** checking the daily off with the registered code works the same day. (#99)
- [ ] **Codes from before the native scanner:** a UPC-A (12 digits) and an EAN-13 (13 digits) registered earlier still verify. (#99)
- [ ] **Codes registered on the old build:** an ITF-14 and a UPC-E item read and verify natively (for UPC-E, what the scanner reports is unknown — note what you see). (#100)
- [ ] **A wrong code:** the red frame, the warning haptic, the cover stays; a right code after it is still accepted. (#99)
- [ ] **A typed code:** the manual entry accepts a right code and rejects a wrong one; OK is disabled while empty. (#99)
- [ ] **Closing at each point** — after nothing, after a wrong code, with the typed row up: nothing is answered but nil, once; the editor (register) or the list (verify) is back and unchanged. (#99)
- [ ] **Camera permission:** "Don't Allow" at the system prompt, or access denied in Settings, switches the cover to the camera-unavailable state and the typed row still works; on a fresh install, Allow at the first "Require a barcode scan" prompt starts the feed without closing the cover, Deny shows the unavailable state, and allowing later in Settings and returning starts the feed. (#99, #100)
- [ ] **The typed row's keyboard** shows digits first, letters one key away; a Code 128 text can be typed when the camera is unavailable. (#100)
- [ ] **Widget tap on a barcode daily** opens the scanner: at a cold start (presented once, not twice), with the app open, and from the background; a widget tap while the paywall is up, then dismissing it, presents the scanner once. (#99, #100)
- [ ] **Widget tap on a barcode daily with Profile open:** Profile closes first, then the scanner opens once. Close the scanner by its X, by Cancel in the background and by a match: the next scan opens every time.
- [ ] **Background and foreground with the cover up:** the camera stops and starts again; a permission prompt answered while the cover is up is handled. (#99)
- [ ] **More codes:** a QR code and a Code 128 code, including one with inner spaces, read. (#99)
- [ ] **The scanner's look:** the status bar reads as light content over the cover; the native tab is back after the cover closes; Dark Mode and the largest type size wrap text without breaking the viewfinder. (#99)
- [ ] **Reading speed** on an older device at arm's length feels acceptable (the first thing to change if it is slow). (#99)

## 4. Reminders and backup

### Reminders

- [ ] **The reminders switch on** shows the system permission prompt. (#102)
- [ ] **The reminder suggestion on Today, once:** update from 1.2 with apps chosen, a locking item open and the notification permission never asked: Today shows "Want a reminder?". "Not now" removes it for good, also after a relaunch; "Remind me" shows the system dialog and turns the switch on if allowed. It does not show with setup unfinished, with nothing locking open, after the permission was answered, after the Reminders switch was used, or after "Not now" on the onboarding's reminders step or the timed routine prompt.
- [ ] **A reminder 15 minutes before a timed locking daily** arrives on each of its days. (#102)
- [ ] **A daily just after midnight** produces the evening-before reminder. (#102)
- [ ] **The evening nudge at 20:00** arrives with locking items open, and does not arrive when all are done. (#102)
- [ ] **The evening nudge for a routine that starts later:** open the app in the morning with only a 09:00 locking routine and leave it open; the 20:00 nudge arrives. With the only routine at 20:30, it does not.
- [ ] **One note for the next evening:** add a locking to-do for today and leave the app closed until the evening after: at 20:00 that day one note asks whether anything is left, and no further ones follow. Finishing the to-do in the app, deleting it, or opening the app the next day replaces or removes it.
- [ ] **Reminders after a refusal:** refuse the permission, then open Settings in the app: the Reminders row names both steps. Allow notifications in iOS Settings and come back: the switch can be used and is still off, and turning it on schedules the reminders. A switch turned off by hand stays off.
- [ ] **The "pass ended" note** arrives with the app closed; a pass ending between 00:00 and 00:30 is delivered at 00:30 (quiet hours), while the lock itself still applies at the pass's end. (#102)
- [ ] **A banner while the app is open** appears through the notification delegate. (#102)
- [ ] **The switch off** removes the scheduled reminders. (#102)
- [ ] **The day-5 trial reminder:** scheduled at purchase with the permission granted and delivered with the right text; still pending after the reminders resync and after a relaunch. (#74, #90, #102)
- [ ] **A lost trial reminder comes back:** in a trial with the permission granted, remove the app's pending notifications in a debug build (or fill iOS's 64 with others), then open the app: the trial reminder is pending again.
- [ ] **The day-5 reminder's text in each language:** with the device in Turkish, German, Spanish and French, the reminder's title and body are translated, with the dates, the price and the cadence filled in that language. (#107)
- [ ] **Turning the renewal off cancels the day-5 reminder.** (#74, #90)
- [ ] **With the permission denied,** the day-5 reminder is neither scheduled nor promised; once the permission is granted in iOS Settings, it is scheduled. (#74, #90)
- [ ] **The permission ask shows the system dialog once** — at the reminders switch, and at the paywall's "Remind me" (the Dailies tab's prompt included). (#74, #90, #93, #102)
- [ ] **Denied permission:** the reminders section explains itself (the subtitle), and the switch behaves. (#102)

### Backup

- [ ] **Export:** the sheet works, the file's name and contents are right, and the share sheet presents as a popover on iPad. (#102)
- [ ] **Export and import answer (P3-66):** while the share sheet is open and after it closes, no "Could not export your data" shows on the page. "Import data" with a picked file brings its items back.
- [ ] **Import:** a file the old version exported and one this version exported both restore items, habits and dailies; a wrong file is refused with the not-a-backup message. (#102)
- [ ] **The automatic backup** says "This device" in all five languages, and its "last saved" line updates a few seconds after a change. Delete the app and install it again: no backup is offered, and with iCloud Sync on the items come back through sync.
- [ ] **An empty backup is not offered:** quit the app during the first run before anything is saved, wait ten seconds, open it again: the first run goes on and no restore question shows.
- [ ] **After a restart, before the first unlock:** with an active schedule, a pending change and iCloud Sync on, restart the phone and leave it locked for a few minutes, then unlock and open the app: every item, schedule and setting is there, the lock still holds, and the pending change reaches the other device.
- [ ] **Restore, whole:** an exported file and the automatic backup restore and reload; tasks, habits and dailies come back on their tabs without a relaunch. (#68, #91, #102, #105)

### iCloud sync

Two devices (an iPhone and an iPad, or two iPhones) signed in to the same
Apple Account with iCloud Drive on, both on this build. A TestFlight build
uses CloudKit's Production environment: its schema must be deployed first,
or every save fails. In CloudKit Console, container `iCloud.com.celikj.tasklock`,
the Production schema needs the record type `Item` with these fields and no
index: `kind` String, `itemId` String, `modifiedAt` Date/Time, `schema` Int(64),
`payload` Encrypted String. A new type or field is added in Development, then
Deploy Schema Changes copies it to Production.

- [ ] **Upgrade with data, sync on by default:** an install with tasks, dailies and habits from the previous build updates; every item, streak and history day is still there, and Settings, Backup & Data shows iCloud Sync on with "Up to date" after a short "Syncing". (#141)
- [ ] **First sync merges, never overwrites:** device A and device B each have different items (and a routine both had before, from a restored backup) before sync first runs on B; afterwards both show the union, and the shared routine's check-offs are the days checked on either device. Nothing is deleted on either side. (#141)
- [ ] **An edit reaches the other device:** add, rename, complete and uncheck a to-do, a daily and a habit on A; B shows each change after foregrounding (or within seconds while open). The widget on B shows the change too. (#141)
- [ ] **Delete on one device:** delete a habit on A; it disappears on B. Delete a daily on B while A is offline and edit the same daily on A; when A is back online the daily is back on both (an edit wins over a delete). (#141)
- [ ] **Offline edits:** airplane mode on A, check off two dailies and add a task; the status says "Waiting to sync"; airplane mode off; both reach B, and B's own edits made meanwhile are kept. (#141)
- [ ] **Same item edited on both while offline:** check a different day of one habit on each device, offline; after both reconnect, both days are checked on both devices. (#141)
- [ ] **Not synced:** the blocked apps, the Screen Time permission, the blocker switch, Strict Mode, schedules, focus, the Emergency Pass and Appearance differ between the devices and stay as each device has them. A locking to-do completed on A does unlock apps on B (its completion syncs). (#141)
- [ ] **iCloud signed out:** sign out of iCloud on B; the app keeps every item and keeps working (add, complete, delete); the status says "iCloud unavailable". Sign back in: B's edits made while signed out reach A, an item deleted or completed on B meanwhile stays that way, nothing is lost on either side. (#141)
- [ ] **Another Apple Account:** sign out of iCloud on B and sign in with another account; iCloud Sync turns itself off, its status says why, B keeps its items and none of them reaches the new account until the switch is turned on. (#176)
- [ ] **The switch:** turn iCloud Sync off on B: B keeps its data, A keeps its data, and edits no longer cross. Turn it on again: what was completed or deleted on either device meanwhile stays completed or deleted, and new items on both sides are kept. Import a backup on B while the switch is off, then turn it on: nothing is deleted on A. (#141)
- [ ] **A freeze waits for sync:** complete a daily on A late in the evening with B closed; the next day open B: no "streak saved" note shows on B and no freeze is spent there. In airplane mode B decides alone after a few seconds.
- [ ] **Deleted while it uploads:** add a to-do and delete it within a second or two, a few times: none of them comes back on either device.
- [ ] **Reset app data with sync on:** on B, Settings, Reset app data: B is empty and iCloud Sync is off on B; A still has everything. Turning sync on again on B brings the items back. (#141)
- [ ] **Restore a backup with sync on:** import an older backup on B: its items are restored, and items in iCloud that the backup lacks come back too (a restore merges, it deletes nothing on A). (#141)
- [ ] **iCloud storage full:** with a full iCloud account, an edit shows "iCloud storage is full"; the app keeps working locally. (#141)
- [ ] **Languages:** the switch, its status lines and footer, and the About page's data note read well in Turkish, German, Spanish and French. (#141)

## 5. Settings, feel, accessibility, languages

- [ ] **Every section of Settings** renders and works as a free user and as Premium. (#102)
- [ ] **The plain, system look on every screen (#124):**
  - Text is in the system typeface (not rounded) on every tab and cover.
  - To-Dos, Dailies and Habits rows:
    - Round checks: an empty ring, a filled circle with a checkmark once done, the barcode symbol for a scan-to-check daily.
    - The emoji sits plain beside the title.
    - Details are one grey line. Only the lock symbol is orange.
    - The streak is a small flame with a number.
  - "Add Daily" and "Add Habit" are ⊕ rows, not filled buttons.
  - No gradients:
    - progress bars, the Blocker unlock bar, the Stats "today" bar;
    - the paywall's header is a plain lock-open symbol.
  - Paywall: replaced by section 6's "The paywall in the reference's structure" (P3-23, #161): no "Save N%" or "Best Value" badge any more; the per-day prices make the comparison.
  - Onboarding is the one exception, by Ali's choice (2026-12-20): since P3-22 the first run is dark in both appearances, on the house tokens (`Palette.house`, `houseRaised`, `houseScreen`), with its rows and one pill button (section 1).
  - Every step and paywall control still works as before, in Light and Dark and at the largest type size.
- [ ] **Premium offered as a first run ends (#127):**
  - After a fresh install's onboarding (Reset app data, or a new install), the paywall opens once as the onboarding closes.
  - Closing it lands on the usual tab, or the routine builder, as before, and asks no "why not" question.
  - A trial started there works as from any paywall.
  - Replaying the intro from Settings does not offer it.
  - A subscriber never sees it.
  - The first-unlock offer still comes later.
- [ ] A subscriber who reinstalls and runs onboarding sees no paywall flash at its end (#127 follow-up, review 6299237088).
- [ ] **Delete confirmation at the row (#125):** on a to-do and on a daily, ⋯ › Delete (on a locking one) opens its confirmation pointing at that row, not at the middle of the screen. Delete removes it; Cancel or a tap outside keeps it.
- [ ] **Settings is a grouped list in the system's style:**
  - The page has the subscription, This Week, one group (Block Screen › with the theme's name, Reminders as a switch, Appearance as a menu, Replay the intro), and a second group (Backup & Data ›, About ›).
  - Block Screen, Backup & Data and About open as pages and come back with the back button or a swipe.
  - On every page, the title in the bar is readable in Light and in Dark. The screenshot harness draws it white in Light, which is taken to be the harness, not the app.
  - Rows and links use the accent colour.
  - Export, import and "Reset app data", with their confirmations, work from the Backup & Data page.
  - (#123)
- [ ] **"Manage subscription"** opens the subscription management; the privacy policy and terms links open. (#102)
- [ ] **"Replay the intro"** works (section 1). (#102)
- [ ] **A Premium shield theme set in Settings** shows on the block screen at once: lock apps and open a blocked one. (#102)
- [ ] **Switching tabs while the share sheet, the file picker or an alert is up** behaves. (#102)
- [ ] **About shows the version line** as "1.1.0", with three parts as the old web build spelled it (the native label is made three-part; the store's version string is not changed). (#104, #107)
- [ ] **Dark Mode, Light Mode and the largest type size** at every root: Settings, Tasks, Dailies, Habits, Blocker, the paywall, the weekly report, the scanner, the stats sheet, the onboarding, the routine builder and the dismiss-reason card. (#102, #103, #107, #110)
- [ ] **Settings › Appearance** shows System, Light and Dark, with System selected on a fresh install. Each choice applies at once, without a restart, to the tab, the tab bar and the status bar, and stays after a relaunch; with System, switching the phone between Light and Dark Mode (Control Center) changes the open app at once. (#110)
- [ ] **Each tab in Light** (Appearance › Light): Tasks, Dailies, Habits, Blocker and Settings read as one light theme — warm stone page, white cards that stand out from it, the orange accent, green done, red locking, amber and sky; no white text on a light background, no card lost in the page, no dark-only leftovers. Every caption is readable. (#110)
- [ ] **The covers and sheets in Light:** the onboarding, the paywall (and its plans), the weekly report, the dismiss-reason card, the routine builder, the stats sheet, the item editors, and the alerts and confirmation dialogs all follow Light; the barcode scanner stays dark over the camera on purpose. Repeat with Dark to see nothing changed from the dark-only build. (#110)
- [ ] **The Appearance while a cover is up:** with System, open the paywall or the weekly report and switch the phone's mode in Control Center; the cover and the shell behind it change together. (#110)
- [ ] **The launch screen in Light and in Dark** (iOS caches launch screens: after installing this build, restart the phone or delete and reinstall the app before judging): with the phone in Light Mode it is the warm stone page with the orange padlock in a soft warm glow, centred; in Dark Mode the near-black page with the padlock in its orange glow, as the old splash without the name under it. No name, no stretched or blurry image, on a notched phone and an SE-sized one. (#113)
- [ ] **The launch screen into the app:** the launch screen follows the phone, not the Appearance setting (iOS draws it before the app runs). With System it matches the app after it; with Appearance › Light on a dark phone (and Dark on a light one) the launch screen is the phone's mode and the app appears in the chosen one right after it, with no third colour flashing in between. (#110, #113)
- [ ] **The block screen** (shield) keeps its own theme colours in both modes; Settings' block screen preview looks the same in Light and Dark. (#110)
- [ ] **Safe areas on a notched device and on an SE-sized screen** at every root, and the weekly report's cover on a notched device. (#91, #94)
- [ ] **Rounded type** applies at every root, including the stats sheet's digits (the environment reaches into sheets), the routine builder and the dismiss-reason card. (#103, #107) Since P3-22 the first run sets no rounded root: its text is the system typeface, and its figures name rounded themselves. (#160)
- [ ] **The largest accessibility size on five screens:** the Dailies editor, the Habits editor, the Blocker tab's schedule form, the block screen's message settings and the scanner's typed row. The title field, the label field, the message field and its "Write your own" row, the typed code and the scanner's OK grow with the text; nothing spills out of its box. (#107)
- [ ] **A 4.7-inch phone at a large accessibility size:** the streak intro, the waiting room, the milestone sheet, the snooze picker and the paywall's reminder step. The text scrolls, the buttons stay pinned and reachable, and Skip stays on top of the streak intro. Holding the flame still lights it where the page scrolls. At the default size nothing scrolls.
- [ ] **Labels on the coloured buttons, Dark and Light:** the schedule form's Save, the sleep lock's button, the scanner's OK and the Home Screen widget's Done read clearly; a disabled Save still looks disabled. Frozen days in the heatmap are blue, not a paler finished day.
- [ ] **The tab bar in French and in German,** at the default size and at the largest: every label is whole — a label may take two lines, centred — and none is cut. (#107)
- [ ] **Motion and feel, per flow:** the check-off and undo moments in all three item tabs; the unlock celebration (press spring, success haptic, gone at once when unchecked); the starter's Add; the scanner's wrong-code warning (red frame at the quick ease, one warning haptic) and a good read; the paywall and weekly report appearing and closing; the tab switch's cross-fade; the Tasks ring's sweep and settle; the Blocker unlock bar's fill. (#103)
- [ ] **Reduce Motion on** (Settings – Accessibility – Motion): every screen above changes without animation — no spring, no transition; the calendar strip lands on the selected day without sliding; haptics still fire. (#103)
- [ ] **VoiceOver:** the Tasks tab's labels, order and the move up/down actions; the paywall cover's reading; the free weekly report's blurred chart reads as such; the calendar strip's labels and values; the "This Week" card's label. (#91, #90, #94, #95, #100)
- [ ] **VoiceOver, the rows on Today:** a daily reads its time or its days in full, its current streak, "Locking" while it is open, and "Not scheduled today" on a day it is not due. The weekday buttons in both editors read whole names, not letters.
- [ ] **VoiceOver, the switches on Blocks:** the lock, Strict Mode and each schedule read as a switch with On or Off, and the value changes after a double tap.
- [ ] **VoiceOver, the lock and the countdowns:** finishing the last locking item says once that the apps are unlocked; reopening it, or a timed daily's start, says once that they are locked and how many items are left; switching between Today and Blocks says nothing. The waiting room says when its unlock button is ready, and a focus session that runs out on Blocks is announced.
- [ ] **VoiceOver, the locked apps list (a real device):** under the apps picked before, each app's own name is read, then "Add to the list". No name shows behind the icons.
- [ ] **VoiceOver, the weekly card on Progress:** it reads its label, then the week's figures.
- [ ] **Languages, a spot check each in en, tr, de, es, fr:** the tab bar, the Tasks tab, the onboarding, the block screen, the weekly report's strings, the stats tiles — no English left where the language is set, nothing truncated at the largest sizes. (#86, #91, #94, #95, #98)

### The name: Steadlock (formerly TaskLock)

The app is renamed (decision D6); bundle IDs, the App Group and the stored keys keep "tasklock", so an upgrade moves nothing.

- [ ] **Under the icon** the home screen says "Steadlock", and so do the App Library and Spotlight. (#111)
- [ ] **The widget gallery** lists the widget under "Steadlock"; a widget already on the home screen from the old build stays and keeps working. (#111)
- [ ] **The block screen** says "Steadlock" wherever it names the app. (#111)
- [ ] **A notification** (a reminder and the day-5 trial reminder) shows "Steadlock" as its app. (#111)
- [ ] **The permission prompts** name Steadlock: Screen Time (the onboarding and the Blocker tab), notifications, and the camera (the barcode scanner's usage text). iOS Settings › Screen Time and Settings › Notifications list the app as Steadlock. (#111)
- [ ] **The camera prompt in Turkish** (phone language Türkçe, fresh install, "Require a barcode scan" on a daily): the prompt's title names Steadlock and its text is Turkish ("Bir rutini tamamladığınızı doğrulayan barkodları taramak için kamerayı kullanır…"), with no English and no "$(APP_DISPLAY_NAME)". Spot check German, Spanish and French the same way; English keeps "Steadlock uses the camera…". (#113)
- [ ] **Settings › About** shows "Steadlock" and the version line; the privacy line under it says "To improve Steadlock". (#111)
- [ ] **The exported backup's file name** in the share sheet is `Steadlock-backup-<date>.json` (it was `tasklock-backup-<date>.json`); both files restore, and the automatic backup keeps its old file name and is still found after the upgrade. (#111)

### Reset app data, and a save the store refuses

- [ ] **"Reset app data" asks first.** Settings › About shows the row "Reset app data" in red. Tapping it shows the question: what goes, that it can't be undone, to export first, that Premium isn't affected. Cancel changes nothing. (#107)
- [ ] **"Reset app data" from Profile, what shows next:** Profile slides away, then the onboarding opens by itself, every time over five tries; Today never stays bare on the screen.
- [ ] **"Reset app data", confirmed:** with to-dos, dailies, habits, schedules, a shield theme and a message set, confirm Reset. Every to-do, daily, habit, schedule and setting on the device is gone, the onboarding appears as at a fresh install, and Premium is unchanged. (#107)
- [ ] **"Reset app data" right after an unlock:** complete the last locking item, confirm Reset within a few seconds: no rating question appears, and the count of unlock days starts again.
- [ ] **"Reset app data" with a shield up, a widget and reminders:** a task shield that was up lifts at once; the widget redraws with nothing left to do; the scheduled reminders are gone; the Blocker tab is back at its Screen Time step (the app selection itself stays). (#107)
- [ ] **"Reset app data" after a refused backup question, then OK:** with an automatic backup on the device, launch with a cover up so the first-run question can't show (it is asked at the next foreground), confirm Reset, answer OK to the question. The backup is restored and the onboarding does not appear, neither now nor at the next foreground. (#112)
- [ ] **A save refused because the list cannot be read.** Import a backup file whose to-do list holds an item without a title. The other items still show; any add, edit, check-off or delete on that tab shows the alert that says one item is in a format this version can't read, and its button opens the Settings tab, where a backup is imported or the app data reset. Any other failed save keeps "That couldn't be saved." (#107)

### iPad and Mac

On an iPad in full screen or a large split the tab bar is a sidebar; every iPhone, and an iPad in Slide Over or a narrow split, keeps the bar exactly as before.

- [ ] **iPad, portrait, full screen:** the three tabs are a sidebar on the left (Today, Blocks, Progress, with the same icons as the bar), always visible, with no button that hides it. Tapping a row shows its screen beside it; the selected row matches the screen. The Blocks row shows the number of locking items left while something is locking, and its icon is red, then green once all locking items are done. There is no bottom tab bar. (#140)
- [ ] **iPad, landscape, full screen:** the same sidebar; To-Dos, Dailies, Habits and the Blocker use a wider centred column (about 820 pt) instead of the phone's 600 pt strip; nothing is clipped, and rotating keeps the tab and an open form as it was. Upside-down portrait works too. (#140)
- [ ] **iPad, Split View narrowed to compact, and Slide Over:** drag the divider until the app is a narrow column (or open it in Slide Over): the sidebar gives way to the bottom tab bar (the floating glass bar on iOS 26, the solid bar before), as on an iPhone. Widen it again: the sidebar is back, on the same tab. (#140)
- [ ] **iPad, the covers:** the onboarding, the routine builder, the paywall (buy, restore, close) and the weekly report keep a centred column, and work as on an iPhone; the first run and the routine builder fill the screen, the paywall and the weekly report are sheets (P3-62); the stats and editing sheets open as form sheets and close normally. (#140)
- [ ] **iPhone, unchanged:** on an iPhone in portrait and in landscape (including a Pro Max, whose landscape width is regular) the bottom tab bar shows as before and no sidebar appears. (#140)
- [ ] **The tab bar, press and slide (iPhone, and an iPad at compact width; iOS 26 glass bar and iOS 17/18 bar):** press on a tab and slide sideways without lifting: the highlight (the pill) stays under the finger all the way, between tabs too, with no steps and no stutter (compare on a 120 Hz iPhone), and a light tick at each new tab; on iOS 26 the tab under the finger is slightly lifted. Lift the finger on a tab: that tab opens, exactly as a tap would. Slide, then move the finger well above or below the bar: the highlight keeps following sideways, and lifting opens the tab it is on. A plain tap still switches tabs at once, and the pill glides over; a quick tap that wobbles a few points still selects the tapped tab. With Reduce Motion on, the highlight moves without a spring or lift. With VoiceOver, double-tapping a tab still selects it. (#140)
- [ ] **The iPad tip, once:** on an iPad, fresh install, the To-Dos tab shows "Use it on your iPhone too" with "Sign in with the same Apple ID and Premium works there as well. Each device blocks its own apps." Close it with its x: it is gone and does not come back after relaunching the app. "Reset app data" brings it back. It never shows on an iPhone or on a Mac. (#140)
- [ ] **Mac (the iPad app on Apple silicon), the Blocker tab:** the top shows "Blocking works on iPhone and iPad" / "Mac can't block apps with Screen Time. Keep your lists here, and blocking runs on your iPhone.", with today's locking items below it; there is no "Allow Screen Time access" button, no focus or schedule controls, and no system permission prompt or error appears. The To-Dos tab shows no "blocking isn't set up" nudge. (#140)
- [ ] **Mac, the onboarding's Screen Time step:** the same notice in place of the access request, and Continue goes on to the first item without any permission prompt or error message, and without looping back. (#140)
- [ ] **Mac and iPad telemetry (Aptabase live view):** `mac_notice_viewed` arrives once per app session with `source` `blocker` or `onboarding` (opening the Blocker tab again sends nothing more until the app is relaunched); closing the iPad tip sends `ipad_tip_dismissed` once. (#140)

## 6. Purchases

**The sandbox cannot check the trial timeline:** its trials renew in minutes.
The paywall's timeline dates, the trial's real length and the day-5 reminder's
timing cannot be seen there; a StoreKit configuration file run from Xcode on a
device, with a slowed renewal rate, can. Do not file a row of this section or
of section 4 as failed for the sandbox's timing. (#74, #107)

### The sandbox basics

- [ ] **RevenueCat's side after the native configure:** in RevenueCat's dashboard the test purchase's `platformFlavor` reads as the iOS default, not `capacitor`, so charts split by platform flavour split at this update (an open question for Ali, ADR 0001 section 12). (#74, #107)
- [ ] **No tracking prompt without the key:** a build made without `TENJIN_SDK_KEY` shows no App Tracking Transparency prompt, while RevenueCat's AdServices attribution is still collected. (#74, #107)
- [ ] **Tracking prompt with the key** (docs/ad-measurement.md): on a fresh install it comes once, over "How it works", right after Continue on "Where did you hear about us". On another fresh install, skip that question: no prompt until the setup has closed, then once, also after a required Premium screen and the starter questions, never over them. The replayed intro never asks. Ask App Not to Track: nothing changes in the app and Tenjin shows no install. Allow: Tenjin shows one install and `setup_finished`. An install updated from an older version is never asked.
- [ ] **The RevenueCat anonymous app user ID is the same** before and after the app configures RevenueCat natively (log it on an upgraded install). (#74, #90)
- [ ] **A sandbox trial:** the confirmation's dates match what App Store shows; `trial_started` arrives; the day-5 reminder decision runs (section 4). (#74, #90)
- [ ] **A cancelled purchase is silent:** no error surfaces. (#74, #90)
- [ ] **Ask to Buy:** the pending notice shows for a deferred purchase, also for an approval that arrives while the app is closed; the entitlement lands when approved. (#74, #90)
- [ ] **Two quick taps** on a plan open one App Store sheet, not two. (#74, #90)
- [ ] **Restore** with and without an existing subscription, and on a second device. (#74, #90)
- [ ] **Restore wording:** a restore that finds nothing speaks of Premium, not of a subscription, on the paywall and in the first run; after a lifetime purchase the first run says "Premium is active again."
- [ ] **Lifetime in Settings:** after a lifetime purchase alone, the Premium row says it was paid once and "Manage subscription" is gone; with a subscription bought before or beside it, the button stays and a note says to check that it is cancelled; a subscriber sees the button as before.
- [ ] **A gift in Settings:** with the `premium` entitlement granted in RevenueCat, the Premium row says it is a gift and until when, and "Manage subscription" is gone; with a subscription beside it, the button stays. After the grant ends or is revoked, the free plan is back. A subscriber, a trial and a lifetime owner see the row as before.
- [ ] **Peek's gift:** with the grant above and the flag `feedback-prompt` sending `"gift": "premium"`, a quiet moment shows the lock with the bow, then Peek with the end date, then the question. Without the grant nothing appears, and the prompt comes once the grant is there. Closing with a swipe or Not now ends it for good on that install. The text field and Send stay in view over the keyboard on the smallest iPhone. Send opens a mail with the text; with no mail app the text can be copied. VoiceOver reads each step from its title, and under Reduce Motion nothing flies.
- [ ] **The cancel-by date after a trial starts:** the confirmation shows the last moment to cancel with the reminder set, not yet allowed and denied.
- [ ] **Trial eligibility:** the trial is offered only to eligible Apple Accounts; a second account without eligibility sees the plain price with no timeline. (#74, #90)
- [ ] **Eligibility offline at launch** falls back the same way. (#74, #90)
- [ ] **An account that already used its trial** sees the plans button and no trial words — also offline and before the offerings load. (#94)
- [ ] **Live entitlement updates:** a cancel or refund while the app is open updates the app's state. (#90)
- [ ] **The billed amount** (the trial button's second line) is as prominent as the trial words on every device size. (#94)
- [ ] **Offerings unavailable offline:** the state shows, and "Try again" recovers when back online. (#74, #90)
- [ ] **Plan errors are plain in the App Store build:** offline, the paywall says so in the device's language, and any other failure shows only the "not available" line; a TestFlight or debug build still shows the store's own error under it.
- [ ] **Only the lifetime plan loaded:** with the current offering empty (a test project), the lifetime plan can be bought at once and the paywall asks for the others once more when it opens.
- [ ] **The RevenueCat key from the build's `Info.plist` actually configures** (purchases work); an empty key in a build leaves purchases off rather than failing. (#74, #90, #105)

### New users who start with the trial (P3-59)

How to pick a group in TestFlight: [`docs/paywall-test.md`](../paywall-test.md). Reset app data keeps the group and starts the first run again.

- [ ] **A new user who needs Premium:** no paywall in the middle of the first run; at its end the Premium page comes with a back button on its inner pages and no X. The price, the trial's length, the renewal line, Other plans, Restore, Terms and Privacy are all there, no smaller than on the ordinary paywall. Starting the trial opens Today with the locks on.
- [ ] **A new user with the free plan** and **someone from before 1.3:** everything as in 1.2: Premium offered once in the middle, closable, and the free limits after that.
- [ ] **The trial ends** (a sandbox yearly trial, cancelled): with the app closed, blocked apps open at the end, the uninstall lock lets go and a running Strict Mode block ends. Opening the app shows the Premium page.
- [ ] **My tasks and data:** to-dos, dailies and streaks can be read, a backup can be exported and "Manage Subscription" opens Apple's page. Subscribing again brings every lock, reminder and widget back.
- [ ] **No connection at the end of the first run:** the app opens as with the free plan. Back online, the next opening shows the Premium page.
- [ ] **A purchase that waits for approval, or a failed one:** "Continue for now" appears and gives a day; approval opens everything by itself.
- [ ] **While the Premium page is up:** Siri's lock status says Premium is needed, the widget shows no locked items, no reminder arrives, no streak freeze is spent.
- [ ] **An upgrade from 1.2** as a free user, in a trial, as a subscriber and with a lifetime purchase: nothing changes for any of them.

### The paywall in the reference's structure (P3-23)

- [ ] **The lead page:** every entry point opens on the opening padlock, "Your apps open when your task is done", a subtitle for the source (a limit: what stays open; the first unlock: what just happened; the rest: the promise), "Unlock Premium" and one line under it ("Cancel anytime", or the week's "about N times"; on a limit, the "Add without locking" text button, which still resolves `via` without_locking). The X works from the first frame. (#161)
- [ ] **The five pages:** "Unlock Premium" slides to the plan page; swiping goes through the five, the dots follow and each change ticks; the card, "Other plans", the start pill, the fine print, the links and the disclosure stay pinned; nothing covers a title on an SE, a Pro Max or an iPad. (#161)
- [ ] **The card:** the plan's name, the per-day price in the store's currency (TRY, EUR, USD), the full price as the largest type; the "Free for 7 days / No payment due today" row only for an eligible Apple Account, never offline, before the offerings load, or for an account that used its trial. (#161)
- [ ] **"Other plans":** the sheet rises to half with Monthly outlined; its pill and fine print follow it; its start buys the monthly; closing it brings the pinned pill back to the annual plan; no "days free" badge on a plan without a confirmed trial. (#161)
- [ ] **The reminder step:** with a confirmed trial and notifications not asked yet, the start pill shows the step with the real reminder on its day and hour; Continue shows iOS's dialog, then the App Store sheet; with notifications already allowed or denied, the start pill goes straight to the App Store sheet; the X on the step closes the paywall (`via` close) and nothing is bought. (#161)
- [ ] **Links:** Terms, Privacy and Restore work; VoiceOver reads "Terms of Use", "Privacy Policy" and "Restore Purchases". (#161)
- [ ] **Dark in both appearances:** the paywall, its sheet and the status bar are dark with the phone in Light. (#161)

### A renewal payment that failed (billing issue)

Use a sandbox Apple Account with a subscription, and make its renewals fail: turn off "Allow Purchases & Renewals" for the tester in App Store Connect (Users and Access › Sandbox), or on the device under Settings › Developer › Sandbox Apple Account › Manage. Alternatively run from Xcode with a StoreKit configuration file and its "Enable Billing Retry on Renewal" and "Enable Billing Grace Period" options. With a billing grace period on in App Store Connect the entitlement stays active (grace); without one it lapses (lapsed). (#137)

- [ ] **Grace:** after the failed renewal, Settings shows a banner at the top: "Payment didn't go through", "Apple couldn't renew Premium. Update your payment method to keep it.", and an "Update Payment" button; the Premium row under it reads "Active for now. Apple is retrying the renewal payment." instead of the plain "Active" line; Premium features still work. (#137)
- [ ] **Lapsed:** once the entitlement expired with the payment still failing, the banner reads "Premium paused" and "The last renewal payment failed. Update your payment method to get Premium back."; the Upgrade row shows under it, and the free limits apply. (#137)
- [ ] **"Update Payment"** opens Apple's payment method page (apps.apple.com/account/billing) in the App Store or Safari. (#137)
- [ ] **Fixed:** after allowing renewals again (or the retry succeeding), coming back to the app removes the banner without a relaunch, and the Premium row says "Active" again. (#137)
- [ ] **Renewal turned off:** a subscription whose auto-renew was turned off before the failure shows no banner in either state. (#137)
- [ ] **No banner for anyone else:** a free user, a subscriber with no billing issue, and an issue whose subscription expired more than 60 days ago see no banner. (#137)
- [ ] **Languages:** the banner, its button and the Premium row's line read naturally in Turkish, German, Spanish and French, with nothing in English and no truncation at the largest type size. (#137)

### Every entry point of the paywall

- [ ] **From a Tasks tab limit** (section 2's free-limit row). (#91)
- [ ] **From a Dailies tab limit**, with the reason sheet after a dismiss. (#93)
- [ ] **From the stats sheets' "See Premium"**, returning to the sheet. (#95)
- [ ] **From the first-unlock offer** (section 1). (#96)
- [ ] **From the day-7 report's button**, opening over the report and returning to it. (#94)
- [ ] **From Settings.** (#102, #105)
- [ ] **The throttle:** after a dismiss, the same trigger cannot reopen the paywall in the same session for a few minutes; the inline note appears where the throttle holds the paywall back. (#91, #93)
- [ ] **The cover itself:** the close button stays clear of the Dynamic Island; VoiceOver reads it; long German and Turkish text fits; it is refused while the onboarding cover is up. (#74, #90)
- [ ] **The paywall in Turkish, German, Spanish and French:** no raw key anywhere and nothing left in English — the header, the limits and their notes, the timeline, the plan names, the cadence line, the offer note, the terms line, the buttons, and the done page. (#107)
- [ ] **The purchase and restore notices in each language:** cancel a purchase, restore with nothing to restore, and fail a purchase with the device offline: each notice is in the device's language. (#107)
- [ ] **The terms link opens Safari,** and the paywall still dismisses cleanly with Safari up; Premium arriving while Safari is up (a restore elsewhere, an Ask to Buy approval) resolves the paywall; Close after works. (#104)
- [ ] **The paywall cover is full-screen:** its only ways closed are the two buttons — Close and "Add without locking" — so a close is always `via` close or without_locking; there is no swipe-down case. (#105)

### The dismiss-reason question (native since #105; the rules are P1-17's, `dismissReason.ts` at the merge base)

- [ ] **The question follows an X-button close of a limit paywall:** the sheet appears with the four fixed choices (too expensive, maybe later, don't need Premium, something else) and Skip — asked at most once per install. (#105)
- [ ] **Every way out of the question reports once:** answering a reason, Skip, and a swipe down or a tap outside each send `paywall_dismiss_reason` (with `reason`, `source`, `trigger`, and `item_type` where present) and set the RevenueCat milestone `tl_paywall_dismiss` once. (#105, #107)
- [ ] **The question is a card:** it comes up half way up with a grabber, full height a swipe away. A tap on the dimmed area above it is a skip, and so is a swipe down. At the largest type size its rows scroll and each stays reachable. (#107)
- [ ] **A question that is due while the onboarding or the routine builder is up** waits for that cover to be gone and is then asked at once, in the same session — never lost to the next foreground. Hard to reach (it needs a limit paywall dismissed while one of those covers is up); note it if any path finds it. (#107)
- [ ] **The question never asks:** after "Add without locking" (that close is already an answer to the limit), after a proactive paywall (the first-unlock offer's, the day-7 report's), once the question was shown on this install, once bought or restored, never while a purchase or restore is still running, never after a purchase ended pending (Ask to Buy), and never for Premium. (#105, #94, #96)
- [ ] **Premium arriving while the question is open closes it silently** — unanswered, unreported, and it still counts as asked. (#105)
- [ ] **Behind the weekly report, the question waits** for the report to close before it shows. (#105)

### The App Store review prompt (native since #105; the rules are P1-17's, `reviewPrompt.ts` at the merge base)

- [ ] **The prompt asks at the unlock moment:** with 3 or more distinct unlock days stored, an unlock that survives the celebration and a first-unlock offer, if one was due (about 4.9 seconds), requests Apple's review prompt — at most once per app version and 120 days apart. (#105)
- [ ] **The prompt keeps its distance:** no request right after a paywall, the dismiss-reason question, onboarding or an app error (none open, and none within 10 minutes of one), and never while a shield may still be up (the task lock, a scheduled block or a focus session). (#105)
- [ ] **The wait survives an interruption:** in the 4.9 seconds after an unlock, open Control Center, take a call or let a permission sheet appear, then return. The wait is not dropped: the request is considered when it fires, and made only if the rules allow at that moment. (#105, #107)
- [ ] **`review_prompt_requested` counts requests, not prompts:** it is sent only when the request was handed to iOS; iOS then decides whether anything shows (on TestFlight builds it never does) and never says. (#105)

## 7. Telemetry (what one device can show, live)

Watch these in the providers' own views, with filters (`distribution =
testflight`). **Every PostHog row needs the TestFlight build:** PostHog runs
only in a non-debug build. A debug build serves the Aptabase rows only if its
`Info.plist` carries the Aptabase key, and as committed it carries none.

- [ ] **First launch:** a cold start gives exactly one `appLaunched` and one `app_open` (trigger `cold_start`); leaving and returning gives `app_background` and `app_open` (trigger `resume`). (#72, #89)
- [ ] **Onboarding finish:** `onboarding_started`, the `onboarding_step_viewed` rows, `onboarding_completed` with the same properties as before (`screen_time`, `apps_selected`, `blocking_on`, `first_item`, `user_set`, `try_now`); the `screen_time_*` events carry source `onboarding`; `blocking_enabled` carries source `auto`. (#80, #96)
- [ ] **First item and the item events of the three tabs:** `addTask`, `completeTask`, `item_edited`, `item_deleted`, `item_delete_undone` and `first_block_created`, each with its properties, arrive once per action (`first_block_created` once per install, with the first locking item); no event twice for an action made on a native tab. (#91)
- [ ] **Paywall viewed:** `paywall_viewed` with `source`, `trigger`, `throttled`, `session_views`, `item_type`; on a device the paywall events come from native code with the same names. (#91, #90)
- [ ] **Purchase:** the plan tap gives `purchase_started`; then `trial_started` or `purchase_completed`; a cancel, a pending (Ask to Buy) and a failure each give their one event; restore gives `restore_started` and `restore_completed`/`restore_failed`. (#90)
- [ ] **Reminder permission:** `notification_permission_result` with `result`, `prior` and `source` (only `prior = prompt` means the system dialog was shown). (#74, #90)
- [ ] **Backup restore:** the restore reloads and gives a fresh `appLaunched` (an in-app reload), with no second launch event counted as a cold start. (#72, #102)
- [ ] **PostHog identity:** events arrive under the RevenueCat person (`$RCAnonymousID:…`) with `$set` carrying `install_week` and `plan`, and `$geoip_disable`; nothing under an anonymous id after the first seconds. (#72)
- [ ] **Aptabase shape:** an event has the same properties as one from the previous build, its debug flag is false, and `sdk_version` reads `tasklock-swift@1.0.0`; the `locale` is the user's preferred language; on an iPad events are under iPadOS with `$device_type` Tablet, on a Mac under macOS with `$device_type` Desktop; no request names the app or says `Darwin` in its `User-Agent`. (#72, #89)
- [ ] **Once milestones:** a milestone the install already sent (for instance `onboarding_completed`) is not sent again; a once-set written by an older build is kept. (#72)
- [ ] **Cohort continuity:** `install_week` and `days_since_install` on the first events after an upgrade equal those of the previous build. (#72)
- [ ] **The billing banner's events:** `billing_issue_viewed` (with `state` `grace` or `lapsed` only) arrives once per app session when the banner first shows, not again when Settings is reopened; each "Update Payment" tap sends `billing_issue_fix_tapped` with the same `state`. (#137)
- [ ] **The weekly report's event:** `weekly_report_viewed` arrives with `trigger`, `attempts` and `offer` only, in Aptabase (debug and TestFlight) and PostHog. (#94)
- [ ] **The blocker's events:** each event of the blocker's flow arrives once per action with its properties, and `focus_ended` never arrives twice for one session. (#98)
- [ ] **`session_views` counts every source:** in one launch, the onboarding's paywall reads 0, the next one 1 and a paywall from the weekly report 2; leaving the app and coming back does not reset it, a cold start does.
- [ ] **A refused first-unlock cover does not count** into the next paywall's `session_views`; in Console (subsystem: the bundle identifier, category `weekly-report`), the log sentence appears only for a presentation refused after the flag was stored. (#100)
- [ ] **The review prompt's event:** `review_prompt_requested` (trigger `unlock_day`) arrives only when the request was handed to iOS — at most once per app version, 120 days apart. (#105)
- [ ] **The dismiss-reason question's event:** `paywall_dismiss_reason` arrives once per install (a reason, or `skipped` when it was closed without an answer), with the paywall's `source`, `trigger` and `item_type` where present; the RevenueCat attribute `tl_paywall_dismiss` mirrors it once. (#105)
- [ ] **A build without the keys sends nothing** to either provider. (#72, #105)
- [ ] **After the web layer is gone (#105):** Aptabase configures from the app's `Info.plist` and PostHog runs from its committed public key in every non-debug build (an `Info.plist` entry overrides), with no secret injected; `appLaunched` is still the first event sent; the RevenueCat person properties (`tl_onboarding`, `tl_first_item`, `tl_try_now`, `tl_first_shield`, `tl_install_week`) appear; `tl_install_week` is written at launch and `tl_first_shield` at the first shield of an install whose first shield is on this build. (#105, #107)
- [ ] **`appVersion` reads `1.1.0`** on every event, with three parts as on the web build, and Settings' About line reads the same; an install whose stored last review request reads `1.1.0` (a TestFlight web build of 1.1) is not asked again on this build, one that reads `1.0.0` (the store's build) may be asked: the check is once per version, as on the web. (#107)
- [ ] **The first-shield milestone after an upgrade:** on an install whose first shield came on the old build, `first_shield_applied` is not sent again and no `tl_first_shield` is written (no wrong, permanent label); on a fresh install both happen at the first shield. (#105, #107)
- [ ] **PostHog's person properties arrive at once:** `onboarding`, `first_item`, `try_now`, `first_shield` and `paywall_dismiss` are set on the person as soon as each is asked for, not one RevenueCat round trip later. (#107)
- [ ] **`app_error`:** a save the store refuses sends it with `kind` `store` and the store's own case as `name` (`list_not_fully_readable`, `value_not_readable` or `other`), once per kind and name per session, with no stored key and no count; a restore or import that failed sends `kind` `backup` with `restore_failed` or `import_failed`. A reset is no error, and a file that is not a backup sends nothing. (#107)
- [ ] **The lock's health (P3-29):** normal use of a day (a lock on overnight, a block that starts and ends with the app closed, a focus session, an emergency pass) sends no `lock_out_of_step` and no `lock_schedule_failed`. A `missing` or `stuck` right after the first unlock of the morning can be iOS waking the monitor late.
- [ ] **`app_crashed` (P3-29):** after a crash of a TestFlight build, a later launch sends it with `kind` and `crashed_build` only. iOS decides when it hands the report over, up to a day later.
- [ ] **`webview_reloaded` has no sender any more:** its subject, the web view, is gone with #105. `paywall_dismiss_reason` and `review_prompt_requested` are not lost — they have native senders again (their rows in sections 6 and 7). (#105)

## 8. Upgrades

- [ ] **In-place upgrade from the App Store build, with real data** — install the current App Store build (1.0, and separately a TestFlight 1.1 web build if one is at hand), with to-dos, dailies with streaks and freezes, habits, an active emergency pass, scheduled blocks, a running focus session and settings; then install this build over it: everything is there, the streaks are unchanged, the shields still apply. The persisted key groups to look at: items and dailies; habits; streaks and freezes; the emergency pass; schedules, the focus session and Strict Mode; the blocking switch; reminders; the backup metadata; the telemetry once-set, install date and usage counters; the onboarding, starter, first-unlock, day-7 and dismiss-reason flags; the trial reminder; the RevenueCat attributes. (#68)
- [ ] **In-place upgrade while everything is on:** update from the current release with a task lock, a block and a focus session all on: after the update, before opening the app, each still ends at its time (the monitor); at the first open the Blocker tab shows them right, and nothing visibly lifts or re-applies a shield. (#98)
- [ ] **In-place upgrade during an emergency pass:** the re-lock still comes at the pass's end. (#98)
- [ ] **Background or kill during a write:** complete a locking item and immediately background and swipe-kill; the same right after adding a to-do; on relaunch the change is there. (#68)
- [ ] **The appearance after an upgrade:** an install updated from the dark-only build opens with Settings › Appearance on System, so it follows the phone (light on a phone in Light Mode); choosing Dark brings back the old look exactly. (#110)
- [ ] **Upgrade with onboarding done:** no intro, no routine builder, no first-unlock offer (section 1). (#100)
- [ ] **The widget across the upgrade** (section 3). (#98)
- [ ] **Cold launch of the release build:** the app opens on Today with the three tabs, Today, Blocks and Progress, and no web view flashes anywhere. Tapping Progress within two seconds of the launch, and after five, shows its cards both times. (#105, #195)
- [ ] **The unchanged code paths still run without the web layer's store writes:** reminders schedule and fire in the foreground as banners, backup export and restore round-trip, and the widget's and the block screen's snapshots write. (#105)
- [ ] **The archive carries its SDK keys and its privacy manifests:** the TestFlight workflow runs `scripts/verify-ipa-entitlements.sh --require-sdk-keys` on the archive and it passes (it fails an archive whose `RevenueCatAPIKey` is empty or whose `AptabaseAppKey` is not of the form `A-US-…` or `A-EU-…`); the upload draws no ITMS-91053 "Missing API declaration" notice for the app or any of its three extensions. (#107)
- [ ] **A TestFlight build** (after Ali updates `ios-testflight.yml`, a finding of #105): `RevenueCatAPIKey` and `AptabaseAppKey` injected into `Info.plist`, PostHog running from the committed public key, and the app on TestFlight behaving as in every section above. (#105)

## Not from any pull request body

These rows are the checklist's own, added because the release needs them and
no merged body lists them in this form.

- [ ] **What was told to App Review is still true.** The paywall and Settings still show the Terms of Use (EULA) and Privacy Policy links next to the auto-renewal disclosure, per the review history in `docs/app-store-review.md` (the paywall's terms link opening Safari is #104's row; this row is about the links and the disclosure being present at both places in the release build).
- [ ] **The Family Controls entitlement is still on the right binaries.** On the release build: blocking an app works (the app and the monitor extension carry the entitlement) and the widget still works (it must not, and visibly does not, need it). The automated guards for this run in CI and in the TestFlight workflow; this row is their device evidence.

## Known gaps

What the merged bodies left unfixed, written as what a tester would observe.
None of these blocks the release by itself; they are the list of things that
behave in a known, imperfect way.

### From the screen tasks

- A `tl_tasks` record holding an element this build cannot read, or text that is not a list, makes the Tasks list read-only for native writes (the items still show; nothing can be added or changed from the app). The alert on that tab says one item can't be read and offers the Settings tab, where a backup is imported or the app data is reset (section 5). (#91, #107)
- Two drag behaviours of the Tasks rows are asserted from reading the code, not from a run: that a row's drag gesture lets a vertical scroll through, and that the grip's gesture keeps it. Check them by feel. (#91)
- A stored freeze record that does not read is left alone and no freeze is planned until it reads again (a restore or "Reset app data" in Settings brings it back); an unreadable emergency-pass record is replaced instead. (#93, #107)
- The habit history can only be toggled for today, as in the previous build; the model's older-day toggle is not reachable from the screen. (#93)
- The tabs' own paywall asks (the Tasks, Dailies, Habits and stats entry points) are throttled separately from the first-unlock offer's, and a refused cover of a tab ask still clears that tab's held-back count, so the next paywall's `throttled` starts from 0 (telemetry only). The first-unlock offer gives its count back (#100). (#91, #93, #100)
- The weekly report's open event reaches the telemetry after its presentation animation (the paywall's is announced before). (#94)
- A day-7 report iOS refuses to present is silent: it stays due and is tried again the next time the app is opened; the Console log sentence is the only trace. (#94, #100)
- The weekly report's French count sentence reads slightly awkwardly. (#94)
- Completion can pass 100 % when a daily is checked off on a day it was not due (previous build's behaviour, kept). (#95)
- Best Weekday in a month with nothing done falls back to Sunday. (#95)
- If another cover is up when the routine builder is due, the builder is skipped and stays due: it comes at the next foreground, and never once `tl_starter_done` is set or a daily exists. (#96, #100)
- A daily whose stored time does not read as HH:MM gets no reminder while the others get theirs — not reachable with an item the app wrote, but a hand-edited backup could produce it. (#102)
- Restoring a backup whose JSON is broken shows the not-a-backup message rather than a parse error; the file picker's cancel shows nothing (the old build said "No file selected."). (#102, #104)
- At a cold start from a widget tap on a barcode daily, the scanner is presented first and the first run's backup question, if any, is asked at the next foreground (unreachable for a first-run user, who has no dailies). (#102)
- One warning haptic per wrong code, not one per decoded frame: a repeated wrong code only keeps the frame red (the old build buzzed on every frame). (#99)
- The scanner's viewfinder sits centred in a fixed band whatever the notices below it; the typed row sits flush with the keyboard; in landscape the header sits at the top of the safe area. (#99)
- The empty state and the task list's insertions have no animation, in the native app as before. (#103)
- A native full-screen cover (the paywall, the weekly report, the scanner) uses the system's own slide, which Reduce Motion cannot turn off; the cover's inner animations all honour Reduce Motion. (#103)
- The switch's denial message is remembered for the life of the process (a second visit to a denied state shows the same explanation without a fresh check); the Advanced disclosure resets per visit as intended. (#98)

### From the foundation tasks

- Integer fields of stored records read as nothing or 0 outside their range, where the old build kept the value; nothing the app writes comes close. (#65)
- A stored telemetry once-set element that is not an event name is kept and never sent (both builds' behaviour). (#72)
- The Aptabase `locale` of a language tag with script and region shorter variants across builds (`zh-hans-cn` here, possibly `zh-cn` from the web view of older builds); a language-grouped view is unaffected. (#89, #92)
- On Vision Pro the app reports as a phone (`iOS`, `Mobile`). (#89)
- The Mac's `$device_type` is Desktop by decision, not by parity with what the web SDK sent. (#89)

### Automated coverage that ended with the web build

The web build's Playwright suite died with #105 (its subject was the web
layer). Fourteen specs ended with it. What each checked is carried by these
rows — for two of them by native ports (#105's fix round), for one by
nothing, because its subject is gone. #106 mapped seven; #107 mapped the
other seven and added the rows two of them needed.

| Spec that ended | What it checked | Now carried by |
| --- | --- | --- |
| `paywall-timing.spec.ts` | the per-trigger throttle, "Add without locking", the dismiss paths | section 2 (free limit), section 6 (throttle, every entry point) |
| `trial-eligibility.spec.ts` | trial copy only for eligible accounts, plain price otherwise | section 6 (trial eligibility) |
| `webview-reload.spec.ts` | surviving a web view reload with state intact | no native subject remains after #105 — the web view itself is gone (the reload rows of the first draft were removed with it) |
| `widget-mark-done.spec.ts` | the widget's mark-done queue and its limits | section 3 (the widget), section 8 (across the upgrade) |
| `shield-settings.spec.ts` | the Premium shield theme and message reach the block screen | section 3 (the block screen), section 5 (the Settings row) |
| `due-locking-first.spec.ts` | due locking items sorted to the top of Tasks | section 2 (ordering) |
| `revenue-learning.spec.ts` | the dismiss-reason question and the review-prompt timing | section 6 (their native rows, #105) and section 7 (their events) |
| `smoke.spec.ts` | the flows of the app: first launch and the onboarding, the routine builder, locking to-dos and the celebration, a timed daily, quick start, in-place editing, overdue items, reordering, the emergency pass, the stats card and the ring, Settings, Strict Mode, the paywall's limits | sections 1 to 3 and 6; its reload case has no subject |
| `streak-saved.spec.ts` | the streak-saved note: once on the next open, one message for several streaks, nothing when nothing was rescued | section 2, "Streaks and freezes" |
| `localization.spec.ts` | the German onboarding and navigation fitting on a narrow phone | section 1 (the onboarding in four languages) and section 5 (the languages spot check, the tab bar in German) |
| `posthog.spec.ts` | PostHog getting the same names and props as Aptabase and nothing of the page; no URL, referrer or campaign keys, GeoIP off | section 7 (the PostHog identity and the Aptabase shape); its reload and screenshot-bundle cases have no subject |
| `telemetry.spec.ts` | the launch events with their context, background and resume, the routine builder's default marked as not user-set, the item events, the focus, block and Strict Mode events | section 7 |
| `first-session.spec.ts` | the first locking item (typed or a suggestion, landing on it), Try Now (started, ended by itself, ended early, declined, refused), and the first run without Screen Time access | section 1 (the first item and the Try Now rows; the access cases, declining Try Now and a refused Try Now are rows added by #107); its reload cases have no subject |
| `starter-routine-limit.spec.ts` | the routine builder's free plan: one locking routine, the rest added unlocked, the locking morning routine | section 1 (the routine builder's free limit, a row added by #107) |

### Ends with the web build (#105)

Known, decided losses and Ali-side follow-ups, not bugs to file:

- **The Clear data surface is back, as a Settings row.** The error screen's Clear data died with the web layer (#105), and its replacement is Settings › About › Reset app data (#107), which removes the same `tl_` keys and nothing else. Its rows are in section 5; the upgrade row that checked the old one was removed with its subject. (#105, #107)
- **The web view reload detection** (P1-13) died with the web view — its whole subject is gone; there is nothing to port and no row left to run. (#105)
- **The downgrade path ends:** the previous TestFlight builds still run the web drivers, but a release build can no longer hand state back to a web layer mid-flight; the downgrade row of the first draft was removed with its subject. (#98, #105)
- **`ios-testflight.yml` must be updated by Ali before the next TestFlight upload** (it is one of the four workflows agents must not change): it still runs `npm run build` and `npx cap sync ios` and injects the `VITE_` secrets. It needs the two web steps dropped, `RevenueCatAPIKey` and `AptabaseAppKey` injected into `Info.plist`, and the archive check called as `scripts/verify-ipa-entitlements.sh --require-sdk-keys` (the mode #107 added, which fails a build without its RevenueCat key; the suggested edit is in #107's body). PostHog needs no secret, its public key ships in the app. Until then, no TestFlight build. (#105, #107)
- **App Store screenshots can no longer be generated from this repo:** `screenshots.yml` (the Playwright renderer) was the only generator and died with the web build. (#105)
