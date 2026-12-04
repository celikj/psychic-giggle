# User-facing string inventory

File links and line numbers refer to main at `e6d20f804c7204771e001d94e4e588773fce4930`. In each message, `{appName}` stands for the display name supplied by the app. It is never translated.

The inventory includes app-authored copy, accessibility and tooltip text, OS-facing resource strings, and dynamic message variants. Code spans show current text and substitutions. Composition notes identify messages split across JSX tags and expressions. Icons, internal IDs and state values, CSS, telemetry, logs, test fixtures, and third-party copy are outside the translation inventory.

## React and web-layer copy

### [src/main.tsx](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/main.tsx)

- L11 Browser tab title: `{appName}` (never translated), assigned by `document.title = APP_DISPLAY_NAME`.

### [src/lib/appName.ts](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/lib/appName.ts)

- L19 `TaskLock` is the current value of `{appName}`.
- L22 `{appName} Premium` is the paid plan’s display name.

### [src/App.tsx](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/App.tsx)

- L50 `Found an existing {appName} backup in iCloud! Would you like to restore it?`
- L57 `That backup couldn't be restored, so {appName} will start fresh.`
- L305 `Apps Unlocked!`
- L306 `All locking tasks done`
- L324 `Deleted ${pd.item.title || 'item'}`

### [src/components/BarcodeScanner.tsx](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/components/BarcodeScanner.tsx)

- L117 `Close scanner`
- L140 `That's not the registered code — find the right item.`
- L146 `Camera unavailable`
- L148 `Allow camera access in Settings, or type the code printed on the item below.`
- L161 `Type the code on the item…`
- L169 `OK`
- L177 `Enter code manually`

### [src/components/BlockerView.tsx](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/components/BlockerView.tsx)

- L84 `Apps Unlocked`
- L84 `Apps Locked`
- L88 `Finish ${lockingLeft} item${lockingLeft !== 1 ? 's' : ''} to unlock`
- L90 `Apps lock again at ${formatGateTime(store.nextGate.time!)} — ${store.nextGate.title}`
- L92 `Great job! Your apps are open.`
- L93 `No locking items today — add a locking to-do or daily`
- L101 `Progress toward unlock`
- L102 `%`
- L114 `to-dos done today`
- L115 `locking`
- L127 `Emergency pass active — apps lock again in`
- L134 `Emergency pass used today — back tomorrow.`
- L142 `Emergency pass —`
- L142 `min, once a day`
- L152 `Locking items today`
- L183 `App Blocker`
- L184 `Blocks real apps with Apple Screen Time`
- L193 `Allow Screen Time access, then pick the apps you want locked while tasks are pending.`
- L205 `Try again`
- L205 `Allow Screen Time access`
- L208 `Apple keeps your app usage on this iPhone — {appName} never sees which apps you use or for how long.`
- L227 `${st.status.selectionCount} app${st.status.selectionCount !== 1 ? 's' : ''} & categories selected`
- L228 `Choose apps to block`
- L232 `Change`
- L232 `Pick`
- L240 `Lock until tasks done`
- L243 `Off`
- L245 `Selected apps are locked right now`
- L246 `Unlocked — all tasks done`
- L261 `Lock until tasks done`
- L274 `Locked — finish`
- L274 `item`
- L274 `to unlock`
- L275 `Unlocked`
- L285 `Mark a to-do or daily as`
- L285 `Locking`
- L285 `, and your chosen apps stay blocked until it's done. Timed dailies lock from their start time.`
- L295 `Real app blocking runs on iPhone`
- L297 `In the iOS app you pick apps with Apple's own Screen Time picker, and they're blocked system-wide until your locking tasks are done.`
- L316 `Advanced`
- L341 `Strict Mode`
- L344 `Active — controls locked until tasks done`
- L346 `Armed — activates when locking items are pending`
- L347 `Prevents disabling the blocker or deleting locking tasks`
- L368 `Strict Mode`
- L379 `Blocker controls are locked until all locking items are done`
- L394 `Enable Strict Mode?`
- L397 `While locking items are pending, you won't be able to:`
- L399 `Turn off the app blocker`
- L400 `Delete locking tasks`
- L401 `Remove the locking flag from items`
- L403 `This resets at midnight.`
- L406 `Enable`
- L416 `Use your emergency pass?`
- L417 `Unlocks your apps for ${store.emergencyPassMinutes} minutes. You get one pass per day.`
- L418 `Unlock`

