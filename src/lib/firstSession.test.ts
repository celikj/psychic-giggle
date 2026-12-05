import { describe, it, expect, vi, beforeEach } from 'vitest';

// In-memory stand-in for Capacitor Preferences (UserDefaults on device).
const prefs = new Map<string, string>();
vi.mock('@capacitor/preferences', () => ({
  Preferences: {
    get: async ({ key }: { key: string }) => ({ value: prefs.get(key) ?? null }),
    set: async ({ key, value }: { key: string; value: string }) => { prefs.set(key, value); },
  },
}));

import prefs10 from './__fixtures__/preferences-1.0.json';
import {
  FIRST_ITEM_DEFAULT_TIME,
  FIRST_ITEM_MAX_LENGTH,
  FIRST_ITEM_SUGGESTIONS,
  FIRST_LOCKING_KEY,
  TRY_NOW_MINUTES,
  __resetFirstLockingForTests,
  firstShieldProps,
  noteFirstLocking,
  onboardingCompletedProps,
  parseFirstLocking,
  planFirstItem,
  rememberFirstLocking,
  tryNowState,
} from './firstSession';

describe('planFirstItem', () => {
  const draft = { title: '', when: 'today' as const, time: '09:00', fromSuggestion: false };

  it('creates nothing until something is typed or chosen', () => {
    expect(planFirstItem(draft)).toBeNull();
    expect(planFirstItem({ ...draft, title: '   ' })).toBeNull();
  });

  it('today is a locking to-do; every day is a timed locking daily', () => {
    expect(planFirstItem({ ...draft, title: ' Write the essay ' })).toEqual({ kind: 'task', title: 'Write the essay' });
    expect(planFirstItem({ ...draft, title: 'Read', when: 'daily', time: '21:00' })).toEqual({ kind: 'daily', title: 'Read', time: '21:00' });
  });

  it('falls back to the default time for an invalid one, and caps the title', () => {
    expect(planFirstItem({ ...draft, title: 'Read', when: 'daily', time: '25:99' })).toMatchObject({ time: FIRST_ITEM_DEFAULT_TIME });
    expect(planFirstItem({ ...draft, title: 'x'.repeat(200) })!.title).toHaveLength(FIRST_ITEM_MAX_LENGTH);
  });
});

describe('suggestions and lock lengths', () => {
  it('offers ideas, none of them preselected (the field starts empty)', () => {
    expect(FIRST_ITEM_SUGGESTIONS.length).toBeGreaterThan(0);
    expect(FIRST_ITEM_SUGGESTIONS.some(s => 'preselected' in s)).toBe(false);
  });

  it('the try-it-now lock is 30 to 60 minutes', () => {
    expect(Math.min(...TRY_NOW_MINUTES)).toBe(30);
    expect(Math.max(...TRY_NOW_MINUTES)).toBe(60);
  });
});

describe('tryNowState', () => {
  const base = {
    isNativeIOS: true, authorization: 'approved' as const, selectionCount: 3,
    enabled: true, focusActive: false, lockingNow: false,
  };

  it('offers the lock when blocking is set up and nothing is locked', () => {
    expect(tryNowState(base)).toBe('offer');
  });

  it('never without approved access, apps, or off the device', () => {
    expect(tryNowState({ ...base, authorization: 'notDetermined' })).toBe('none');
    expect(tryNowState({ ...base, authorization: 'denied' })).toBe('none');
    expect(tryNowState({ ...base, authorization: 'unavailable' })).toBe('none');
    expect(tryNowState({ ...base, selectionCount: 0 })).toBe('none');
    expect(tryNowState({ ...base, isNativeIOS: false })).toBe('none');
    // Even a running session doesn't count without access.
    expect(tryNowState({ ...base, authorization: 'notDetermined', focusActive: true })).toBe('none');
  });

  it('says the apps are locked when the first item already locks them', () => {
    expect(tryNowState({ ...base, lockingNow: true })).toBe('locked');
    // The switch off: the item doesn't lock, so the lock is offered.
    expect(tryNowState({ ...base, lockingNow: true, enabled: false })).toBe('offer');
  });

  it('shows a running lock first', () => {
    expect(tryNowState({ ...base, focusActive: true, lockingNow: true })).toBe('running');
  });
});

