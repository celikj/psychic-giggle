# App Store metadata

Source of truth for the App Store product page text, one folder per locale
(`en-US`, later `tr`, `de-DE`, `es-ES`, `fr-FR`). File names follow the
fastlane `deliver` layout. `npm run check:metadata` validates them (CI runs it),
and Ali uploads them with the manual **App Store metadata** workflow: run it
in `preview` mode first to see the diff against App Store Connect, then in
`upload` mode. It never submits for review.

| File | Limit | Indexed for search | Changes need a new version |
| --- | --- | --- | --- |
| `subtitle.txt` | 30 | yes | yes |
| `keywords.txt` | 100, comma-separated, no spaces after commas | yes | yes |
| `promotional_text.txt` | 170 | no | no, editable any time |
| `description.txt` | 4000 | no (conversion copy) | yes |
| `support_url.txt`, `privacy_url.txt` | one https URL | no | support: no; privacy: app-level |

Rules:
- Original wording only. Never reuse another app's text or section structure
  (AGENTS.md rule 7). This copy was rewritten in Dec 2026 because the old one
  read too close to "TaskLock: To Do & App Blocker" (roadmap D6).
- Keywords must not repeat words already in the app name or subtitle, and must
  not contain other apps' or companies' names.
- Only claim what the shipping build does. Free-tier limits come from
  `src/lib/monetization.ts`; Premium features from `PaywallView.tsx`.
- The app name in these files changes with the rename (D6).
