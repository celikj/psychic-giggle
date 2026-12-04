import { describe, it, expect } from 'vitest';
import {
  createPaywallThrottle,
  PAYWALL_REPEAT_WINDOW_MS,
  countCompletedLocking,
  stepUnlockWatch,
  shouldOfferAfterUnlock,
  UNLOCK_WATCH_START,
  type UnlockObservation,
  type UnlockWatch,
} from './paywallTiming';
import type { Daily, Task } from '../types';

const MIN = 60 * 1000;

describe('paywall throttle', () => {
  it('uses a window of a few minutes', () => {
    expect(PAYWALL_REPEAT_WINDOW_MS).toBeGreaterThanOrEqual(2 * MIN);
    expect(PAYWALL_REPEAT_WINDOW_MS).toBeLessThanOrEqual(10 * MIN);
  });

  it('opens freely until a dismiss', () => {
    const t = createPaywallThrottle();
    expect(t.request('locking', 'limit', 0)).toEqual({ open: true, throttled: 0, sessionViews: 0 });
    // Not dismissed (e.g. bought, or still open): no throttle.
    expect(t.request('locking', 'limit', 1000)).toEqual({ open: true, throttled: 0, sessionViews: 1 });
  });

  it('holds back the same source for the window after a dismiss, then reports how often', () => {
    const t = createPaywallThrottle();
    t.request('locking', 'limit', 0);
    t.dismissed('locking', 10_000);

    expect(t.request('locking', 'limit', 20_000)).toEqual({ open: false });
    expect(t.request('locking', 'limit', 10_000 + PAYWALL_REPEAT_WINDOW_MS - 1)).toEqual({ open: false });

    // Window over: opens, and says it was held back twice since the last view.
    expect(t.request('locking', 'limit', 10_000 + PAYWALL_REPEAT_WINDOW_MS)).toEqual({ open: true, throttled: 2, sessionViews: 1 });
    // The count starts over after a view.
    t.dismissed('locking', 10_000 + PAYWALL_REPEAT_WINDOW_MS);
    expect(t.request('locking', 'limit', 20_000 + 2 * PAYWALL_REPEAT_WINDOW_MS)).toEqual({ open: true, throttled: 0, sessionViews: 2 });
  });

  it('is per source: dismissing one limit does not hold back another', () => {
    const t = createPaywallThrottle();
    t.request('locking', 'limit', 0);
    t.dismissed('locking', 0);
    expect(t.request('daily', 'limit', 1000)).toMatchObject({ open: true });
    expect(t.request('locking', 'limit', 1000)).toEqual({ open: false });
  });

  it('never holds back a deliberate upgrade tap', () => {
    const t = createPaywallThrottle();
    t.request('settings', 'user', 0);
    t.dismissed('settings', 0);
    expect(t.request('settings', 'user', 1000)).toMatchObject({ open: true });

    // Even for a source that is throttled for its automatic trigger:
    // "See Premium" next to a throttled limit opens at once.
    t.request('locking', 'limit', 0);
    t.dismissed('locking', 0);
    expect(t.request('locking', 'limit', 1000)).toEqual({ open: false });
    expect(t.request('locking', 'user', 2000)).toEqual({ open: true, throttled: 1, sessionViews: 3 });
  });

  it('starts each session fresh', () => {
    const first = createPaywallThrottle();
    first.request('daily', 'limit', 0);
    first.dismissed('daily', 0);
    expect(first.request('daily', 'limit', 1000)).toEqual({ open: false });
    expect(createPaywallThrottle().request('daily', 'limit', 1000)).toEqual({ open: true, throttled: 0, sessionViews: 0 });
  });
});

describe('countCompletedLocking', () => {
  const today = '2026-07-15'; // a Wednesday (3)
  it('counts locking to-dos and due locking dailies completed today', () => {
    const tasks = [
      { id: 'a', date: today, isLocking: true, completed: true },
      { id: 'b', date: today, isLocking: true, completed: false },
      { id: 'c', date: today, isLocking: false, completed: true },
      { id: 'd', date: '2026-07-14', isLocking: true, completed: true },
    ] as Task[];
    const dailies = [
      { id: 'x', isLocking: true, targetDays: [3], completedDates: [today] },
      { id: 'y', isLocking: true, targetDays: [3], completedDates: [] },
      { id: 'z', isLocking: false, targetDays: [3], completedDates: [today] },
      { id: 'w', isLocking: true, targetDays: [4], completedDates: [today] },
    ] as unknown as Daily[];
    expect(countCompletedLocking(tasks, dailies, today)).toBe(2);
  });
});

