# AGENTS.md

Shared instructions for every AI agent working on TaskLock (Claude Code, or any
other agent that reads this file). Read it fully before touching anything. The
work plan lives in [`docs/roadmap.md`](docs/roadmap.md); this file says *how*
to work, the roadmap says *what* to work on.

The owner is Ali (GitHub `celikj`). He merges to `develop` and `main`. Agents
never do.

## Branches

| Branch | Holds |
| --- | --- |
| `main` | Only the version that is live on the App Store |
| `develop` | The next version. Every task branch starts here and every PR targets it |

- TestFlight builds, and the metadata and screenshots of the next version, are
  run by Ali from `develop`.
- When Apple has released a version, Ali merges the commit it was built from
  into `main` through a PR, with a merge commit (no squash), so `develop` stays
  a descendant of what is live.
- An urgent fix for the live version starts from `main`, goes back into `main`,
  and `main` is then merged into `develop`.
- Exception on 2026-12-27, when this was restored: `main` already held the
  1.2.0 candidate (`64a1bcb`) while 1.1 was live (`e8b9e9f`). Nothing goes into
  `main` until 1.2.0 is released; until then a fix for 1.1 starts from
  `e8b9e9f`.

## The app

TaskLock blocks distracting apps until the user's tasks are done, using Apple's
Screen Time APIs. It is live on the App Store with paying subscribers, so
**user data, streaks and subscriptions must survive every change.**

| Piece | Where |
| --- | --- |
| UI (today) | Native SwiftUI (iOS 17): the screens and their models in the `TaskLockKit` package (`ios/App/TaskLockKit`), the App target (`ios/App/App`) holding the UIKit glue — the shell's root view controller, the Screen Time bridge, the covers |
| Screen Time | Family Controls, DeviceActivity, ManagedSettings, through `ShieldCoordinator` and the App target's bridge; one driver per native effect |
| Extensions | `ios/App/ShieldConfig` (shield UI), `ios/App/TaskMonitor` (DeviceActivity monitor), `ios/App/TaskLockWidget` (WidgetKit) |
| Shared native code | `ios/App/Shared/` (App Group state shared by app and extensions) |
| Subscriptions | RevenueCat: product `tasklock_annual`, entitlement `premium`, offering `default`, 7-day trial; configured natively once per process (`PurchaseService`) |
| Analytics | Aptabase (anonymous) and PostHog (per install, P1-18), only through `Telemetry` in `ios/App/TaskLockKit` (event table in `docs/telemetry.md`); the keys are `Info.plist` entries that ship empty and are filled when a build is made (an empty key leaves its provider off) |
| Persisted state | `UserDefaults` keys prefixed `tl_` (the historical `CapacitorStorage.` prefix is kept, D16); `PersistedStore` in `ios/App/TaskLockKit` is the one writer, every key listed in `StoredKey` with its Swift model next to it; the React-era formats are pinned by the fixtures under `src/lib/__fixtures__/` |
| CI | `.github/workflows/ci.yml`, on every PR and on pushes to `develop` and `main` (a branch without a PR gets none, nor does a PR that conflicts with its base, P3-33): the script suites under `scripts/` (Vitest), metadata and entitlement checks on Ubuntu; XCTest for the shared Swift code on an iOS simulator, and beside it an unsigned Release compile, on macOS. `Script tests, checks, XCTest & compile` passes when all of them did |

## Commands

```bash
npm ci                 # installs vitest for the script suites; nothing under ios/ needs node_modules
npm test               # vitest: the script suites (scripts/*.test.mjs), the comment lint among them
npm run lint           # comments in code; lint:fix removes them
npm run check:entitlements
npm run check:metadata
node scripts/sync-native-strings.mjs --check   # the String Catalog is what the script writes
```

Only macOS can build Swift. The macOS jobs in CI are the compile check
for everything under `ios/`. Push to a branch with an open PR, then read CI results through the REST API.

The shared Swift code that needs no Screen Time framework has XCTest tests in
`ios/App/TaskLockTests` (target and scheme `TaskLockTests`; no host app).
CI runs them on a simulator after `npm ci`. On a Mac:

