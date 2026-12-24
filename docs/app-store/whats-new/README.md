# What's New drafts

Drafts of Apple's "What's New" text for the next release, one file per locale,
for Ali to paste into App Store Connect (or to hand to the metadata upload
after a check). File names follow the metadata's locale folders (`en-US`,
`tr`, `de-DE`, `es-ES`, `fr-FR`); each `.txt` opens with the rename line, then a short intro line plus
bullets. Apple's limit is 4000 characters; every file here is well under 1500.

**Written against:** `main` at the merge of #162 and #163 (2026-12-21), for
**1.2** (`MARKETING_VERSION` 1.2.0). The App Store has **1.1** (released
2026-12-15, the native app and the rename); 1.1.1 was a version number only
and never shipped, so these notes describe the changes since 1.1. The 1.1
notes are in git history (this file before the 1.2 release PR).

## The bullets, and where each comes from

| Bullet (en-US) | Comes from |
| --- | --- |
| A new start: quick questions, the time the phone takes, the first locking task | #160 and #162 (the first run in Opal's structure), #163 (the projection and the age) |
| Five tabs: Today, Blocks, Stats, Sleep and Profile | #156 |
| Sleep lock | #147 (P3-14), offered in the first run since #162 |
| Screen time in Stats, app by app | #149 to #151 (P3-15) |
| Calendar lock and a waiting room | #147 (P3-14) |
| Pause a schedule | #157 (P3-20) |
| Prevent uninstalling while apps are blocked | #157 (P3-20), offered in the first run since #162, Premium since P3-27 |
| iCloud sync of tasks and dailies | #141 |
| iPad sidebar and wider layouts | #140 |
| A clearer Premium page | #161 (the paywall in Opal's structure) |

## "Confirm it is new"

- **The languages bullet.** The app-level localization (P1-08b, #63) merged to
  `main` on 2026-12-06, and the store's 1.0 predates it: the bullet is new for
  every App Store user.
- **The first-run bullet.** The personalization questions (distractions,
  estimate, goal, projection, personal plan) are new — the previous intro had
  welcome slides and no questions. The first-item and Try Now steps, though,
  existed on the web layer from P1-14 (#56, merged 2026-12-05), which only
  TestFlight's 1.1 builds carried; for the store's 1.0 they are new too. The
  bullet ("a redesigned first run") is true either way.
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
