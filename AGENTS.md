# AGENTS.md

Shared instructions for every AI agent working on TaskLock (Claude Code, or any
other agent that reads this file). Read it fully before touching anything. The
work plan lives in [`docs/roadmap.md`](docs/roadmap.md); this file says *how*
to work, the roadmap says *what* to work on.

The owner is Ali (GitHub `celikj`). He merges to `main`. Agents never do.

## The app

TaskLock blocks distracting apps until the user's tasks are done, using Apple's
Screen Time APIs. It is live on the App Store with paying subscribers, so
**user data, streaks and subscriptions must survive every change.**

| Piece | Where |
| --- | --- |
| UI (today) | React 18 + TypeScript + Vite + Tailwind in `src/`, wrapped by Capacitor 8 |
| Native bridge | `ios/App/App/ScreenTimePlugin.swift` (Family Controls, DeviceActivity, ManagedSettings) |
| Extensions | `ios/App/ShieldConfig` (shield UI), `ios/App/TaskMonitor` (DeviceActivity monitor), `ios/App/TaskLockWidget` (WidgetKit) |
| Shared native code | `ios/App/Shared/` (App Group state shared by app and extensions) |
| Subscriptions | RevenueCat: product `tasklock_annual`, entitlement `premium`, offering `default`, 7-day trial |
| Analytics | Aptabase (anonymous) and PostHog (per install, P1-18), only through `telemetry.track()` in `src/lib/telemetry.ts` or, from native code, `Telemetry` in `ios/App/TaskLockKit` (event table in `docs/telemetry.md`). On a device the web layer hands its events to native, which is the only sender there (P2-08b) |
| Persisted state | Capacitor Preferences keys prefixed `tl_` (see `src/hooks/usePersisted.ts`); every key is listed in `StoredKey` in `ios/App/TaskLockKit`, with its Swift model next to it |
| CI | `.github/workflows/ci.yml`: typecheck, unit, build, e2e, XCTest for the shared Swift code on an iOS simulator, unsigned iOS compile on macOS |

The app is being migrated to native SwiftUI (roadmap phases 2 and 3). Until a
screen is migrated, the React version is the source of truth for its behavior.

## Commands

```bash
npm ci
npm run typecheck
npm run test:unit      # vitest
npm run build
npm run test:e2e       # playwright; if browser download is blocked, use a preinstalled Chrome or skip and say so
```

Linux containers cannot build Swift. The macOS job in CI is the compile check
for everything under `ios/`. Push, then read CI results through the REST API.

The shared Swift code that needs no Screen Time framework has XCTest tests in
`ios/App/TaskLockTests` (target and scheme `TaskLockTests`; no host app).
CI runs them on a simulator after `npm ci`, `npm run build` and
`npx cap sync ios`. On a Mac:

```bash
xcodebuild test -project ios/App/App.xcodeproj -scheme TaskLockTests \
  -destination 'platform=iOS Simulator,name=<an iPhone on your Mac>'
```

They read the fixtures in `src/lib/__fixtures__/` and
`ios/App/TaskLockKit/Tests/Fixtures/` from the checkout. A test target, and the
`TaskLockKit` package it links, must never import a Screen Time framework, or
`npm run check:entitlements` fails. `src/lib/storedFixtures.test.ts` keeps the
package's list of keys equal to the `tl_` literals of `src/`: a new persisted
key needs a case there, a model and a fixture.

## Hard rules

1. **Never** commit to, push to, or merge into `main`.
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
7. **Do not copy competitors.** Studying patterns (flow structure, paywall
   layout conventions) is fine. Copying their text, visuals, icons or brand
   voice is not, both legally and under App Store guideline 4.1 (Copycats).
8. **`ios/App/App.xcodeproj/project.pbxproj` conflicts are painful.** Only one
   task that edits it may be in progress at a time (marked `pbxproj` in the
   roadmap). Prefer adding files to existing groups over restructuring.
9. Everything written in the repo (code, comments, commits, PRs, docs, UI
   strings in the base language) is in **English**.
10. **The app is being renamed** (roadmap D6). Never hard-code the display
    name in user-facing text; use the single source from P1-07. Internal
    identifiers (bundle IDs, App Group, storage keys, type names) keep
    "tasklock".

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
base branch (see the roadmap), make a first small commit, push, and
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

- PRs into `main`: Ali merges. Agents stop at `Verdict: APPROVE` + green CI.
- PRs into the integration branch `swiftui-migration`: after
  `Verdict: APPROVE` and green CI, the reviewing session may merge (squash).
- Keeping `swiftui-migration` current: at the start of a phase 2/3 session,
  if it is behind `main`, merge `main` into it. If the merge is clean and CI
  stays green, push it directly; if there are conflicts, resolve them in a PR
  titled `[READY] sync main into swiftui-migration`.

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
- Typecheck, unit tests, build pass; e2e passes or the reason it could not run
  is stated. CI green, including the iOS compile job.
- New logic has tests (Vitest for TS, XCTest for Swift once P2-01 lands).
- Device-only behavior is listed for Ali to verify; nothing is claimed as
  verified on device unless it was.