### [src/components/BottomNav.tsx](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/components/BottomNav.tsx)

- L36 `${label}, ${lockingLeft} locking item${lockingLeft === 1 ? '' : 's'} left`

### [src/components/CalendarStrip.tsx](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/components/CalendarStrip.tsx)

- L13 `Su`
- L13 `Mo`
- L13 `Tu`
- L13 `We`
- L13 `Th`
- L13 `Fr`
- L13 `Sa`
- L69 `Back to today`

### [src/components/ConfirmDeleteButton.tsx](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/components/ConfirmDeleteButton.tsx)

- L17 `Strict Mode is active — you can't delete a locking item until your tasks are done or midnight.`
- L21 `This is locking your apps right now — deleting it unlocks them without finishing it. Delete anyway?`

### [src/components/ConfirmSheet.tsx](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/components/ConfirmSheet.tsx)

- L16 `Cancel`

### [src/components/DailiesView.tsx](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/components/DailiesView.tsx)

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

### [src/components/ErrorBoundary.tsx](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/components/ErrorBoundary.tsx)

- L33 `Clear all {appName} data and reload? Your tasks and habits will be lost.`
- L45 `Something went wrong`
- L47 `{appName} hit an unexpected error. Reloading usually fixes it — your data is saved on this device.`
- L53 `Reload App`
- L59 `Still broken? Clear data & reload`

### [src/components/FocusCard.tsx](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/components/FocusCard.tsx)

- L21 `${m.toString().padStart(2, '0')}:${s.toString().padStart(2, '0')}`
- L31 `Focus Session`
- L32 `Lock distractions for a set time`
- L45 `Choose focus apps`
- L49 `Pick`
- L72 `Choose your focus apps first — nothing would be blocked yet.`
- L78 `min`
- L95 `Cancel`

### [src/components/HabitsView.tsx](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/components/HabitsView.tsx)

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

### [src/components/ItemStatsModal.tsx](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/components/ItemStatsModal.tsx)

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

### [src/components/MonthlyCalendarHeatmap.tsx](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/components/MonthlyCalendarHeatmap.tsx)

- L4 Weekday labels in Sunday-first order: `S`, `M`, `T`, `W`, `T`, `F`, `S`

### [src/components/NotificationPrompt.tsx](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/components/NotificationPrompt.tsx)

- L41 `Get a heads-up?`
- L43 `" locks your apps at`
- L43 `. {appName} can nudge you 15 minutes before, so it isn't a surprise.`
- L51 `Not now`
- L57 `Remind me`

### [src/components/Onboarding.tsx](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/components/Onboarding.tsx)

- L29 `Welcome to {appName}`
- L30 `Distracting apps stay locked until your important tasks are done — enforced by Apple Screen Time, not a timer you can just dismiss.`
- L36 `Mark what matters as Locking`
- L37 `Any to-do or daily routine can be Locking. While one is unfinished, the apps you choose stay blocked. Timed routines lock from their start time — like brushing your teeth at 9:30 PM.`
- L43 `Prove It`
- L44 `Attach a barcode to a daily — like the one on your toothpaste. {appName} only lets you check it off after you scan that code. No cheating from the couch.`
- L90 `Skip`
- L107 `Next`
- L148 `Go to step ${i + 1} of ${STEP_NAMES.length}`
- L189 `Real App Blocking`
- L190 `On iPhone, {appName} uses Apple Screen Time to block real apps system-wide. In the browser, the Blocker tab shows your lock status.`
- L191 `Get Started`
- L194 `You're all set`
- L195 `${selected} app${selected === 1 ? '' : 's'} & categor${selected === 1 ? 'y' : 'ies'} selected. They'll lock whenever a locking task is open — and unlock the moment it's done.`
- L196 `Get Started`
- L199 `Choose apps to lock`
- L200 `Pick the apps that pull you away most — social, video, games. You can change them anytime on the Blocker tab.`
- L201 `Choose apps`
- L203 `Turn on app blocking`
- L204 `{appName} uses Apple Screen Time to lock apps system-wide. Apple will ask you to allow access.`
- L205 `Try again`
- L205 `Allow Screen Time access`
- L221 `{appName} never sees which apps you use, or for how long.`
- L222 `You pick exactly which apps get locked.`
- L223 `Your tasks and routines stay on this iPhone.`
- L249 `Set up later`

