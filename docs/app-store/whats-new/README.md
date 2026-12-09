# What's New drafts

Drafts of Apple's "What's New" text for the next release, one file per locale,
for Ali to paste into App Store Connect (or to hand to the metadata upload
after a check). File names follow the metadata's locale folders (`en-US`,
`tr`, `de-DE`, `es-ES`, `fr-FR`); each `.txt` opens with the rename line, then a short intro line plus
bullets. Apple's limit is 4000 characters; every file here is well under 1500.

**Written against:** the `swiftui-migration` branch including #105 (merged as
`b2a581b`) and #107. They describe the changes between the current App Store build and
this branch. The current App Store build is 1.1 (`1.1.0` in `package.json` at
`bd30339`, the main-branch commit that carried 1.1.0); this branch ships as 1.2
(`MARKETING_VERSION`, set on 2026-12-09).

## The bullets, and where each comes from

| Bullet (en-US) | Comes from |
| --- | --- |
| A redesigned first run (questions, personal plan, first locking task) | #80 (the eight-step flow), #96 (the first item and the routine builder), #86 (the flow in four languages) |
| A new weekly report (times stopped; day by day with Premium) | #94 (the day-by-day chart is Premium by decision D4 and blurred for a free user; the bullet says so since #107) |
| Day 7: the free-trial offer in the weekly report | #94 |
| A reminder before the free trial ends | #90 (the day-5 notification, first scheduled with this branch; the previous build scheduled no trial reminder) |
| Smoother throughout (springs, celebration, refreshed look) | #103 (the motion and feel pass), and the rebuilt screens #91, #93, #95, #98, #99, #102 |
| Now in five languages, setup included | #86 (the native onboarding's String Catalog entries); the app-level localization itself is #63 |
| A fresh start when you want one ("Reset app data" in Settings) | #107 (Settings › About; the web build's error screen had "Clear data", which no native screen had carried over) |
| The opening line: TaskLock is now called Hasp, and the user's data and Premium stay | P2-07b (decision D6, 2026-12-09). Only the name under the icon, on the shield, in the widget gallery and in the store changes: bundle IDs, the App Group and the stored keys keep "tasklock", so nothing moves |
| Light and Dark (follows the system; the Appearance setting) | #110 (P3-10: the light theme, and Settings › Appearance with System, Light and Dark, System by default; the app was dark-only before) |

## "Confirm it is new"

- **The languages bullet.** The app-level localization (P1-08b, #63) merged to
  `main` on 2026-12-06. The 1.1 build was on the App Store by 2026-12-05
  (PR #68's body refers to it then), so the shipped 1.1 most likely predates
  the localization — but if a 1.1.x update shipped after December 6, the
  languages are already out. **Confirm before uploading** whether any build
  went to the store after #63 merged.
- **The first-run bullet.** The personalization questions (distractions,
  estimate, goal, projection, personal plan) are new — the previous intro had
  welcome slides and no questions. The first-item and Try Now steps, though,
  existed on the web layer if the shipped 1.1 includes P1-14 (#56, merged
  2026-12-05). The bullet stays true either way ("a redesigned first run");
  **confirm** only the framing if you want to claim the steps themselves as
  new.
- Not marked, because the evidence is in the tree: the weekly report and the
  day-7 offer have no counterpart in the previous build's code (no weekly
  report screen existed before #94), and the trial-end reminder was first
  scheduled by #90.

## Rules kept

No internal words (nothing about how the app is built), no roadmap
identifiers, no pull request numbers, no prices, no figures about the
business, and no claim a merged body does not support. The four non-English
files are real translations of `en-US.txt`, in the tone `docs/i18n/glossary.md`
prescribes (informal `du` / `tú` / `tu`; Turkish formal `siz` in sentences).

`scripts/check-app-store-metadata.mjs` does not scan this folder (it reads
`docs/app-store/metadata/` only) and still passes with the folder present.
