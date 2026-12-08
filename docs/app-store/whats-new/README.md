# What's New drafts

Drafts of Apple's "What's New" text for the next release, one file per locale,
for Ali to paste into App Store Connect (or to hand to the metadata upload
after a check). File names follow the metadata's locale folders (`en-US`,
`tr`, `de-DE`, `es-ES`, `fr-FR`); each `.txt` holds a short intro line plus
bullets. Apple's limit is 4000 characters; every file here is well under 1500.

**Written against:** the `swiftui-migration` branch at `849ebae` plus the
device list of PR #105 as its body stood while this was written; the drafts
are revised when #105 merges, before `[READY]`. They describe the changes
between the current App Store build and this branch. The current App Store
build is 1.1 (`1.1.0` in `package.json` at the merge base `bd30339` and on
the branch); the next version number is not set yet.

## The bullets, and where each comes from

| Bullet (en-US) | Comes from |
| --- | --- |
| A redesigned first run (questions, personal plan, first locking task) | #80 (the eight-step flow), #96 (the first item and the routine builder), #86 (the flow in four languages) |
| A new weekly report (times stopped, day by day) | #94 |
| Day 7: the free-trial offer in the weekly report | #94 |
| A reminder before the free trial ends | #90 (the day-5 notification, first scheduled with this branch; the previous build scheduled no trial reminder) |
| Smoother throughout (springs, celebration, refreshed look) | #103 (the motion and feel pass), and the rebuilt screens #91, #93, #95, #98, #99, #102 |
| Now in five languages, setup included | #86 (the native onboarding's String Catalog entries); the app-level localization itself is #63 |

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
files are real translations of `en-US.txt`, in the glossary's tone (informal:
`du` / `tú` / `tu` / `sen`).

`scripts/check-app-store-metadata.mjs` does not scan this folder (it reads
`docs/app-store/metadata/` only) and still passes with the folder present.
