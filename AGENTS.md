# AGENTS.md

Steadlock (formerly TaskLock) blocks distracting apps until the user's tasks
are done, using Apple's Screen Time APIs. Native SwiftUI, iOS 17, live on the
App Store with paying subscribers. The owner is Ali (`celikj`). Agents may
merge to `main`: GitHub requires a pull request with green CI. The backlog is in
[`docs/roadmap.md`](docs/roadmap.md).

## Rules

The numbers have gaps because code comments and docs refer to them.

- **Rule 2. Do not change identifiers or signing:** bundle IDs, the App Group,
  entitlements, team IDs, API keys, RevenueCat IDs. Ask Ali first.
- **Rule 3. Never run the release, TestFlight, signing or App Store upload
  workflows** unless Ali asks for that run.
- **Rule 4. No data loss.** A change to persisted state (`tl_` keys,
  `StoredKey`) ships with a migration and a test on the old format.
- **Rule 5. Telemetry** goes through `Telemetry`. Shipped event names never
  change, and no personal data, app names or typed content is sent.
- **Rule 10. The app's name** in user-facing text comes from
  `AppBrand.displayName`; internal identifiers keep "tasklock". Everything in
  the repo is written in English.

## Checks

```bash
npm ci && npm test
npm run check:entitlements
npm run check:metadata
node scripts/sync-native-strings.mjs --check
```

Swift only builds on macOS; elsewhere, CI is the compile check.

## Release reminders for Ali

When a session prepares a release, or Ali says he is about to ship, show him
the open items first. Tick an item once he confirms it.

- [ ] **Primary category: Productivity.** App Store Connect > the app > App
  Information > Category. Change it if it still says Lifestyle. (2026-12-28)
