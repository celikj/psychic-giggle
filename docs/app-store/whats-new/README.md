# What's New drafts

Drafts of Apple's "What's New" text for the next release, one file per locale,
for Ali to paste into App Store Connect. File names follow the metadata's
locale folders (`en-US`, `tr`, `de-DE`, `es-ES`, `fr-FR`). Apple's limit is
4000 characters.

**Written against:** `develop` at the merge of #198 (2026-12-29), for **1.3**
(`MARKETING_VERSION` 1.3.0). The App Store has **1.2.0** (build 28, released
2026-12-29, built from `64a1bcb`), so these notes describe the changes since
that commit. The 1.2 notes are in git history.

## The bullets, and where each comes from

| Bullet (en-US) | Comes from |
| --- | --- |
| Peek, on the widget, the block screen and the icon | #190, #191 (P3-37, P3-38) |
| Three tabs; sleep in Blocks; profile behind Peek | #195 (P3-46) |
| Open Steadlock on the block screen | #238 (P3-63) |
| Harder to undo; the sleep lock's two levels | P3-54 |
| New colors | #196 (P3-49) |
| The week and three most used apps on Progress | #197 (P3-51) |
| Blocked apps in one list | #195 (P3-47) |
| Hold a to-do and drag it | #194 (P3-42) |
| What unlocks the apps tomorrow | #189 (P3-39) |
| A smoother setup and the trial-first Premium page | #189 (P3-36) |

## Rules kept

No internal words, roadmap identifiers, pull request numbers, prices or figures
about the business. The four other files are translations of `en-US.txt`, with
the terms of `docs/i18n/glossary.md` and the app's own tab names (informal
`du` / `tú` / `tu`; Turkish formal `siz` in sentences).

`scripts/check-app-store-metadata.mjs` does not scan this folder.
