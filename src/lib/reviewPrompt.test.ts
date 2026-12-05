import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import prefs10 from './__fixtures__/preferences-1.0.json';
import prefs11 from './__fixtures__/preferences-1.1.json';
import {
  reviewBlockedBy,
  requestIfAllowed,
  recordUnlockDay,
  recordRequest,
  parseReviewState,
  loadReviewState,
  EMPTY_REVIEW_STATE,
  REVIEW_STATE_KEY,
  REVIEW_MIN_UNLOCK_DAYS,
  REVIEW_MIN_GAP_DAYS,
  REVIEW_QUIET_MS,
  type ReviewMoment,
  type ReviewState,
} from './reviewPrompt';

const NOW = new Date('2026-12-05T18:00:00').getTime();
const DAY = 24 * 3600_000;
const engaged: ReviewState = { ...EMPTY_REVIEW_STATE, unlockDays: REVIEW_MIN_UNLOCK_DAYS, lastUnlockDay: '2026-12-05' };

const moment = (o: Partial<ReviewMoment> = {}): ReviewMoment => ({
  trigger: 'unlock_day',
  state: engaged,
  version: '1.2.0',
  now: NOW,
  paywallOpen: false,
  paywallClosedAt: null,
  onboardingVisible: false,
  onboardingClosedAt: null,
  errorAt: null,
  shieldOn: false,
  ...o,
});

describe('reviewBlockedBy', () => {
  it('allows a request at a positive moment for an engaged install', () => {
    expect(reviewBlockedBy(moment())).toBeNull();
  });

  it('needs enough days with an unlock first', () => {
    const few = { ...engaged, unlockDays: REVIEW_MIN_UNLOCK_DAYS - 1 };
    expect(reviewBlockedBy(moment({ state: few }))).toBe('too_few_days');
  });

  it('asks at most once per app version', () => {
    const asked = recordRequest(engaged, NOW - 400 * DAY, '1.2.0');
    expect(reviewBlockedBy(moment({ state: asked }))).toBe('same_version');
    expect(reviewBlockedBy(moment({ state: asked, version: '1.3.0' }))).toBeNull();
  });

  it('keeps the minimum gap between requests, also across versions', () => {
    const asked = recordRequest(engaged, NOW - (REVIEW_MIN_GAP_DAYS - 1) * DAY, '1.1.0');
    expect(reviewBlockedBy(moment({ state: asked }))).toBe('too_soon');
    const longAgo = recordRequest(engaged, NOW - REVIEW_MIN_GAP_DAYS * DAY, '1.1.0');
    expect(reviewBlockedBy(moment({ state: longAgo }))).toBeNull();
    // A clock set back can't prove the gap.
    const future = recordRequest(engaged, NOW + DAY, '1.1.0');
    expect(reviewBlockedBy(moment({ state: future }))).toBe('too_soon');
  });

  it('never right after the paywall or the dismiss question', () => {
    expect(reviewBlockedBy(moment({ paywallOpen: true }))).toBe('paywall');
    expect(reviewBlockedBy(moment({ paywallClosedAt: NOW - 60_000 }))).toBe('paywall');
    expect(reviewBlockedBy(moment({ paywallClosedAt: NOW - REVIEW_QUIET_MS }))).toBeNull();
  });

  it('never during or right after onboarding', () => {
    expect(reviewBlockedBy(moment({ onboardingVisible: true }))).toBe('onboarding');
    expect(reviewBlockedBy(moment({ onboardingClosedAt: NOW - 5_000 }))).toBe('onboarding');
    expect(reviewBlockedBy(moment({ onboardingClosedAt: NOW - REVIEW_QUIET_MS - 1 }))).toBeNull();
  });

  it('never right after an error', () => {
    expect(reviewBlockedBy(moment({ errorAt: NOW - 1_000 }))).toBe('error');
    expect(reviewBlockedBy(moment({ errorAt: NOW - REVIEW_QUIET_MS }))).toBeNull();
  });

  it('never while a shield is up (the user may have just come from a block screen)', () => {
    expect(reviewBlockedBy(moment({ shieldOn: true }))).toBe('shield');
  });
});

