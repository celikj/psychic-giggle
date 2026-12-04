# User-facing string inventory

Source snapshot: `0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095` (the P1-08a base on `main`). Links and line numbers refer to that snapshot. P1-07 (PR #30) subsequently changed how the display name is supplied.

The app display name is never translated. In the quoted user-facing copy below, `TaskLock` is the snapshot's value for `{appName}`. Use the P1-07 display name source when implementing translations, including for extension display names and permission copy.

The inventory includes app-authored copy, accessibility and tooltip text, OS-facing resource strings, and dynamic message variants. Code spans show current text and substitutions. Composition notes identify messages split across JSX tags and expressions. Icons, internal IDs and state values, CSS, telemetry, logs, test fixtures, and third-party copy are outside the translation inventory.

## React and web-layer copy

### [src/App.tsx](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/App.tsx)

- L45 `Found an existing TaskLock backup in iCloud! Would you like to restore it?`
- L52 `That backup couldn't be restored, so TaskLock will start fresh.`
- L273 `Apps Unlocked!`
- L274 `All locking tasks done`
- L292 `Deleted ${pd.item.title || 'item'}`

### [src/components/BarcodeScanner.tsx](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/components/BarcodeScanner.tsx)

- L117 `Close scanner`
- L140 `That's not the registered code — find the right item.`
- L146 `Camera unavailable`
- L148 `Allow camera access in Settings, or type the code printed on the item below.`
- L161 `Type the code on the item…`
- L169 `OK`
- L177 `Enter code manually`

### [src/components/BlockerView.tsx](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/components/BlockerView.tsx)

- L83 `Apps Unlocked`
- L83 `Apps Locked`
- L87 `Finish ${lockingLeft} item${lockingLeft !== 1 ? 's' : ''} to unlock`
- L89 `Apps lock again at ${formatGateTime(store.nextGate.time!)} — ${store.nextGate.title}`
- L91 `Great job! Your apps are open.`
- L92 `No locking items today — add a locking to-do or daily`
- L100 `Progress toward unlock`
- L101 `%`
- L113 `to-dos done today`
- L114 `locking`
- L126 `Emergency pass active — apps lock again in`
- L133 `Emergency pass used today — back tomorrow.`
- L141 `Emergency pass —`
- L141 `min, once a day`
- L151 `Locking items today`
- L182 `App Blocker`
- L183 `Blocks real apps with Apple Screen Time`
- L192 `Allow Screen Time access, then pick the apps you want locked while tasks are pending.`
- L204 `Try again`
- L204 `Allow Screen Time access`
- L207 `Apple keeps your app usage on this iPhone — TaskLock never sees which apps you use or for how long.`
- L226 `${st.status.selectionCount} app${st.status.selectionCount !== 1 ? 's' : ''} & categories selected`
- L227 `Choose apps to block`
- L231 `Change`
- L231 `Pick`
- L239 `Lock until tasks done`
- L242 `Off`
- L244 `Selected apps are locked right now`
- L245 `Unlocked — all tasks done`
- L260 `Lock until tasks done`
- L273 `Locked — finish`
- L273 `item`
- L273 `to unlock`
- L274 `Unlocked`
- L284 `Mark a to-do or daily as`
- L284 `Locking`
- L284 `, and your chosen apps stay blocked until it's done. Timed dailies lock from their start time.`
- L294 `Real app blocking runs on iPhone`
- L296 `In the iOS app you pick apps with Apple's own Screen Time picker, and they're blocked system-wide until your locking tasks are done.`
- L315 `Advanced`
- L340 `Strict Mode`
- L343 `Active — controls locked until tasks done`
- L345 `Armed — activates when locking items are pending`
- L346 `Prevents disabling the blocker or deleting locking tasks`
- L367 `Strict Mode`
- L378 `Blocker controls are locked until all locking items are done`
- L393 `Enable Strict Mode?`
- L396 `While locking items are pending, you won't be able to:`
- L398 `Turn off the app blocker`
- L399 `Delete locking tasks`
- L400 `Remove the locking flag from items`
- L402 `This resets at midnight.`
- L405 `Enable`
- L415 `Use your emergency pass?`
- L416 `Unlocks your apps for ${store.emergencyPassMinutes} minutes. You get one pass per day.`
- L417 `Unlock`

### [src/components/BottomNav.tsx](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/components/BottomNav.tsx)

- L36 `${label}, ${lockingLeft} locking item${lockingLeft === 1 ? '' : 's'} left`

### [src/components/CalendarStrip.tsx](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/components/CalendarStrip.tsx)

- L13 `Su`
- L13 `Mo`
- L13 `Tu`
- L13 `We`
- L13 `Th`
- L13 `Fr`
- L13 `Sa`
- L69 `Back to today`

### [src/components/ConfirmDeleteButton.tsx](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/components/ConfirmDeleteButton.tsx)

- L17 `Strict Mode is active — you can't delete a locking item until your tasks are done or midnight.`
- L21 `This is locking your apps right now — deleting it unlocks them without finishing it. Delete anyway?`

### [src/components/ConfirmSheet.tsx](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/components/ConfirmSheet.tsx)

- L16 `Cancel`

### [src/components/DailiesView.tsx](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/components/DailiesView.tsx)

- L26 Weekday labels in Sunday-first order: `S`, `M`, `T`, `W`, `T`, `F`, `S`
- L167 `${daily.title} is not due today`
- L168 `Uncheck "${daily.title}" for today`
- L169 `Scan barcode to check off "${daily.title}"`
- L170 `Check off "${daily.title}" for today`
- L190 `Edit daily "${daily.title}"`
- L210 `Locks from ${formatTime(daily.time)}`
- L210 `Locks all day`
- L215 `Scan to check`
- L223 `View stats for "${daily.title}"`
- L229 `Edit daily "${daily.title}"`
- L231 `Delete daily "${daily.title}"`
- L277 `Edit Daily`
- L277 `New Daily`
- L278 `Cancel`
- L292 `Daily routine name...`
- L298 `Emoji`
- L315 `Repeat On`
- L334 `At a set time`
- L336 `Due (and locks) from this time`
- L336 `Due any time of day`
- L351 `Toggle set time`
- L366 `Strict Mode is active — you can't remove the locking flag until your tasks are done.`
- L381 `Locking — apps block from ${formatTime(time)} until done`
- L382 `Locking — apps block all day until done`
- L383 `Make this a locking daily`
- L390 `Barcode registered · …`
- L391 `Remove barcode`
- L401 `Require a barcode scan to check off (optional)`
- L407 `Cancel`
- L414 `Save Changes`
- L414 `Add Daily`
- L425 `Register a barcode`
- L425 `Verify: ${scanTarget.title}`
- L427 `Scan the barcode on the item tied to this routine — toothpaste, detergent, anything with a code.`
- L428 `Scan the registered barcode to prove you're there, then it checks off.`
- L453 `Dailies`
- L456 `Repeating routines, on the days you choose`
- L457 `${doneCount} of ${dueToday.length} done today · ${pct}%`
- L474 `No dailies yet`
- L476 `Routines that can lock your apps until done — add a time, or require a barcode scan as proof. For plain streaks with no blocking, try Habits instead.`
- L489 `Not scheduled today`
- L499 `Quick start`
- L503 `Hide quick start suggestions`
- L506 `Hide`
- L550 `Add Daily`

### [src/components/ErrorBoundary.tsx](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/components/ErrorBoundary.tsx)

- L32 `Clear all TaskLock data and reload? Your tasks and habits will be lost.`
- L44 `Something went wrong`
- L46 `TaskLock hit an unexpected error. Reloading usually fixes it — your data is saved on this device.`
- L52 `Reload App`
- L58 `Still broken? Clear data & reload`

### [src/components/FocusCard.tsx](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/components/FocusCard.tsx)

- L21 `${m.toString().padStart(2, '0')}:${s.toString().padStart(2, '0')}`
- L31 `Focus Session`
- L32 `Lock distractions for a set time`
- L45 `Choose focus apps`
- L49 `Pick`
- L72 `Choose your focus apps first — nothing would be blocked yet.`
- L78 `min`
- L95 `Cancel`

### [src/components/HabitsView.tsx](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/components/HabitsView.tsx)

- L22 Weekday labels in Sunday-first order: `S`, `M`, `T`, `W`, `T`, `F`, `S`
- L103 `Edit Habit`
- L103 `New Habit`
- L104 `Cancel`
- L119 `Habit name...`
- L126 `Emoji`
- L144 `Color`
- L161 `Target Days`
- L183 `Cancel`
- L191 `Save Changes`
- L191 `Add Habit`
- L201 `Habits`
- L203 `of`
- L203 `done today ·`
- L203 `%`
- L221 `No habits yet`
- L223 `Simple streak tracking — no times, no app-blocking. Need something that can lock your apps too? Try Dailies instead.`
- L256 `Edit habit "${habit.title}"`
- L267 `Best streak:`
- L267 `day`
- L274 `Uncheck "${habit.title}" for today`
- L274 `Check off "${habit.title}" for today`
- L285 `View stats for "${habit.title}"`
- L291 `Edit habit "${habit.title}"`
- L293 `Delete habit "${habit.title}"`
- L339 `Quick start`
- L343 `Hide quick start suggestions`
- L346 `Hide`
- L387 `Add Habit`

### [src/components/ItemStatsModal.tsx](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/components/ItemStatsModal.tsx)

- L15 `Sunday`
- L15 `Monday`
- L15 `Tuesday`
- L15 `Wednesday`
- L15 `Thursday`
- L15 `Friday`
- L15 `Saturday`
- L62 `Detailed Statistics`
- L99 `Completion`
- L102 `%`
- L104 `of`
- L104 `days`
- L110 `Best Streak`
- L115 `In this month`
- L122 `Best Weekday`

### [src/components/MonthlyCalendarHeatmap.tsx](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/components/MonthlyCalendarHeatmap.tsx)

- L4 Weekday labels in Sunday-first order: `S`, `M`, `T`, `W`, `T`, `F`, `S`

### [src/components/NotificationPrompt.tsx](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/components/NotificationPrompt.tsx)

- L40 `Get a heads-up?`
- L42 `" locks your apps at`
- L42 `. TaskLock can nudge you 15 minutes before, so it isn't a surprise.`
- L50 `Not now`
- L56 `Remind me`

### [src/components/Onboarding.tsx](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/components/Onboarding.tsx)

- L28 `Welcome to TaskLock`
- L29 `Distracting apps stay locked until your important tasks are done — enforced by Apple Screen Time, not a timer you can just dismiss.`
- L35 `Mark what matters as Locking`
- L36 `Any to-do or daily routine can be Locking. While one is unfinished, the apps you choose stay blocked. Timed routines lock from their start time — like brushing your teeth at 9:30 PM.`
- L42 `Prove It`
- L43 `Attach a barcode to a daily — like the one on your toothpaste. TaskLock only lets you check it off after you scan that code. No cheating from the couch.`
- L89 `Skip`
- L106 `Next`
- L147 `Go to step ${i + 1} of ${STEP_NAMES.length}`
- L188 `Real App Blocking`
- L189 `On iPhone, TaskLock uses Apple Screen Time to block real apps system-wide. In the browser, the Blocker tab shows your lock status.`
- L190 `Get Started`
- L193 `You're all set`
- L194 `${selected} app${selected === 1 ? '' : 's'} & categor${selected === 1 ? 'y' : 'ies'} selected. They'll lock whenever a locking task is open — and unlock the moment it's done.`
- L195 `Get Started`
- L198 `Choose apps to lock`
- L199 `Pick the apps that pull you away most — social, video, games. You can change them anytime on the Blocker tab.`
- L200 `Choose apps`
- L202 `Turn on app blocking`
- L203 `TaskLock uses Apple Screen Time to lock apps system-wide. Apple will ask you to allow access.`
- L204 `Try again`
- L204 `Allow Screen Time access`
- L220 `TaskLock never sees which apps you use, or for how long.`
- L221 `You pick exactly which apps get locked.`
- L222 `Your tasks and routines stay on this iPhone.`
- L248 `Set up later`

### [src/components/PaywallView.tsx](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/components/PaywallView.tsx)

- L82 `Close`
- L99 `TaskLock Premium`
- L105 `Free tier is limited to:`
- L108 `Max`
- L108 `locking To-Dos per day`
- L109 `Max`
- L109 `locking Dailies total`
- L115 `Keep your apps locked behind every task that matters — not just one a day.`
- L123 `Unlimited locking to-dos`
- L123 `Free: ${LIMITS.FREE_LOCKING_TASKS_PER_DAY} a day`
- L124 `Unlimited locking routines`
- L124 `Free: ${LIMITS.FREE_LOCKING_DAILIES}`
- L125 `Full stats history`
- L125 `Browse every past month`
- L126 `3 streak freezes a month`
- L126 `Free: 1`
- L127 `Support indie development`
- L140 `Subscribe ${copy.planName}: ${copy.terms}`
- L156 `Best Value`
- L185 `Loading plans…`
- L189 `Packages are not available at this moment. Please check your App Store connection.`
- L202 `Try again`
- L207 `Unlock (Web Mock)`
- L214 `Waiting for the App Store…`
- L242 `Restoring…`
- L242 `Restore Purchases`
- L260 `Subscriptions renew automatically until cancelled. Manage or cancel anytime in your App Store account settings.`
- L270 `Privacy Policy`
- L276 `Terms of Use`

### [src/components/ScheduledBlocksCard.tsx](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/components/ScheduledBlocksCard.tsx)

- L8 `Sun`
- L8 `Mon`
- L8 `Tue`
- L8 `Wed`
- L8 `Thu`
- L8 `Fri`
- L8 `Sat`
- L51 `Scheduled Blocks`
- L52 `Lock distractions during fixed hours`
- L65 `Uses main app blocker list`
- L69 `Change`
- L81 `Block`
- L83 `Active`
- L87 `Every day`
- L95 `${block.label || 'Block'} schedule`
- L102 `Delete ${block.label || 'block'} schedule`
- L117 `Add Schedule`
- L123 `Label (e.g. Work hours)`
- L131 `Start Time`
- L140 `End Time`
- L171 `Cancel`
- L178 `Save`

### [src/components/SettingsView.tsx](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/components/SettingsView.tsx)

- L19 Weekday labels in Sunday-first order: `S`, `M`, `T`, `W`, `T`, `F`, `S`
- L28 `Completions per day this week: ${stats.days.map(d => d.total).join(', ')}`
- L40 `${Math.max(8, (d.total / max) * 100)}%`
- L62 `Done this week`
- L69 `Best streak`
- L74 `/7`
- L76 `Active days`
- L157 `Could not export your data. Try again.`
- L164 `Importing a backup replaces all current tasks, dailies, and habits on this device. Continue?`
- L171 `Could not import that file.`
- L177 `Available in the iPhone app`
- L179 `Blocked — enable in Settings › Notifications`
- L181 `Heads-up before timed lockouts, and a nudge if still open by evening`
- L182 `Off`
- L193 `Subscription`
- L199 `TaskLock Premium`
- L200 `Active — unlimited locking tasks and routines`
- L207 `Manage subscription`
- L213 `Upgrade to TaskLock Premium`
- L221 `Upgrade to Premium`
- L223 `Unlimited locking to-dos and dailies, plus 3 streak freezes a month`
- L231 `This Week`
- L234 `Streak Insurance`
- L239 `Streak Freezes`
- L240 `Automatically rescues a missed day`
- L248 `Remaining`
- L252 `Getting Started`
- L255 `Replay the intro`
- L256 `See the welcome walkthrough again`
- L257 `Replay the intro`
- L261 `Notifications`
- L264 `Reminders`
- L275 `Backup`
- L281 `Auto Backup`
- L284 `Runs automatically in the iPhone app`
- L286 `Last saved: ${new Date(store.lastBackup).toLocaleString([], { dateStyle: 'short', timeStyle: 'short' })}`
- L287 `Waiting for first save…`
- L290 `iCloud`
- L295 `Export data`
- L296 `Save a JSON backup of everything`
- L302 `Import data`
- L303 `Restore tasks, dailies, and habits from a backup`
- L309 `About`
- L313 `Your data stays on this device`
- L319 `Tasks, dailies, habits, and streaks are stored only on your device and are never uploaded. Exporting a backup is the only way they leave it — and only when you choose to.`
- L323 `To improve TaskLock, the app sends anonymous usage events (like “a task was completed”). They never include what you type, which apps you block, or who you are.`
- L333 `Privacy Policy`
- L339 `Terms of Use`
- L344 `TaskLock`
- L345 `v`

### [src/components/StarterSetup.tsx](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/components/StarterSetup.tsx)

- L67 `Build your routine`
- L70 `A few quick questions — tap the ones that sound like you, tweak the times, and they become your dailies. You can change everything later.`
- L107 `Locks apps from`
- L117 `Time for ${q.title}`
- L142 `Pick at least one`
- L143 `Add ${selected.size} dail${selected.size === 1 ? 'y' : 'ies'}`
- L149 `Skip for now`

### [src/components/TasksView.tsx](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/components/TasksView.tsx)

- L164 `Today`
- L184 `Edit Task`
- L184 `New Task`
- L186 `Cancel`
- L197 `What needs to be done?`
- L203, L212 Priority labels shown in title case: `Low`, `Medium`, `High`
- L224 `Strict Mode is active — you can't remove the locking flag until your tasks are done.`
- L237 `Locking task — blocks apps until done`
- L237 `Make this a locking task`
- L245 `Cancel`
- L252 `Save Changes`
- L252 `Add Task`
- L269 `${lockingLeft} ${t(store.locale, 'leftToUnlock')}`
- L281 `View your stats`
- L296 `%`
- L310 `Finish setup to start blocking`
- L313 `Allow Screen Time access on the Blocker tab`
- L314 `Choose which apps lock on the Blocker tab`
- L317 `Open Blocker tab`
- L322 `Dismiss`
- L347 `Overdue ·`
- L351 `Move all to today`
- L370 `Move "${task.title}" to today`
- L373 `Today`
- L376 `Delete overdue task "${task.title}"`
- L388 `No tasks yet`
- L389 `Tap + to add your first task`
- L425 `Reorder "${task.title}"`
- L436 `Mark "${task.title}" as not done`
- L436 `Mark "${task.title}" as done`
- L448 `Edit "${task.title}"`
- L460 `Lock`
- L464 `Edit task "${task.title}"`
- L466 `Delete "${task.title}"`
- L490 `Add Task`

### [src/components/UndoToast.tsx](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/components/UndoToast.tsx)

- L52 `Undo: ${message}`
- L56 `UNDO`

### [src/hooks/useMonetization.ts](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/hooks/useMonetization.ts)

- L44 `TaskLock Premium`
- L45 `Unlimited locking tasks and routines`
- L46 `$29.99`
- L51 `$0.00`
- L63 `TaskLock Premium`
- L64 `Unlimited locking tasks and routines`
- L65 `$4.99`
- L239 `The App Store isn't reachable right now. Please try again in a moment.`
- L269 `Premium restored.`
- L274 `The App Store isn't reachable right now. Please try again in a moment.`

### [src/hooks/useNotifications.ts](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/hooks/useNotifications.ts)

- L101 `${d.emoji} ${d.title} in ${REMINDER_LEAD_MINUTES} min`
- L102 `Apps lock at ${formatTime(d.time!)} until it's done.`
- L114 `Still locked`
- L115 `You've got locking items open tonight — finish them to unlock your apps.`
- L126 `Emergency pass ended`
- L127 `Your apps are locked again — finish your locking items to unlock.`

### [src/lib/backup.ts](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/lib/backup.ts)

- L44 `That file doesn't look like a TaskLock backup.`
- L54 `tasklock-backup-${data.exportedAt.slice(0, 10)}.json`
- L70 `TaskLock Backup`
- L93 `No file selected.`
- L99 `Could not read that file.`

### [src/lib/purchases.ts](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/lib/purchases.ts)

- L40 `The App Store finished, but Premium didn't unlock. Tap Restore Purchases, or try again in a moment.`
- L75 `You appear to be offline. Check your connection and try again.`
- L77 `Purchases are turned off on this device (Settings › Screen Time › Content & Privacy Restrictions).`
- L79 `This plan isn't available right now. Please try again later.`
- L81 `This Apple Account already has TaskLock Premium. Tap Restore Purchases to unlock it here.`
- L83 `A purchase is already in progress. Please wait a moment.`
- L85 `The App Store ran into a problem. Please try again.`
- L87 `The purchase couldn't be completed. Please try again. (error ${code})`
- L99 `Your purchase is waiting for approval (for example Ask to Buy). Premium unlocks automatically once it's approved.`
- L115 `Premium restored.`
- L116 `No active TaskLock subscription was found for this Apple Account.`
- L123 `Purchases couldn't be restored. Please try again. (error ${code})`

### [src/lib/screenTimeAuth.ts](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/lib/screenTimeAuth.ts)

- L25 `Screen Time access wasn't allowed, so TaskLock can't block apps yet. Tap “Try again” to allow it — if no prompt appears, check Settings › Screen Time.`
- L28 `Apple requires a device passcode before granting Screen Time access. Set one in Settings › Face ID & Passcode, then try again.`
- L29 `Screen Time access is restricted on this device, for example by a parent or a device management profile.`
- L30 `Screen Time is already being managed by another app or by Family Sharing on this device.`
- L31 `Screen Time access needs you to be signed in to iCloud. Check Settings › [your name], then try again.`
- L32 `Couldn't reach Apple to confirm Screen Time access. Check your connection and try again.`
- L33 `Screen Time isn't available on this device right now. Please try again later.`
- L37 `Something went wrong while asking for Screen Time access. Please try again.`

### [src/lib/storeLogic.ts](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/lib/storeLogic.ts)

- L288 `Strict Mode is active — finish your locking tasks or wait until midnight.`

### [src/lib/subscriptionCopy.ts](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/lib/subscriptionCopy.ts)

- L53 `day`
- L54 `week`
- L55 `month`
- L56 `year`
- L61 `period`
- L62 `${count} ${name}${count === 1 ? '' : 's'}`
- L77 `period`
- L78 `per ${name}`
- L78 `per ${period.count} ${name}s`
- L83 `Subscription`
- L86 `Annual`
- L87 `Monthly`
- L88 `Weekly`
- L89 `Daily`
- L92 `Every ${countedUnits(period.count, period.unit)}`
- L104 `${product.priceString} ${cadence}`
- L113 `${billed}. Renews automatically until cancelled — manage or cancel anytime in your App Store settings.`
- L124 `${introSpan} free, then ${billed}`
- L125 `Free for ${introSpan}, then ${billed}. The subscription renews automatically until cancelled — cancel at least 24 hours before the trial ends to avoid being charged. Manage or cancel anytime in your App Store settings.`
- L137 `${intro.priceString} for ${introSpanTotal}, then ${billed}`
- L138 `${intro.priceString} for the first ${introSpanTotal}, then ${billed}. Renews automatically until cancelled — manage or cancel anytime in your App Store settings.`

### [src/lib/templates.ts](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/lib/templates.ts)

- L16 `Brush teeth`
- L16 `Every night · 9:00 PM · locking`
- L17 `Do laundry`
- L17 `Weekdays · locking`
- L18 `Read before bed`
- L18 `Every night · 10:00 PM · locking`
- L19 `Take vitamins`
- L19 `Every morning · 8:00 AM`
- L20 `Walk the dog`
- L20 `Every day`
- L44 `Brush your teeth before bed?`
- L44 `Brush teeth`
- L44 `Every night`
- L45 `Make your bed in the morning?`
- L45 `Make the bed`
- L45 `Every morning`
- L46 `Vitamins or meds to take?`
- L46 `Take vitamins`
- L46 `Every morning`
- L47 `Move your body during the day?`
- L47 `Exercise`
- L47 `Weekdays`
- L47 `17:30`
- L48 `A quick 10-minute tidy-up?`
- L48 `Tidy up`
- L48 `Every evening`
- L49 `Read before sleep?`
- L49 `Read before bed`
- L49 `Every night`
- L61 `Morning workout`
- L61 `Weekdays`
- L61 `#FF6B35`
- L62 `Meditate`
- L62 `Every day`
- L62 `#A78BFA`
- L63 `Drink water`
- L63 `Every day`
- L63 `#4F9EF8`
- L64 `No social media`
- L64 `Weekdays`
- L64 `#34D399`

## Existing web translation table

[Source and keys](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/src/lib/i18n.ts#L3). English is forced by `src/hooks/useStore.ts:93`. Bottom navigation, the To-Dos summary, and the Settings heading use this table. The other keys and all Turkish values are retained here for reference.

| Key | EN line | English | TR line | Turkish |
| --- | ---: | --- | ---: | --- |
| `tasks` | 6 | To-Dos | 68 | Görevler |
| `dailies` | 7 | Dailies | 69 | Günlükler |
| `habits` | 8 | Habits | 70 | Alışkanlıklar |
| `blocker` | 9 | Blocker | 71 | Engelleyici |
| `settings` | 10 | Settings | 72 | Ayarlar |
| `appsUnlocked` | 13 | Apps Unlocked | 75 | Uygulamalar Açık |
| `leftToUnlock` | 14 | left to unlock | 76 | kaldı |
| `tasksComplete` | 15 | tasks complete | 77 | görev tamamlandı |
| `addTask` | 16 | Add task | 78 | Görev ekle |
| `editTask` | 17 | Edit Task | 79 | Görevi Düzenle |
| `newTask` | 18 | New Task | 80 | Yeni Görev |
| `taskTitle` | 19 | Task title... | 81 | Görev adı... |
| `priority` | 20 | Priority | 82 | Öncelik |
| `low` | 21 | Low | 83 | Düşük |
| `med` | 22 | Med | 84 | Orta |
| `high` | 23 | High | 85 | Yüksek |
| `locksApps` | 24 | Locks apps until done | 86 | Bitene kadar uygulamaları kilitler |
| `save` | 25 | Save | 87 | Kaydet |
| `overdue` | 26 | Overdue | 88 | Gecikmiş |
| `moveAllToToday` | 27 | Move all to today | 89 | Hepsini bugüne taşı |
| `moveToToday` | 28 | Move to today | 90 | Bugüne taşı |
| `dailiesTitle` | 31 | Dailies | 93 | Günlükler |
| `dailiesSubtitle` | 32 | Routines and gates | 94 | Rutinler |
| `addDaily` | 33 | Add daily | 95 | Günlük ekle |
| `editDaily` | 34 | Edit Daily | 96 | Günlüğü Düzenle |
| `newDaily` | 35 | New Daily | 97 | Yeni Günlük |
| `dailyTitle` | 36 | Daily title... | 98 | Günlük adı... |
| `repeat` | 37 | Repeat | 99 | Tekrar |
| `everyday` | 38 | Everyday | 100 | Her gün |
| `weekdays` | 39 | Weekdays | 101 | Hafta içi |
| `weekends` | 40 | Weekends | 102 | Hafta sonu |
| `when` | 41 | When | 103 | Zaman |
| `anyTime` | 42 | Any time | 104 | Herhangi bir zaman |
| `morning` | 43 | Morning (Before 12 PM) | 105 | Sabah (12:00 öncesi) |
| `evening` | 44 | Evening (After 6 PM) | 106 | Akşam (18:00 sonrası) |
| `habitsTitle` | 47 | Habits | 109 | Alışkanlıklar |
| `habitsSubtitle` | 48 | Build good behaviors | 110 | İyi davranışlar edin |
| `addHabit` | 49 | Add habit | 111 | Alışkanlık ekle |
| `editHabit` | 50 | Edit Habit | 112 | Alışkanlığı Düzenle |
| `newHabit` | 51 | New Habit | 113 | Yeni Alışkanlık |
| `habitTitle` | 52 | Habit title... | 114 | Alışkanlık adı... |
| `blockerTitle` | 55 | Blocker | 117 | Engelleyici |
| `blockerSubtitle` | 56 | Focus on what matters | 118 | Önemli olana odaklan |
| `focusSession` | 57 | Focus Session | 119 | Odak Oturumu |
| `scheduledBlocks` | 58 | Scheduled Blocks | 120 | Zamanlanmış Bloklar |
| `settingsTitle` | 61 | Settings | 123 | Ayarlar |
| `settingsSubtitle` | 62 | Your data, your device | 124 | Verileriniz, cihazınız |
| `language` | 63 | Language | 125 | Dil |
| `autoBackup` | 64 | Auto Backup | 126 | Otomatik Yedek |

## iOS app and extensions

### [ios/App/App/Info.plist](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/ios/App/App/Info.plist)

- L10 `TaskLock`
- L28 `TaskLock uses the camera to scan barcodes that verify you completed a routine — like scanning your toothpaste to check off brushing your teeth.`

### [ios/App/ShieldConfig/Info.plist](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/ios/App/ShieldConfig/Info.plist)

- L8 `TaskLock Shield`

### [ios/App/TaskLockWidget/Info.plist](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/ios/App/TaskLockWidget/Info.plist)

- L8 `TaskLock Widget`

### [ios/App/TaskMonitor/Info.plist](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/ios/App/TaskMonitor/Info.plist)

- L8 `TaskLock Monitor`

### [ios/App/ShieldConfig/ShieldConfigurationProvider.swift](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/ios/App/ShieldConfig/ShieldConfigurationProvider.swift)

- L18 `Finish your locking tasks in TaskLock to unlock \(name).`
- L20 `Finish your locking tasks in TaskLock to unlock this app.`
- L27 `Locked by TaskLock`
- L29 `Back to Tasks`

### [ios/App/TaskLockWidget/TaskLockWidget.swift](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/ios/App/TaskLockWidget/TaskLockWidget.swift)

- L71 `1 item left`
- L71 `\(state.lockingLeft) items left`
- L72 `to unlock your apps`
- L75 `Unlocked`
- L75 `all locking items done`
- L77 `No locks today`
- L77 `enjoy your day`
- L80 `TaskLock`
- L80 `open the app to sync`
- L122 `Lock Status`
- L123 `How many locking items stand between you and your apps.`

### [ios/App/App/ScreenTimePlugin.swift](https://github.com/celikj/psychic-giggle/blob/0ae339a2138cbab4d8a1f450cf1ceaeafbc9b095/ios/App/App/ScreenTimePlugin.swift)

- L133 `Screen Time permission was not granted. Enable it in Settings › Screen Time. (\(error.localizedDescription))`
- L139 `Screen Time is unavailable on this platform.`
- L171 `Screen Time is unavailable on this platform.`
- L193 `Pick at least one app to block first.`
- L199 `Screen Time is unavailable on this platform.`
- L208 `Screen Time is unavailable on this platform.`
- L258 `Could not schedule the midnight re-lock. (\(error.localizedDescription))`
- L317 `Missing focus session id or endsAt.`
- L322 `Pick at least one app for focus sessions first.`

## Composition, dates, and external values

- `src/components/BlockerView.tsx:113–114,126–141,273,284` combines counts, a countdown, and emphasized text with JSX fragments. Translate “{done}/{total} to-dos done today,” “{done}/{total} locking,” “Emergency pass active — apps lock again in {time},” “Emergency pass — {minutes} min, once a day,” “Locked — finish {count} item(s) to unlock,” and the sentence beginning “Mark a to-do or daily as” as complete messages.
- `src/components/NotificationPrompt.tsx:42` composes “"{title}" locks your apps at {time}. TaskLock can nudge you 15 minutes before, so it isn't a surprise.”
- `src/components/FocusCard.tsx:21,78`, `src/components/HabitsView.tsx:203,267`, `src/components/ItemStatsModal.tsx:102–104`, `src/components/PaywallView.tsx:108–109,254`, `src/components/SettingsView.tsx:74,246,345`, and `src/components/TasksView.tsx:274,296` assemble times, counts, percentages, or version labels in JSX. Keep units and punctuation with the whole message.
- `src/components/CalendarStrip.tsx:50–54,91`, `src/components/ItemStatsModal.tsx:49`, and `src/components/TasksView.tsx:164–166,365` format dates in `en-US`. `src/components/MonthlyCalendarHeatmap.tsx:53` exposes the raw date as a tooltip. The schedules card displays stored start/end times at `src/components/ScheduledBlocksCard.tsx:87`.
- `src/components/BlockerView.tsx:50`, `src/components/DailiesView.tsx:32`, `src/components/NotificationPrompt.tsx:15`, `src/components/StarterSetup.tsx:17`, and `src/hooks/useNotifications.ts:29` format times with `en-US`. The Settings backup timestamp at `src/components/SettingsView.tsx:286` uses the runtime locale.
- `src/lib/subscriptionCopy.ts:102–139` interpolates RevenueCat/App Store price strings and billing periods. Preserve provider formatting in the price field and localize the surrounding terms. The mock prices above are web fixtures. Apple-controlled permission sheets, app/category picker labels, and StoreKit UI use OS/provider copy.
- User-entered titles, barcode values, and Apple-supplied app names remain data. Built-in template names are translatable at creation. Existing saved titles should retain their original values.
- The native bridge rejection strings above are candidate app-authored fallbacks. Screen Time authorization uses the JS messages in `src/lib/screenTimeAuth.ts`. Other bridge errors may only be logged. Swift `error.localizedDescription` and external backup errors can vary by provider.
- Recheck app and extension display names, permission text, and name-bearing messages against merged P1-07 before implementing P1-08b. App Store listing copy belongs to P2-07.