```bash
xcodebuild test -project ios/App/App.xcodeproj -scheme TaskLockTests \
  -destination 'platform=iOS Simulator,name=<an iPhone on your Mac>'
```

They read the fixtures in `src/lib/__fixtures__/` (frozen data from the React
era, P3-08) and `ios/App/TaskLockKit/Tests/Fixtures/` from the checkout. A
test target, and the `TaskLockKit` package it links, must never import a
Screen Time framework, or `npm run check:entitlements` fails. A new persisted
key needs a case in `StoredKey`, a model, and a fixture in both places.

## Hard rules

1. **Never** commit to, push to, or merge into `main` or `develop`, and never
   open a PR into `main` unless Ali asks for a release or an urgent live fix.
2. **Do not change** bundle IDs (`com.celikj.tasklock*`), the App Group
   (`group.com.celikj.tasklock`), entitlements, signing settings, team IDs,
   API keys, RevenueCat product/entitlement/offering IDs, `scripts/asc-*.rb`,
   or `release.yml` / `ios-testflight.yml` / `sign-ipa.yml` /
   `app-store-metadata.yml`. If a task truly
   needs one of these changed, stop and list it under "Questions for Ali".
3. **Never trigger** release, TestFlight, signing or App Store metadata
   workflows. Product page text is changed by editing
   `docs/app-store/metadata/` in a PR (CI validates it); Ali uploads it with
   the "App Store metadata" workflow.
4. **No data loss.** Any change to persisted state ships with a migration and a
   test that loads a fixture of the old format.
5. **Keep telemetry event names** from PR #27 when re-implementing a flow, so
   funnels stay comparable across versions. New events go through the single
   telemetry entry point (TS or its Swift equivalent). No PII, no app names,
   no typed content.
6. **No new paid services or heavy dependencies.** Small, well-known ones are
   fine if the PR says why.
7. (Removed by Ali, 2026-12-18. The number is kept so references to rules 8
   to 10 stay valid.)
8. **`ios/App/App.xcodeproj/project.pbxproj` conflicts are painful.** Only one
   task that edits it may be in progress at a time (marked `pbxproj` in the
   roadmap). Prefer adding files to existing groups over restructuring.
9. Everything written in the repo (code, commits, PRs, docs, UI
   strings in the base language) is in **English**.
10. **The app is called Steadlock** (renamed from TaskLock, roadmap D6). Never
    hard-code the display name in user-facing text; use the single source
    from P1-07 (`AppBrand.displayName`, `APP_DISPLAY_NAME`). Internal
    identifiers (bundle IDs, App Group, storage keys, type names) keep
    "tasklock".
11. **Rebuild a feature in full.** When a task recreates a feature Ali saw in
    another app, build its whole behavior: every step, question, input and
    the figures it produces. Do not drop a part because it looks optional or
    because an older note here advised against it; if a part truly cannot be
    built, say so in the PR instead of leaving it out silently. The wording
    and visuals are written fresh. Match its structure too: the same screens
    in the same order, about the same number of steps, and the same density
    per screen. Do not add screens, questions or reply lines it does not have.
    And match its feel without being asked: haptics, animations, text that
    types itself out, transitions.

12. **No comments in code** (Ali, 2026-12-28): Swift, JavaScript, CSS, Python,
    shell scripts and `.xcconfig`. Say it with a name or a test; the reason for a
    change goes in the commit message, a design rule in `DESIGN.md`, anything
    longer in `docs/`. `npm run lint` finds comments, `npm run lint:fix` removes
    them, and `npm test` fails on one, so CI does too. Only the
    `swift-tools-version` line and a shebang stay. The comments that were here
    until that day are in the history: `git log -S`, or `git blame` at `25ac934`.
    `AppIconNames.swift` is written by `scripts/build-icons.mjs`, never by hand.

## How agents pass work to each other

GitHub is the shared memory and the lock. Nothing important may live only in
an agent's head or a local folder.

**Starting a session.** If you were told "take the next task" (or nothing more
specific):

1. Read `docs/roadmap.md`.
2. List open PRs (REST: `gh api 'repos/celikj/psychic-giggle/pulls?state=open'`).
3. **Resume first:** if a PR exists for a task with the label-like title prefix
   `[WIP]`, and its last handoff note says it is unfinished, continue that PR
   instead of starting something new.