### [src/components/PaywallView.tsx](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/components/PaywallView.tsx)

- L95 `Close`
- L112 `{appName} Premium`
- L118 `Free tier is limited to:`
- L121 `Max`
- L121 `locking To-Dos per day`
- L122 `Max`
- L122 `locking Dailies total`
- L128 `Keep your apps locked behind every task that matters — not just one a day.`
- L136 `Unlimited locking to-dos`
- L136 `Free: ${LIMITS.FREE_LOCKING_TASKS_PER_DAY} a day`
- L137 `Unlimited locking routines`
- L137 `Free: ${LIMITS.FREE_LOCKING_DAILIES}`
- L138 `Full stats history`
- L138 `Browse every past month`
- L139 `3 streak freezes a month`
- L139 `Free: 1`
- L140 `Support indie development`
- L153 `Subscribe ${copy.planName}: ${copy.terms}`
- L173 `Best Value`
- L202 `Loading plans…`
- L206 `Packages are not available at this moment. Please check your App Store connection.`
- L219 `Try again`
- L224 `Unlock (Web Mock)`
- L231 `Waiting for the App Store…`
- L259 `Restoring…`
- L259 `Restore Purchases`
- L277 `Subscriptions renew automatically until cancelled. Manage or cancel anytime in your App Store account settings.`
- L287 `Privacy Policy`
- L293 `Terms of Use`

### [src/components/ScheduledBlocksCard.tsx](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/components/ScheduledBlocksCard.tsx)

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

### [src/components/SettingsView.tsx](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/components/SettingsView.tsx)

- L23 Weekday labels in Sunday-first order: `S`, `M`, `T`, `W`, `T`, `F`, `S`
- L32 `Completions per day this week: ${stats.days.map(d => d.total).join(', ')}`
- L44 `${Math.max(8, (d.total / max) * 100)}%`
- L66 `Done this week`
- L73 `Best streak`
- L78 `/7`
- L80 `Active days`
- L161 `Could not export your data. Try again.`
- L168 `Importing a backup replaces all current tasks, dailies, and habits on this device. Continue?`
- L175 `Could not import that file.`
- L181 `Available in the iPhone app`
- L183 `Blocked — enable in Settings › Notifications`
- L185 `Heads-up before timed lockouts, and a nudge if still open by evening`
- L186 `Off`
- L197 `Subscription`
- L203 `{appName} Premium`
- L204 `Active — unlimited locking tasks and routines`
- L211 `Manage subscription`
- L217 `Upgrade to {appName} Premium`
- L225 `Upgrade to Premium`
- L227 `Unlimited locking to-dos and dailies, plus 3 streak freezes a month`
- L235 `This Week`
- L238 `Streak Insurance`
- L243 `Streak Freezes`
- L244 `Automatically rescues a missed day`
- L252 `Remaining`
- L256 `Block Screen`
- L259 `Getting Started`
- L262 `Replay the intro`
- L263 `See the welcome walkthrough again`
- L264 `Replay the intro`
- L268 `Notifications`
- L271 `Reminders`
- L282 `Backup`
- L288 `Auto Backup`
- L291 `Runs automatically in the iPhone app`
- L293 `Last saved: ${new Date(store.lastBackup).toLocaleString([], { dateStyle: 'short', timeStyle: 'short' })}`
- L294 `Waiting for first save…`
- L297 `iCloud`
- L302 `Export data`
- L303 `Save a JSON backup of everything`
- L309 `Import data`
- L310 `Restore tasks, dailies, and habits from a backup`
- L316 `About`
- L320 `Your data stays on this device`
- L326 `Tasks, dailies, habits, and streaks are stored only on your device and are never uploaded. Exporting a backup is the only way they leave it — and only when you choose to.`
- L330 `To improve {appName}, the app sends anonymous usage events (like “a task was completed”). They never include what you type, which apps you block, or who you are.`
- L340 `Privacy Policy`
- L346 `Terms of Use`
- L351 `{appName}`
- L352 `v`

