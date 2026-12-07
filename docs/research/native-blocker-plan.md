# Native Blocker tab: plan (P3-04a)

P3-04 moves the last web-driven part of TaskLock to native: the Blocker tab,
and with it every driver of Apple's Screen Time effects (which apps are
shielded, when, for how long). It is the riskiest task of the roadmap (ADR
0001, section 11, first row): today the web layer drives every effect
through the `ScreenTime` plugin, and a plan that is wrong here can lock a
user out of their apps or leave them unblocked. This plan fixes what P3-04b
builds and how each step is checked. It is written from the code, and where
the code and the architecture record disagree, the code wins and the record
is amended here (section 11).

The React code is the spec: [`BlockerView.tsx`](../../src/components/BlockerView.tsx),
[`FocusCard.tsx`](../../src/components/FocusCard.tsx),
[`ScheduledBlocksCard.tsx`](../../src/components/ScheduledBlocksCard.tsx),
the effects of [`App.tsx`](../../src/App.tsx), [`useScreenTime.ts`](../../src/hooks/useScreenTime.ts),
the focus, schedule and Strict Mode actions of [`useStore.ts`](../../src/hooks/useStore.ts),
and the pure modules [`shieldSync.ts`](../../src/lib/shieldSync.ts),
[`focusSessions.ts`](../../src/lib/focusSessions.ts),
[`shieldSnapshot.ts`](../../src/lib/shieldSnapshot.ts) and the lock-state
and pending-date helpers of [`storeLogic.ts`](../../src/lib/storeLogic.ts).
The specs that describe them: the `locking to-dos`, `emergency pass` and
`strict mode` tests of [`e2e/smoke.spec.ts`](../../e2e/smoke.spec.ts), the
focus, schedule and Strict Mode events of [`e2e/telemetry.spec.ts`](../../e2e/telemetry.spec.ts)
and the scripted device of [`e2e/first-session.spec.ts`](../../e2e/first-session.spec.ts).

The pattern is the one of P3-01 to P3-03 ([native-tasks-plan.md](native-tasks-plan.md),
[native-dailies-habits-plan.md](native-dailies-habits-plan.md),
[native-stats-plan.md](native-stats-plan.md)): the pure rules are ported
into `TaskLockKit` and held with XCTest to a fixture the TypeScript writes;
the SwiftUI view and its model live in the kit; the App target hosts them
and keeps the glue that imports a Screen Time framework. What is new here is
that the glue moves too: the bodies of `ScreenTimePlugin`'s shield and
schedule methods become `ShieldCoordinator`, the one driver (ADR 0001,
section 7 and stage 12).

## Contents

1. What P3-04 covers and what it leaves
2. The effects and their drivers today
3. The handover, in commit order
4. The pure decisions and their ports
5. The Blocker screen, for parity
6. Keys and formats
7. The bridge
8. Telemetry
9. What P3-04b builds, in commit order
10. Needs device verification
11. Where the code differs from the record, and the amendments
12. Risks and what bounds them
13. Questions for Ali

_(Sections follow in the next commits of this PR.)_
