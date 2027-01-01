# AGENTS.md

Steadlock (formerly TaskLock) blocks distracting apps until the user's tasks
are done, using Apple's Screen Time APIs. Native SwiftUI, iOS 17, live on the
App Store with paying subscribers. The owner is Ali (`celikj`). The backlog
is in [`docs/roadmap.md`](docs/roadmap.md).

## Branches

| Branch | Holds |
| --- | --- |
| `main` | The version that is live on the App Store |
| `develop` | The next version. Task branches start here and their PRs target it |

- Ali runs TestFlight builds, and uploads the next version's metadata and
  screenshots, from `develop`.
- When Apple has released a version, the commit it was built from goes into
  `main` through a PR with a merge commit (no squash).
- An urgent fix for the live version starts from `main` and goes back into
  `main`; `main` is then merged into `develop`.
- 1.2.0 (build 28, `64a1bcb`) went live on 2026-12-29 and is in `main`. The next
  version, 1.3.0, is on `develop`.
- Agents may merge into `main` (Ali, 2026-12-28), through a PR with green CI.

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
- **Rule 12. No comments in code.** Reasons go in the commit message or `docs/`.
  On `develop`, `npm run lint` finds them and `npm test` fails on one.

## Checks

```bash
npm ci && npm test
npm run check:entitlements
npm run check:metadata
node scripts/sync-native-strings.mjs --check
```

Swift only builds on macOS; elsewhere, CI is the compile check.

## Finding code

[Codegraph](https://github.com/colbymchenry/codegraph) keeps a map of who calls
what. The first call installs a pinned version outside the repo and builds the
map (about 10 seconds), later calls refresh it. The map stays out of git.

```bash
node scripts/codegraph.mjs callers toggleLockSwitch
node scripts/codegraph.mjs impact applyShield
node scripts/codegraph.mjs implementations BlockerScreenTime
node scripts/codegraph.mjs explore "toggleLockSwitch setEnabled stopBlocking"
```

- Use it for functions, types and protocols, and give `explore` symbol names,
  not a sentence.
- Use `grep` for constants, stored keys, properties, enum cases and `View`
  modifiers: the map misses most of their uses, and "no callers" there means
  nothing.
- When several types share a method name, check the callers it lists.
- If it says it is not available, go on with `grep`.

## Release reminders for Ali

When a session prepares a release, or Ali says he is about to ship, show him
the open items first. Tick an item once he confirms it.

- [ ] **Primary category: Productivity.** App Store Connect > the app > App
  Information > Category. Change it if it still says Lifestyle. (2026-12-28)
- [ ] **Screenshots for 1.3.** Drawn in `docs/app-store/screenshots/`, not uploaded.
  Run the App Store screenshots workflow with version 1.3.0 once the version
  exists in App Store Connect. (2026-12-29)
- [ ] **CloudKit schema in Production.** CloudKit Console >
  `iCloud.com.celikj.tasklock` > Production > Record Types must list `Item`
  (fields in `docs/qa/regression.md`, "iCloud sync"); without it no item syncs.
  (2026-12-30)