### [src/components/ShieldSettingsCard.tsx](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/components/ShieldSettingsCard.tsx)

- L55 `A new line every day`
- L62 `Block screen preview, ${theme.name} theme`
- L69 `2 locking items left`
- L70 `Next up: 🦷 Brush teeth`
- L76 `Close app`
- L83 `Color`
- L86 `Block screen color`
- L95 `${t.name} (Premium)`
- L110 `${t.name}`
- L122 `Your message`
- L135 `Shown instead of the daily line`
- L136 `Block screen message`
- L146 `Save`
- L151 `Leave empty for a new line every day.`
- L152 `${Array.from(draft).length}/${SHIELD_MESSAGE_MAX}`
- L158 `Write your own block screen message (Premium)`
- L161 `Write your own message`
- L173 `Premium`

### [src/components/StarterSetup.tsx](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/components/StarterSetup.tsx)

- L74 `Build your routine`
- L77 `A few quick questions — tap the ones that sound like you, tweak the times, and they become your dailies. You can change everything later.`
- L90 Accessibility label: the selected question from `src/lib/templates.ts`.
- L117 `Locking needs Premium`
- L121 `Locks apps from {time}`
- L131 `Time for ${q.title}`
- L156 `Pick at least one`
- L157 `Add ${selected.size} dail${selected.size === 1 ? 'y' : 'ies'}`
- L163 `Skip for now`

### [src/components/TasksView.tsx](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/components/TasksView.tsx)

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

### [src/components/UndoToast.tsx](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/components/UndoToast.tsx)

- L52 `Undo: ${message}`
- L56 `UNDO`

### [src/hooks/useMonetization.ts](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/hooks/useMonetization.ts)

- L52 `{appName} Premium`
- L53 `Unlimited locking tasks and routines`
- L54 `$29.99`
- L59 `$0.00`
- L71 `{appName} Premium`
- L72 `Unlimited locking tasks and routines`
- L73 `$4.99`
- L216 `Offering "${current.identifier}" is configured but returned no purchasable products — check the products are attached to it and fetchable from App Store Connect.`
- L217 `RevenueCat has no current offering configured for this app.` Both diagnostics appear in the paywall when plans fail to load.
- L318 `The App Store isn't reachable right now. Please try again in a moment.`
- L348 `Premium restored.`
- L353 `The App Store isn't reachable right now. Please try again in a moment.`

### [src/hooks/useNotifications.ts](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/hooks/useNotifications.ts)

- L101 `${d.emoji} ${d.title} in ${REMINDER_LEAD_MINUTES} min`
- L102 `Apps lock at ${formatTime(d.time!)} until it's done.`
- L114 `Still locked`
- L115 `You've got locking items open tonight — finish them to unlock your apps.`
- L126 `Emergency pass ended`
- L127 `Your apps are locked again — finish your locking items to unlock.`

### [src/lib/backup.ts](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/lib/backup.ts)

- L45 `That file doesn't look like a {appName} backup.`
- L55 `tasklock-backup-${data.exportedAt.slice(0, 10)}.json`
- L71 `{appName} Backup`
- L94 `No file selected.`
- L100 `Could not read that file.`

### [src/lib/purchases.ts](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/lib/purchases.ts)

- L42 `The App Store finished, but Premium didn't unlock. Tap Restore Purchases, or try again in a moment.`
- L77 `You appear to be offline. Check your connection and try again.`
- L79 `Purchases are turned off on this device (Settings › Screen Time › Content & Privacy Restrictions).`
- L81 `This plan isn't available right now. Please try again later.`
- L83 `This Apple Account already has {appName} Premium. Tap Restore Purchases to unlock it here.`
- L85 `A purchase is already in progress. Please wait a moment.`
- L87 `The App Store ran into a problem. Please try again.`
- L89 `The purchase couldn't be completed. Please try again. (error ${code})`
- L101 `Your purchase is waiting for approval (for example Ask to Buy). Premium unlocks automatically once it's approved.`
- L117 `Premium restored.`
- L118 `No active {appName} subscription was found for this Apple Account.`
- L125 `Purchases couldn't be restored. Please try again. (error ${code})`