4. **Review second:** if a PR titled `[READY] ...` has no review verdict yet,
   act as its reviewer (see below).
5. Otherwise take the **highest task in the roadmap** whose status is `todo`,
   whose dependencies are `done`, and for which no open PR with its ID exists.
   Respect the `pbxproj` rule. Skip tasks whose roadmap row names a different builder
   (e.g. "builder: **Codex**") than the agent you are.

**Claiming a task.** Create branch `task/<ID>-<short-name>` from the task's
base branch (`develop`), make a first small commit, push, and
immediately open a **draft** PR titled `[WIP] <ID>: <title>`. The open PR is
the claim. Two agents must never work on the same ID.

**Working within limits.** Sessions can end at any time (usage limits,
timeouts). So:

- Commit and push after every meaningful step, never sit on more than about
  30 minutes of unpushed work.
- Keep the PR body's **Handoff** section current while working, not just at
  the end.
- Split anything bigger than one session into sub-tasks in the roadmap
  (`P2-04a`, `P2-04b`, ...) in your PR.

**Handoff section** (in every PR body, kept current):

```
## Handoff
Status: in progress | ready for review | blocked
Done: ...
Next step: ... (concrete enough that a fresh agent can continue)
Gotchas: ...
Questions for Ali: ...
```

**Finishing a task.** All checks pass locally where possible, CI is green,
and the roadmap row for the task is set to `done` with the PR number in the
same PR (the roadmap on the base branch only changes when the PR merges, so
`done` becomes true exactly then). Rename the PR to `[READY] <ID>: <title>`
and mark it ready for review. Read the roadmap from the task's base branch: a
dependency counts as done when its PR is merged.

**Reviewing.** The reviewer must be a separate agent that did not build the
PR and starts from a fresh context: a different session, or a separately
started subagent. Commit trailers may then show the same session id; that is
fine. What matters is that the reviewer has not seen the work being made.
Check the PR against the task's acceptance criteria and these rules, run the
tests, read the diff for bugs. Post one review comment via REST
(`gh api repos/celikj/psychic-giggle/pulls/<n>/reviews -f event=COMMENT -f body=...`)
whose first line is exactly `Verdict: APPROVE` or `Verdict: CHANGES REQUESTED`,
followed by findings. (All agents share Ali's GitHub identity, so formal
approvals are impossible; the verdict line is the convention.) If changes are
requested, the PR goes back to `[WIP]` and the next session fixes it.

**Merging.**

- PRs into `develop` or `main`: Ali merges. Agents stop at
  `Verdict: APPROVE` + green CI.
- `swiftui-migration` was merged in December 2026 and is no longer used.

## Pull requests and commits

- Small, logically separated commits with the reason in the message.
- End every commit message with the co-author/session trailer your harness
  specifies (Claude Code adds it from its own instructions).
- PR body: summary, changes with the why, tests run, **Needs device
  verification** list (every Swift change, everything touching Screen Time,
  purchases, widgets or notifications), manual QA checklist, findings not
  fixed, and the Handoff section.
- GitHub GraphQL is unavailable in some agent environments; use REST
  (`gh api repos/celikj/psychic-giggle/...`). Open PRs with
  `gh api repos/celikj/psychic-giggle/pulls -f title=... -f head=... -f base=... -f body=... -F draft=true`.
- Push with `git -c push.negotiate=true push -u origin <branch>`.

## Models

Each roadmap task has a risk tier that sets the builder and reviewer models
(see "Risk tiers and models" in the roadmap). Low-risk work runs on Sonnet;
anything touching Screen Time, purchases or persisted data is reviewed on
Opus.

## Definition of done

- Acceptance criteria in the roadmap are met.
- The script suites, the metadata and entitlement checks and the XCTest suite
  pass; CI is green, including the unsigned Release compile (the web build,
  its typecheck and the Playwright e2e went with the web layer in P3-08).
- New logic has tests (XCTest for Swift, Vitest for the scripts).
- Device-only behavior is listed for Ali to verify; nothing is claimed as
  verified on device unless it was.