describe('first unlock detection', () => {
  const obs = (o: Partial<UnlockObservation>): UnlockObservation => ({
    lockingPending: false, completedLocking: 0, taskShield: false, otherShield: false, ...o,
  });

  /** Feeds observations in order and returns which ones reported an unlock. */
  function run(steps: Partial<UnlockObservation>[], start: UnlockWatch = UNLOCK_WATCH_START): boolean[] {
    let w = start;
    return steps.map(s => {
      const r = stepUnlockWatch(w, obs(s));
      w = r.next;
      return r.unlocked;
    });
  }

  it('fires when completing the last locking item lifts the shield (device order: done, then lift)', () => {
    expect(run([
      { lockingPending: true, taskShield: true },                         // locked
      { lockingPending: false, completedLocking: 1, taskShield: true },   // checked off, shield not lifted yet
      { lockingPending: false, completedLocking: 1, taskShield: false },  // lifted
    ])).toEqual([false, false, true]);
  });

  it('fires when the lift is seen in the same reading as the completion', () => {
    expect(run([
      { lockingPending: true, taskShield: true },
      { lockingPending: false, completedLocking: 1, taskShield: false },
    ])).toEqual([false, true]);
  });

  it('fires once per lift: staying unlocked does not fire again', () => {
    expect(run([
      { lockingPending: true, taskShield: true },
      { lockingPending: false, completedLocking: 1 },
      { lockingPending: false, completedLocking: 1 },
    ])).toEqual([false, true, false]);
  });

  it('needs the shield to have been on: completing with no shield (no Screen Time set up) is not an unlock', () => {
    expect(run([
      { lockingPending: true, taskShield: false },
      { lockingPending: false, completedLocking: 1 },
    ])).toEqual([false, false]);
  });

  it('ignores a shield lifted while items are still pending (switch off, emergency pass)', () => {
    expect(run([
      { lockingPending: true, taskShield: true },
      { lockingPending: true, taskShield: false },                       // emergency pass
      { lockingPending: false, completedLocking: 1, taskShield: false }, // completed during the pass
    ])).toEqual([false, false, false]);
  });

  it('ignores "done" without a completion: deleting or un-marking the last locking item', () => {
    expect(run([
      { lockingPending: true, completedLocking: 1, taskShield: true },
      { lockingPending: false, completedLocking: 1, taskShield: false },
    ])).toEqual([false, false]);
    expect(run([
      { lockingPending: true, completedLocking: 0, taskShield: true },
      { lockingPending: false, completedLocking: 0, taskShield: false },
    ])).toEqual([false, false]);
  });

  it('does not fire when a scheduled block or focus session keeps apps shielded', () => {
    expect(run([
      { lockingPending: true, taskShield: true, otherShield: true },
      { lockingPending: false, completedLocking: 1, otherShield: true },
      // The block ending later is not caused by the completion.
      { lockingPending: false, completedLocking: 1, otherShield: false },
    ])).toEqual([false, false, false]);
  });

  it('an un-check before the lift re-arms, and the re-check then fires', () => {
    expect(run([
      { lockingPending: true, taskShield: true },
      { lockingPending: false, completedLocking: 1, taskShield: true },
      { lockingPending: true, completedLocking: 0, taskShield: true },
      { lockingPending: false, completedLocking: 1, taskShield: true },
      { lockingPending: false, completedLocking: 1, taskShield: false },
    ])).toEqual([false, false, false, false, true]);
  });

  it('a stale shield lifted at launch with everything already done is not an unlock', () => {
    expect(run([
      { lockingPending: false, completedLocking: 2, taskShield: true },
      { lockingPending: false, completedLocking: 2, taskShield: false },
    ])).toEqual([false, false]);
  });

  it('several locking items: only the last completion unlocks', () => {
    expect(run([
      { lockingPending: true, completedLocking: 0, taskShield: true },
      { lockingPending: true, completedLocking: 1, taskShield: true },
      { lockingPending: false, completedLocking: 2, taskShield: true },
      { lockingPending: false, completedLocking: 2, taskShield: false },
    ])).toEqual([false, false, false, true]);
  });

  it('a new day with nothing locking is not an unlock', () => {
    expect(run([
      { lockingPending: true, completedLocking: 0, taskShield: true },
      { lockingPending: false, completedLocking: 0, taskShield: false },
    ])).toEqual([false, false]);
  });
});

describe('shouldOfferAfterUnlock', () => {
  const base = { shown: false, legacyOnboardingOfferShown: false, isPremium: false, onboardingVisible: false };

  it('offers once to a free user who has not had a proactive offer', () => {
    expect(shouldOfferAfterUnlock(base)).toBe(true);
    expect(shouldOfferAfterUnlock({ ...base, shown: true })).toBe(false);
  });

  it('never to subscribers or during onboarding', () => {
    expect(shouldOfferAfterUnlock({ ...base, isPremium: true })).toBe(false);
    expect(shouldOfferAfterUnlock({ ...base, onboardingVisible: true })).toBe(false);
  });

  it('skips installs that already had the old end-of-setup offer (stored by earlier builds)', () => {
    // Fixture of the old format: earlier builds stored this key as the JSON
    // boolean `true` (usePersisted) after the end-of-setup paywall.
    const stored = JSON.parse('true') as boolean;
    expect(shouldOfferAfterUnlock({ ...base, legacyOnboardingOfferShown: stored })).toBe(false);
  });
});