### [src/lib/screenTimeAuth.ts](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/lib/screenTimeAuth.ts)

- L49 `Screen Time access wasn't allowed, so {appName} can't block apps yet. Tap “Try again” to allow it — if no prompt appears, check Settings › Screen Time.`
- L52 `Apple requires a device passcode before granting Screen Time access. Set one in Settings › Face ID & Passcode, then try again.`
- L55 `Screen Time hasn't authorized {appName} on this device. Tap “Try again”, or check Settings › Screen Time.`
- L56 `Screen Time access is restricted on this device, for example by a parent or a device management profile.`
- L57 `Screen Time is already being managed by another app or by Family Sharing on this device.`
- L58 `Screen Time access needs you to be signed in to iCloud. Check Settings › [your name], then try again.`
- L59 `Couldn't reach Apple to confirm Screen Time access. Check your connection and try again.`
- L60 `Screen Time isn't available on this device right now. Please try again later.`
- L64 `Something went wrong while asking for Screen Time access. Please try again.`

### [src/lib/shieldThemes.ts](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/lib/shieldThemes.ts)

- L30 `Ember`
- L31 `Ocean`
- L32 `Forest`
- L33 `Dusk`
- L34 `Mono`

### [src/lib/storeLogic.ts](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/lib/storeLogic.ts)

- L288 `Strict Mode is active — finish your locking tasks or wait until midnight.`

### [src/lib/subscriptionCopy.ts](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/lib/subscriptionCopy.ts)

- L60 `day`
- L61 `week`
- L62 `month`
- L63 `year`
- L68 `period`
- L69 `${count} ${name}${count === 1 ? '' : 's'}`
- L84 `period`
- L85 `per ${name}`
- L85 `per ${period.count} ${name}s`
- L90 `Subscription`
- L93 `Annual`
- L94 `Monthly`
- L95 `Weekly`
- L96 `Daily`
- L99 `Every ${countedUnits(period.count, period.unit)}`
- L116 `${product.priceString} ${cadence}`
- L125 `${billed}. Renews automatically until cancelled — manage or cancel anytime in your App Store settings.`
- L136 `${introSpan} free, then ${billed}`
- L137 `Free for ${introSpan}, then ${billed}. The subscription renews automatically until cancelled — cancel at least 24 hours before the trial ends to avoid being charged. Manage or cancel anytime in your App Store settings.`
- L149 `${intro.priceString} for ${introSpanTotal}, then ${billed}`
- L150 `${intro.priceString} for the first ${introSpanTotal}, then ${billed}. Renews automatically until cancelled — manage or cancel anytime in your App Store settings.`

### [src/lib/templates.ts](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/lib/templates.ts)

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
- L48 `A quick 10-minute tidy-up?`
- L48 `Tidy up`
- L48 `Every evening`
- L49 `Read before sleep?`
- L49 `Read before bed`
- L49 `Every night`
- L61 `Morning workout`
- L61 `Weekdays`
- L62 `Meditate`
- L62 `Every day`
- L63 `Drink water`
- L63 `Every day`
- L64 `No social media`
- L64 `Weekdays`

## Existing web translation table

