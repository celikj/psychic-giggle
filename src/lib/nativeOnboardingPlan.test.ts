import { describe, expect, it } from 'vitest';
import { classifyAuthResult } from './screenTimeAuth';
import {
  advanceOnboarding, buildPersonalPlan, onboardingMilestones, onboardingSteps, projectReclaimedTime, startOnboarding,
  type OnboardingAction, type OnboardingState,
} from './nativeOnboardingPlan';

const skip = { type: 'skip' } as const;
const setupLater = { type: 'setup_later' } as const;
const configured = { type: 'setup_done', authorization: 'approved', selectionCount: 1 } as const;

function run(actions: OnboardingAction[], start = startOnboarding('first_run')): OnboardingState {
  return actions.reduce(advanceOnboarding, start);
}

describe('reclaimed time estimate', () => {
  it.each([
    [0, 0], [49.99, 0], [50, 5], [149.99, 10], [150, 15], [300, 30], [1440, 30],
  ])('uses conservative five-minute increments and caps input %s', (estimate, dailyMinutes) => {
    expect(projectReclaimedTime(estimate)).toEqual({ dailyMinutes, weeklyMinutes: dailyMinutes * 7 });
  });

  it.each([null, -1, 1441, 1_000_000, NaN, Infinity, -Infinity])('omits an unusable estimate %s', estimate => {
    expect(projectReclaimedTime(estimate)).toBeNull();
  });
});

describe('personal plan', () => {
  it('keeps the estimate and goal and suggests a daily for a routine goal', () => {
    expect(buildPersonalPlan({
      distractions: ['games', 'social', 'games'], estimatedDailyMinutes: 180, goal: 'build_routine',
    })).toEqual({
      pickerHints: ['games', 'social'], estimatedDailyMinutes: 180, goal: 'build_routine',
      firstItemWhen: 'daily', projection: { dailyMinutes: 15, weeklyMinutes: 105 },
    });
  });

  it.each(['finish_task', 'make_focus_time', null] as const)(
    'suggests a to-do for goal %s and leaves missing answers empty',
    goal => {
      expect(buildPersonalPlan({ distractions: [], estimatedDailyMinutes: -5, goal })).toEqual({
        pickerHints: [], estimatedDailyMinutes: null, goal, firstItemWhen: 'today', projection: null,
      });
    },
  );
});

describe('native onboarding transitions', () => {
  it('visits the declared steps in order on a configured first run', () => {
    const actions: OnboardingAction[] = [
      ...Array.from({ length: 5 }, () => ({ type: 'next' } as const)),
      configured,
      { type: 'first_item_done', tryNow: 'offer' },
      { type: 'try_now_done', outcome: 'started' },
    ];
    let state = startOnboarding('first_run');
    const visited = [state.step];
    for (const action of actions) {
      state = advanceOnboarding(state, action);
      visited.push(state.step);
    }
    expect(visited).toEqual([...onboardingSteps, 'done']);
    expect(state).toEqual({ mode: 'first_run', step: 'done', tryNow: 'started', skippedPlan: false });
    expect(advanceOnboarding(state, skip)).toBe(state);
  });

  it('skips the plan but leaves setup actionable', () => {
    const setup = run([skip]);
    expect(setup.step).toBe('setup');
    expect(advanceOnboarding(setup, { type: 'next' })).toBe(setup);
    expect(advanceOnboarding(setup, { ...configured, selectionCount: 0 })).toBe(setup);
  });

  it('distinguishes denial from errors and allows a retry with a separate picker action', () => {
    const denied = classifyAuthResult({ rejected: true, errorCode: 'canceled', statusAfter: 'denied' });
    const failed = classifyAuthResult({ rejected: true, errorCode: 'noPasscode', statusAfter: 'notDetermined' });
    expect(denied.outcome).toBe('denied');
    expect(failed.outcome).toBe('failed');
    const setup = run([skip, { type: 'auth_result', result: denied }]);
    expect(setup).toMatchObject({ step: 'setup', result: denied });
    expect(advanceOnboarding(setup, { ...configured, authorization: 'denied' })).toBe(setup);
    const retry = advanceOnboarding(setup, { type: 'auth_result', result: failed });
    expect(retry).toMatchObject({ step: 'setup', result: failed });
    const granted = advanceOnboarding(retry, { type: 'auth_result', result: { outcome: 'granted' } });
    expect(granted.step).toBe('setup');
    expect(advanceOnboarding(granted, configured).step).toBe('first_item');
  });

  it('allows the first item after denial and never offers Try Now after setup is deferred', () => {
    const first = run([skip, { type: 'auth_result', result: { outcome: 'denied' } }, setupLater]);
    expect(first).toMatchObject({ step: 'first_item', setup: 'deferred' });
    expect(advanceOnboarding(first, { type: 'first_item_done', tryNow: 'offer' }))
      .toEqual({ mode: 'first_run', step: 'done', tryNow: 'unavailable', skippedPlan: true });
  });

  it('omits Try Now if blocking becomes unavailable after setup', () => {
    expect(run([skip, configured, { type: 'first_item_done', tryNow: 'none' }]))
      .toEqual({ mode: 'first_run', step: 'done', tryNow: 'unavailable', skippedPlan: true });
  });

  it.each([configured, setupLater])('ends a replay after setup with %j', action => {
    expect(run([skip, action], startOnboarding('replay')))
      .toEqual({ mode: 'replay', step: 'done', tryNow: 'unavailable', skippedPlan: true });
  });
});


describe('P1-17 onboarding milestones', () => {
  it('returns the completed first-run values without adding any answers', () => {
    const state = run([
      ...Array.from({ length: 5 }, () => ({ type: 'next' } as const)),
      configured,
      { type: 'first_item_done', tryNow: 'offer' },
      { type: 'try_now_done', outcome: 'started' },
    ]);
    expect(onboardingMilestones(state, 'typed'))
      .toEqual({ tl_onboarding: 'completed', tl_first_item: 'typed', tl_try_now: 'started' });
  });

  it.each([
    ['offer', 'declined'], ['locked', 'locked_by_item'],
  ] as const)('preserves Skip and the %s outcome %s', (tryNow, outcome) => {
    const state = run([skip, configured, { type: 'first_item_done', tryNow }, { type: 'try_now_done', outcome }]);
    expect(state).toMatchObject({ step: 'done', tryNow: outcome });
    expect(onboardingMilestones(state, 'suggestion'))
      .toEqual({ tl_onboarding: 'skipped', tl_first_item: 'suggestion', tl_try_now: outcome });
  });

  it('reports no first item and unavailable if setup and the item are deferred', () => {
    const state = run([skip, setupLater, { type: 'first_item_done', tryNow: 'none' }]);
    expect(onboardingMilestones(state, 'none'))
      .toEqual({ tl_onboarding: 'skipped', tl_first_item: 'none', tl_try_now: 'unavailable' });
  });

  it('does not write completion values for an incomplete run or replay', () => {
    expect(onboardingMilestones(run([skip, configured]), 'none')).toBeNull();
    expect(onboardingMilestones(run([skip, configured], startOnboarding('replay')), 'none')).toBeNull();
  });
});