describe('onboardingCompletedProps', () => {
  it('carries user_set only when a first item was created', () => {
    expect(onboardingCompletedProps({ firstItem: 'typed', tryNow: 'started' })).toEqual({ first_item: 'typed', user_set: true, try_now: 'started' });
    expect(onboardingCompletedProps({ firstItem: 'suggestion', tryNow: 'locked_by_item' })).toMatchObject({ user_set: true });
    expect(onboardingCompletedProps({ firstItem: 'none', tryNow: 'declined' }).user_set).toBeUndefined();
  });
});

describe('tl_first_locking', () => {
  beforeEach(() => {
    prefs.clear();
    __resetFirstLockingForTests();
  });

  it('parses only the expected shape', () => {
    expect(parseFirstLocking(null)).toBeNull();
    expect(parseFirstLocking('not json')).toBeNull();
    expect(parseFirstLocking('{"user_set":"yes"}')).toBeNull();
    expect(parseFirstLocking('{"user_set":false}')).toEqual({ user_set: false });
  });

  it('an install from 1.0 has no record: first_shield_applied leaves user_set out, and nothing is written', async () => {
    for (const [k, v] of Object.entries(prefs10)) prefs.set(k, v as string);
    expect(prefs.has(FIRST_LOCKING_KEY)).toBe(false);
    expect(await firstShieldProps('tasks', false)).toEqual({ context: 'tasks', try_now: false, user_set: undefined });
    expect(prefs.has(FIRST_LOCKING_KEY)).toBe(false);
    // The 1.0 data itself is untouched.
    for (const [k, v] of Object.entries(prefs10)) expect(prefs.get(k)).toBe(v);
  });

  it('keeps the first item\'s user_set, never a later one', async () => {
    await rememberFirstLocking(false);
    await rememberFirstLocking(true);
    expect(JSON.parse(prefs.get(FIRST_LOCKING_KEY)!)).toEqual({ user_set: false });
    __resetFirstLockingForTests();
    expect(await firstShieldProps('focus', true)).toEqual({ context: 'focus', try_now: true, user_set: false });
  });

  it('is known at once, before the write lands', async () => {
    const remembering = rememberFirstLocking(true);
    expect(await firstShieldProps('tasks', false)).toMatchObject({ user_set: true });
    await remembering;
  });

  it('is written only when first_block_created fires now', async () => {
    noteFirstLocking(Promise.resolve(true), false);
    // A shield applied in the same moment waits for the answer.
    expect(await firstShieldProps('tasks', false)).toMatchObject({ user_set: false });
    expect(JSON.parse(prefs.get(FIRST_LOCKING_KEY)!)).toEqual({ user_set: false });
  });

  it('a pre-update install whose first locking item came before this build never gets one', async () => {
    // Its first_block_created was sent by an earlier build (tl_telemetry_once),
    // so the next locking item's trackOnce resolves false.
    for (const [k, v] of Object.entries(prefs10)) prefs.set(k, v as string);
    prefs.set('tl_telemetry_once', '["first_block_created"]');
    noteFirstLocking(Promise.resolve(false), true);
    expect(await firstShieldProps('tasks', false)).toEqual({ context: 'tasks', try_now: false, user_set: undefined });
    expect(prefs.has(FIRST_LOCKING_KEY)).toBe(false);
    // A failed check keeps nothing either.
    noteFirstLocking(Promise.reject(new Error('storage')), true);
    expect(await firstShieldProps('tasks', false)).toMatchObject({ user_set: undefined });
    expect(prefs.has(FIRST_LOCKING_KEY)).toBe(false);
  });

  it('a stored value from an earlier session wins', async () => {
    prefs.set(FIRST_LOCKING_KEY, '{"user_set":false}');
    await rememberFirstLocking(true);
    expect(await firstShieldProps('tasks', false)).toMatchObject({ user_set: false });
    expect(prefs.get(FIRST_LOCKING_KEY)).toBe('{"user_set":false}');
  });
});