describe('requestIfAllowed', () => {
  it('asks iOS and records the request only when native reports it made', async () => {
    let asked = 0;
    const made = await requestIfAllowed(moment(), async () => { asked += 1; return true; });
    expect(asked).toBe(1);
    expect(made).toMatchObject({ blocked: null, requested: true });
    expect(made.state).toMatchObject({ lastRequestedAt: NOW, lastRequestedVersion: '1.2.0' });
  });

  it('uses up nothing when native could not make the request (no foreground scene)', async () => {
    const notMade = await requestIfAllowed(moment(), async () => false);
    expect(notMade).toMatchObject({ blocked: null, requested: false });
    expect(notMade.state).toEqual(engaged);
    // A rejected call counts as not made, too.
    const failed = await requestIfAllowed(moment(), async () => { throw new Error('plugin'); });
    expect(failed.requested).toBe(false);
    expect(failed.state).toEqual(engaged);
  });

  it('does not ask iOS at all when the rules say no', async () => {
    let asked = 0;
    const out = await requestIfAllowed(moment({ shieldOn: true }), async () => { asked += 1; return true; });
    expect(asked).toBe(0);
    expect(out).toMatchObject({ blocked: 'shield', requested: false, state: engaged });
  });
});

describe('recordUnlockDay', () => {
  it('counts each local day once', () => {
    let s = EMPTY_REVIEW_STATE;
    s = recordUnlockDay(s, '2026-12-01');
    s = recordUnlockDay(s, '2026-12-01');
    s = recordUnlockDay(s, '2026-12-03');
    expect(s).toMatchObject({ unlockDays: 2, lastUnlockDay: '2026-12-03' });
    s = recordUnlockDay(s, '2027-01-01');
    expect(s.unlockDays).toBe(3);
  });
});

describe('stored state', () => {
  it('is absent in 1.0 and 1.1 data: no unlock days yet, never asked', async () => {
    for (const fixture of [prefs10, prefs11] as Record<string, string>[]) {
      expect(fixture[REVIEW_STATE_KEY]).toBeUndefined();
      const store = { get: async ({ key }: { key: string }) => ({ value: fixture[key] ?? null }) };
      expect(await loadReviewState(store)).toEqual(EMPTY_REVIEW_STATE);
    }
  });

  it('round-trips, and starts over on anything unreadable (which only delays a request)', () => {
    const s = recordRequest(recordUnlockDay(EMPTY_REVIEW_STATE, '2026-12-05'), NOW, '1.2.0');
    expect(parseReviewState(JSON.stringify(s))).toEqual(s);
    expect(parseReviewState('{oops')).toEqual(EMPTY_REVIEW_STATE);
    expect(parseReviewState('{"v":2}')).toEqual(EMPTY_REVIEW_STATE);
    expect(parseReviewState('{"v":1,"unlockDays":-3,"lastUnlockDay":"x"}')).toEqual(EMPTY_REVIEW_STATE);
  });

  it('survives storage that fails', async () => {
    expect(await loadReviewState({ get: async () => { throw new Error('no'); } })).toEqual(EMPTY_REVIEW_STATE);
  });
});

describe('native method', () => {
  const swift = readFileSync(resolve(__dirname, '../../ios/App/App/ScreenTimePlugin.swift'), 'utf8');
  it('is registered on the ScreenTime plugin and answers `requested`, false without a foreground scene', () => {
    expect(swift).toMatch(/guard let scene else \{\s*call\.resolve\(\["requested": false\]\)/);
    expect(swift).toContain('CAPPluginMethod(name: "requestReview"');
    expect(swift).toContain('@objc func requestReview(_ call: CAPPluginCall)');
    expect(swift).toContain('AppStore.requestReview(in: scene)');
    expect(swift).toContain('"requested"');
  });

  it('has no "do you like the app?" gate in front of it', () => {
    const ts = readFileSync(resolve(__dirname, '../hooks/useReviewPrompt.ts'), 'utf8');
    expect(ts).not.toMatch(/enjoy|like the app|rate us/i);
  });
});
