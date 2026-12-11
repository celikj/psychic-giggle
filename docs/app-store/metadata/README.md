# App Store metadata

Source of truth for the App Store product page text, one folder per locale
(`en-US`, `tr`, `de-DE`, `es-ES`, `fr-FR` — the four translations were drafted
in P3-08; they follow the en-US wording and the app's own in-app terminology).
File names follow the
fastlane `deliver` layout. `npm run check:metadata` validates them (CI runs it),
and Ali uploads them with the manual **App Store metadata** workflow: run it
in `preview` mode first to see the diff against App Store Connect, then in
`upload` mode. It never submits for review.

| File | Limit | Indexed for search | Changes need a new version |
| --- | --- | --- | --- |
| `name.txt` | 30 | yes | app-level: set with the next version Apple approves |
| `subtitle.txt` | 30 | yes | yes |
| `keywords.txt` | 100 **bytes** (UTF-8: "ç", "ü", "ğ" take two), comma-separated, no spaces after commas | yes | yes |
| `promotional_text.txt` | 170 | no | no, editable any time |
| `description.txt` | 4000 | no (conversion copy) | yes |
| `support_url.txt`, `privacy_url.txt` | one https URL | no | support: no; privacy: app-level |

Rules:
- Original wording only. Never reuse another app's text or section structure
  (AGENTS.md rule 7). The en-US copy was rewritten from scratch in Dec 2026.
- Keywords must not repeat words already in the app name or subtitle, and must
  not contain other apps' or companies' names.
- Only claim what the shipping build does. Free-tier limits come from
  `TaskLockKit` (`TaskRules.freeLockingTasksPerDay`, `ItemRules.freeLockingDailies`,
  `ItemRules.freezesRemaining`); Premium features from the native paywall
  (`PaywallScreen.swift` / `PaywallModel.swift`).
- The app is called **Taskward** (decision D6, 2026-12-11); the name under the
  icon comes from `AppBrand.displayName` and the `APP_DISPLAY_NAME` build
  setting. Bundle IDs and the App Group keep "tasklock".

## The store name (`name.txt`)

The bare name "Taskward" may already be taken as an App Store name, and store
names are unique, so each locale proposes `Taskward` plus a short descriptor
(P2-07b). Ali chose "Taskward: Habit & App Blocker" on 2026-12-11 ("Hasp" before
it was refused in one locale as already taken). Where both parts do not fit in
30 characters, the locale keeps the app blocker part, and "habit" stays in its
keywords.

| Locale | `name.txt` | Characters |
| --- | --- | --- |
| en-US | Taskward: Habit & App Blocker | 29 |
| tr | Taskward: Uygulama Engelleyici | 30 |
| de-DE | Taskward: App-Blocker | 21 |
| es-ES | Taskward: Bloqueo de Apps | 25 |
| fr-FR | Taskward : Bloqueur d'apps | 26 |

The upload workflow hands each locale folder to fastlane `deliver`, which
reads `name.txt` as the localized app name (App Store Connect's App
Information), so the names go up with the rest of the text; `preview` mode
shows them in its diff first. App Store Connect accepts a name change only
while a version is editable, and refuses a name another app already has: if
the upload fails on `name`, change the file (or set the name by hand in
App Store Connect › App Information) and run it again.

The subtitles no longer repeat a word the name now holds ("Tasks", "Görev",
"Aufgaben", "tareas"), and the French keyword "tâches" made way for "écran",
because Apple already indexes the name's words. The es-ES and fr-FR keyword
fields were over 100 bytes (101 and 103), so "desintoxicación" became
"detox" and "concentration" became "focus"; the check counts bytes since.

## Screenshots

The store screenshots are drawn in CI, not kept in the repo (never commit the
PNG files). `StoreScreenshotTests` (`ios/App/TaskLockTests/TaskLockKitTests.swift`)
draws five frames at the 6.9-inch display's size, 1320 × 2868 px, in light,
for en-US, tr, de-DE, es-ES and fr-FR: the Blocker, Dailies, Habits,
Settings › This Week and the block screen editor, each under a short headline.
The screens are the kit's own, with the app's strings in that language; the
headlines live in the test file (`StoreLocale`), not in the String Catalog,
and follow the rules above (original wording, only what the build does).
To-Dos, onboarding and the paywall live in the App target, which cannot run
on a simulator, so they are not in the set.

To produce the set, either:

- push any branch as `screenshots/<anything>`
  (`git push origin <branch>:screenshots/<name>`), or
- run the **Screenshots** workflow by hand (Actions › Screenshots › Run
  workflow) and pick `store` (or `all`).

When the run finishes, download the `store-screenshots` artifact from the
run's summary page. It holds three sets, each in five locales:

| Set | Files | Size (px) | Where Ali uploads it in App Store Connect |
| --- | --- | --- | --- |
| iPhone 6.9" | `<locale>/<n>-<name>.png` | 1320 × 2868 | the version › Previews and Screenshots › the locale › 6.9" Display |
| iPhone Duo | `duo/<locale>/<n>-<name>.png` | 2007 × 2853 (portrait) | the version › Previews and Screenshots › the locale › iPhone Duo |
| Product page header | `header/<locale>.png` | 3840 × 1646 | Product Page › header, per locale |

The frames are numbered in the order they go on the product page; the Duo
set has the same five frames and headlines, laid out for its wider canvas
(the app drawn 640 pt wide in a generic rounded frame, since the device's
point size is not known). The header puts frame 1's headline beside the
Blocker, Dailies and Habits screens. Other accepted sizes, not drawn:
Duo 1398 × 2034 and the two landscape ones; header 5244 × 2950.

Ali uploads them by hand; the metadata workflow does not touch screenshots.