[Source and keys](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/src/lib/i18n.ts#L3). English is forced by `src/hooks/useStore.ts:93`. Bottom navigation, the To-Dos summary, and the Settings heading use this table. The other keys and all Turkish values are retained here for reference.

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

Two subtitles in the table above address the reader in a full sentence. For P1-08b, use formal address in `habitsSubtitle` (“İyi alışkanlıklar edinin”) and `blockerSubtitle` (“Sizin için önemli olana odaklanın”).

## iOS app and extensions

### [ios/App/Shared/TaskLockShared.swift](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/ios/App/Shared/TaskLockShared.swift)

- L20 `TaskLock` is the native value of `{appName}`. The Info.plist entries below read the same name from the Xcode build setting `APP_DISPLAY_NAME`.

### [ios/App/App/Info.plist](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/ios/App/App/Info.plist)

- L10 `{appName}`
- L28 `{appName} uses the camera to scan barcodes that verify you completed a routine — like scanning your toothpaste to check off brushing your teeth.`

### [ios/App/ShieldConfig/Info.plist](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/ios/App/ShieldConfig/Info.plist)

- L8 `{appName} Shield`

### [ios/App/TaskLockWidget/Info.plist](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/ios/App/TaskLockWidget/Info.plist)

- L8 `{appName} Widget`

### [ios/App/TaskMonitor/Info.plist](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/ios/App/TaskMonitor/Info.plist)

- L8 `{appName} Monitor`

### [ios/App/ShieldConfig/Localizable.xcstrings](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/ios/App/ShieldConfig/Localizable.xcstrings)

The shield uses these English catalog values. The 24 numbered keys supply the rotating daily line. The shield formats the remaining duration and end time for the device locale. User-entered item titles, schedule labels, and custom messages retain their original text. Keep the format arguments and each plural category when translating.

| Key | Variant | English |
| --- | --- | --- |
| `shield.alsoOpen` | one | `%lld locking item is still open, too.` |
| `shield.alsoOpen` | other | `%lld locking items are still open, too.` |
| `shield.button.close` | — | `Close app` |
| `shield.focus.left` | — | `%1$@ left · ends at %2$@` |
| `shield.focus.title` | — | `Focus session` |
| `shield.generic.subtitle` | — | `Open %@ to see what's left.` |
| `shield.generic.title` | — | `Locked by %@` |
| `shield.line.01` | — | `This app will still be here later.` |
| `shield.line.02` | — | `Future you is already grateful.` |
| `shield.line.03` | — | `Nothing new happened here in the last ten minutes.` |
| `shield.line.04` | — | `Your attention is worth protecting.` |
| `shield.line.05` | — | `Small steps still move you forward.` |
| `shield.line.06` | — | `The feed is endless. Your day isn't.` |
| `shield.line.07` | — | `Take a breath. Then do the next thing.` |
| `shield.line.08` | — | `You set this lock for a reason. Trust that version of you.` |
| `shield.line.09` | — | `Five focused minutes beat an hour of scrolling.` |
| `shield.line.10` | — | `Done feels better than scrolled.` |
| `shield.line.11` | — | `Start small. Start now.` |
| `shield.line.12` | — | `A quiet phone leaves room for real progress.` |
| `shield.line.13` | — | `The best part of your day isn't in this app.` |
| `shield.line.14` | — | `You're closer than you think.` |
| `shield.line.15` | — | `Tiny progress is still progress.` |
| `shield.line.16` | — | `Notifications can wait. You're busy.` |
| `shield.line.17` | — | `Make the next ten minutes count.` |
| `shield.line.18` | — | `Look up. Something real is happening.` |
| `shield.line.19` | — | `Boredom is where good ideas start.` |
| `shield.line.20` | — | `Finish first. Scroll later, guilt-free.` |
| `shield.line.21` | — | `One thing at a time is plenty.` |
| `shield.line.22` | — | `Your goals didn't go anywhere. Neither did this app.` |
| `shield.line.23` | — | `Momentum is built, not found.` |
| `shield.line.24` | — | `Today's list is shorter than it looks.` |
| `shield.schedule.title` | — | `Scheduled block` |
| `shield.schedule.until` | — | `Locked until %@` |
| `shield.schedule.untilNamed` | — | `%1$@ · until %2$@` |
| `shield.streak` | one | `🔥 %lld-day streak. Keep it going.` |
| `shield.streak` | other | `🔥 %lld-day streak. Keep it going.` |
| `shield.strict.remaining` | one | `%lld locking item left. No shortcuts today.` |
| `shield.strict.remaining` | other | `%lld locking items left. No shortcuts today.` |
| `shield.strict.title` | — | `Strict Mode is on` |
| `shield.tasks.how` | — | `Finish your list in %@ to unlock your apps.` |
| `shield.tasks.howApp` | — | `Finish your list in %1$@ to unlock %2$@.` |
| `shield.tasks.next` | — | `Next up: %@` |
| `shield.tasks.title` | one | `%lld locking item left` |
| `shield.tasks.title` | other | `%lld locking items left` |

### [ios/App/TaskLockWidget/TaskLockWidget.swift](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/ios/App/TaskLockWidget/TaskLockWidget.swift)

- L71 `1 item left`
- L71 `\(state.lockingLeft) items left`
- L72 `to unlock your apps`
- L75 `Unlocked`
- L75 `all locking items done`
- L77 `No locks today`
- L77 `enjoy your day`
- L80 `{appName}`
- L80 `open the app to sync`
- L109 `Lock Status`
- L110 `How many locking items stand between you and your apps.`

### [ios/App/App/ScreenTimePlugin.swift](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/ios/App/App/ScreenTimePlugin.swift)

- L153 `Screen Time permission was not granted. Enable it in Settings › Screen Time. (\(error.localizedDescription))`
- L159 `Screen Time is unavailable on this platform.`
- L212 `Screen Time is unavailable on this platform.`
- L233 `Screen Time is unavailable on this platform.`
- L246 `Screen Time is unavailable on this platform.`
- L314 `Could not schedule the midnight re-lock. (\(error.localizedDescription))`
- L373 `Missing focus session id or endsAt.`
- L378 `Pick at least one app for focus sessions first.`
- L537 `Choose Apps`
- L541 `Cancel`
- L544 `Done`

### [ios/App/App/ShieldStateBridge.swift](https://github.com/celikj/psychic-giggle/blob/e6d20f804c7204771e001d94e4e588773fce4930/ios/App/App/ShieldStateBridge.swift)

- L15 `Missing shield snapshot.`
- L21 `Shield snapshot could not be read or stored.`

## Composition, dates, and external values

- `src/components/BlockerView.tsx:114–115,127–142,274,285` combines counts, a countdown, and emphasized text with JSX fragments. Translate “{done}/{total} to-dos done today,” “{done}/{total} locking,” “Emergency pass active — apps lock again in {time},” “Emergency pass — {minutes} min, once a day,” “Locked — finish {count} item(s) to unlock,” and the sentence beginning “Mark a to-do or daily as” as complete messages.
- `src/components/NotificationPrompt.tsx:43` composes “"{title}" locks your apps at {time}. {appName} can nudge you 15 minutes before, so it isn't a surprise.”
- `src/components/FocusCard.tsx:21,78`, `src/components/HabitsView.tsx:203,267`, `src/components/ItemStatsModal.tsx:102–104`, `src/components/PaywallView.tsx:121–122,271`, `src/components/SettingsView.tsx:78,250,352`, and `src/components/TasksView.tsx:274,296` assemble times, counts, percentages, or version labels in JSX. Keep units and punctuation with the whole message.
- `src/components/CalendarStrip.tsx:50–54,91`, `src/components/ItemStatsModal.tsx:49`, and `src/components/TasksView.tsx:164–166,365` format dates in `en-US`. `src/components/MonthlyCalendarHeatmap.tsx:53` exposes the raw date as a tooltip. The schedules card displays stored start/end times at `src/components/ScheduledBlocksCard.tsx:87`.
- `src/components/BlockerView.tsx:51`, `src/components/DailiesView.tsx:32`, `src/components/NotificationPrompt.tsx:16`, `src/components/StarterSetup.tsx:20`, and `src/hooks/useNotifications.ts:29` format times with `en-US`. The Settings backup timestamp at `src/components/SettingsView.tsx:293` uses the runtime locale.
- `src/lib/subscriptionCopy.ts:114–151` interpolates RevenueCat/App Store price strings and billing periods. Preserve provider formatting in the price field and localize the surrounding terms. Introductory terms appear only for confirmed eligible products. The mock prices above are web fixtures. Apple-controlled permission sheets, app/category picker labels, and StoreKit UI use OS/provider copy.
- User-entered titles, barcode values, and Apple-supplied app names remain data. Built-in template names are translatable at creation. Existing saved titles should retain their original values.
- The native bridge rejection strings above are candidate app-authored fallbacks. Screen Time authorization uses the JS messages in `src/lib/screenTimeAuth.ts`. Other bridge errors may only be logged. Swift `error.localizedDescription` and external backup errors can vary by provider.
- App Store listing copy belongs to P2-07.
