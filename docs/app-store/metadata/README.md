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
- Don't promise a free plan and don't deny one: from 1.3 some new users have it
  and some don't ([`docs/paywall-test.md`](../../paywall-test.md)). Say that
  Premium has a free trial and that using the app may need Premium.
- Only claim what the shipping build does. Free-tier limits come from
  `TaskLockKit` (`TaskRules.freeLockingTasksPerDay`, `ItemRules.freeLockingDailies`,
  `ItemRules.freezesRemaining`); Premium features from the native paywall
  (`PaywallScreen.swift` / `PaywallModel.swift`).
- The app is called **Steadlock** (decision D6, 2026-12-12); the name under the
  icon comes from `AppBrand.displayName` and the `APP_DISPLAY_NAME` build
  setting. Bundle IDs and the App Group keep "tasklock".

## The store name (`name.txt`)

Store names are unique, so each locale proposes `Steadlock` plus a short descriptor (P2-07b). Ali chose "Steadlock" on 2026-12-12 after dropping "Hasp" and "Taskward" due to name overlap with other apps. Name availability must still be verified in App Store Connect. Where both parts do not fit in
30 characters, the locale keeps the app blocker part, and "habit" stays in its
keywords.

| Locale | `name.txt` | Characters |
| --- | --- | --- |
| en-US | App Blocker & Habit: Steadlock | 30 |
| tr | Steadlock: Uygulama Kilidi | 26 |
| de-DE | Steadlock: App-Blocker | 22 |
| es-ES | Steadlock: Bloqueo de Apps | 26 |
| fr-FR | Steadlock : Bloqueur d'apps | 27 |

From 1.2.0 the en-US name leads with the search phrases and ends with the brand
(Ali, 2026-12-22), so "App Blocker" survives where a search result cuts the
name short. The name under the icon stays Steadlock.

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

## Subtitles and keywords after the rename (2026-12-18)

Moving from "TaskLock" to "Steadlock" took "task" out of the name when 1.1
went live. Search impressions fell too, but not on that day: the marked drop in
App Store Connect came a day later, so the dates alone do not show what caused
it. The files below changed on 2026-12-18, and a subtitle or keyword change
reaches the store only with an approved version, so compare search numbers with
the day a version went live, not with the day a file changed. The subtitles carry
the searchable words, the to-do and focus side plus screen time, instead of a
slogan:

| Locale | `subtitle.txt` |
| --- | --- |
| en-US | To-Do Focus & Screen Time Lock |
| tr | Görev, Odak ve Ekran Süresi |
| de-DE | Fokus, To-dos & Bildschirmzeit |
| es-ES | Enfoque y tiempo de pantalla |
| fr-FR | Focus, tâches et temps d'écran |

The keyword fields dropped what the subtitles now hold, along with the weak
"social" and its translations ("sosyal", "redes", "réseaux"; tr also lost
"ders" to the byte limit), and added "phone", "limit" and "list" or "checklist" (in each
language), which combine with the name and subtitle into searches such as
"phone lock", "screen time limit" and "habit checklist".

## Names that target one US search (2026-12-22)

The US storefront also indexes eight other locales, whose names, subtitles and
keywords are in English. Their descriptions are the en-US text, except es-MX:
Apple does not index the description, and the app is in Spanish, so Latin
America reads its description and promotional text in Spanish.
Four of their names carry the exact phrase of a search whose first result
has few ratings, because on those searches apps with no ratings at all rank
near the top when the phrase is in their name:

| Locale | `name.txt` | US search |
| --- | --- | --- |
| ar-SA | Steadlock: Task Lock & Focus | task lock |
| zh-Hans | Steadlock: Lock In & Todo Lock | lock in, todo lock |
| vi | Steadlock: App Lock Timer | app lock timer |
| zh-Hant | Steadlock: Dopamine Detox | dopamine detox |

## Screenshots

The store screenshots are drawn in CI, not kept in the repo (never commit the
PNG files). `StoreScreenshotTests` (`ios/App/TaskLockTests/TaskLockKitTests.swift`)
draws five frames at the 6.9-inch display's size, 1320 × 2868 px, in light,
for en-US, tr, de-DE, es-ES and fr-FR: the Blocks, Today, Sleep and Stats
tabs and the block screen editor (P3-19), each under a short headline.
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
Blocks, Today and Sleep screens. Other accepted sizes, not drawn:
Duo 1398 × 2034 and the two landscape ones; header 5244 × 2950.

Ali uploads them by hand; the metadata workflow does not touch screenshots.

## German and French keywords for 1.3.0 (2026-12-30)

"konzentration" replaces "limit" and "liste" in de-DE, and "concentration"
replaces "limite" and "liste" in fr-FR. People search for these words on their
own, and neither was in the name, subtitle or keyword field. The other locales
keep their limit and list words.

## Turkish and US search fields for 1.3.0 (2026-12-30)

"Uygulama", the word for app, was in none of the Turkish search fields. The
name now reads "Uygulama Kilidi" (app lock), the subtitle holds "Ekran Süresi",
which is Apple's own Turkish name for Screen Time, and "engelleyici" moved to
the keywords in place of "ev işleri".

Four words named something the app does not have, or another app: "coldturkey"
(es-MX keywords), "grayscale" (zh-Hant keywords), "Dumb Phone Mode" (zh-Hant
subtitle) and "Pomodoro" (ru subtitle). "mindless", "intentional", "Digital
Minimalism" and "Deep Work Sessions" replace them.
