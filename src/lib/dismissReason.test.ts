import { describe, it, expect } from 'vitest';
import prefs10 from './__fixtures__/preferences-1.0.json';
import prefs11 from './__fixtures__/preferences-1.1.json';
import {
  shouldAskDismissReason,
  answerToSend,
  parseAsked,
  loadAsked,
  DISMISS_REASONS,
  DISMISS_REASON_COPY,
  DISMISS_REASON_KEY,
  ASKED_VALUE,
  type AskInputs,
} from './dismissReason';
import { APP_DISPLAY_NAME } from './appName';

const base: AskInputs = {
  via: 'close', source: 'locking', trigger: 'limit', converted: false, asked: false, isPremium: false,
  purchaseInFlight: false, purchasePending: false,
};

function store(seed: Record<string, string>) {
  return { get: async ({ key }: { key: string }) => ({ value: seed[key] ?? null }) };
}

describe('shouldAskDismissReason', () => {
  it('asks after the close button on a paywall the user hit or opened', () => {
    for (const source of ['locking', 'daily', 'settings', 'stats'] as const) {
      expect(shouldAskDismissReason({ ...base, source })).toBe(true);
    }
    expect(shouldAskDismissReason({ ...base, source: 'settings', trigger: 'user' })).toBe(true);
  });

  it('never after a proactive paywall: the D11 first-unlock offer, so it is not two interruptions in a row', () => {
    expect(shouldAskDismissReason({ ...base, source: 'first_unlock', trigger: 'proactive' })).toBe(false);
  });

  it('never after the day-7 weekly report\'s paywall (proactive), but yes after "See Premium" of a report the user opened', () => {
    // The report the app showed on day 7 was unasked for; its paywall's close is the second interruption already.
    expect(shouldAskDismissReason({ ...base, source: 'weekly_report', trigger: 'proactive' })).toBe(false);
    // A report opened from Settings was the user's idea: the question stays.
    expect(shouldAskDismissReason({ ...base, source: 'weekly_report', trigger: 'user' })).toBe(true);
  });

  it('decides on the trigger alone, whatever the source: a proactive close never asks, a limit\'s close does', () => {
    for (const source of ['locking', 'daily', 'settings', 'stats', 'first_unlock', 'weekly_report'] as const) {
      expect(shouldAskDismissReason({ ...base, source, trigger: 'proactive' }), source).toBe(false);
    }
    expect(shouldAskDismissReason({ ...base, trigger: 'limit' })).toBe(true);
  });

  it('never after "Add without locking", a purchase, or for Premium', () => {
    expect(shouldAskDismissReason({ ...base, via: 'without_locking' })).toBe(false);
    expect(shouldAskDismissReason({ ...base, converted: true })).toBe(false);
    expect(shouldAskDismissReason({ ...base, isPremium: true })).toBe(false);
  });

  it('never while a purchase or restore is still running (it may yet succeed)', () => {
    expect(shouldAskDismissReason({ ...base, purchaseInFlight: true })).toBe(false);
  });

  it('never after a purchase on that paywall ended pending (Ask to Buy)', () => {
    expect(shouldAskDismissReason({ ...base, purchasePending: true })).toBe(false);
  });

  it('at most once per install', () => {
    expect(shouldAskDismissReason({ ...base, asked: true })).toBe(false);
  });
});

describe('the asked flag', () => {
  it('is absent in 1.0 and 1.1 data, which means not asked yet', async () => {
    expect((prefs10 as Record<string, string>)[DISMISS_REASON_KEY]).toBeUndefined();
    expect((prefs11 as Record<string, string>)[DISMISS_REASON_KEY]).toBeUndefined();
    expect(await loadAsked(store(prefs10))).toEqual({ asked: false });
    expect(await loadAsked(store(prefs11))).toEqual({ asked: false });
  });

  it('counts any stored value as asked, an unreadable one included', async () => {
    expect(parseAsked(ASKED_VALUE)).toEqual({ asked: true });
    expect(parseAsked('{broken')).toEqual({ asked: true });
    expect(await loadAsked(store({ ...prefs11, [DISMISS_REASON_KEY]: ASKED_VALUE }))).toEqual({ asked: true });
  });

  it('does not ask when storage cannot be read', async () => {
    const broken = { get: async () => { throw new Error('no'); } };
    expect(await loadAsked(broken)).toEqual({ asked: true });
  });
});

describe('copy', () => {
  it('has a label for every reason, and the name only from the single source', () => {
    for (const r of DISMISS_REASONS) expect(DISMISS_REASON_COPY.choices[r]).toBeTruthy();
    expect(DISMISS_REASON_COPY.body).toContain(APP_DISPLAY_NAME);
  });

  it('reasons are short snake_case enums', () => {
    for (const r of DISMISS_REASONS) expect(r).toMatch(/^[a-z]+(_[a-z]+)*$/);
  });
});

describe('answerToSend', () => {
  const asking = { source: 'locking' as const, trigger: 'limit', itemType: undefined };

  it('reports the answer with the paywall context', () => {
    expect(answerToSend(asking, 'maybe_later', false)).toEqual({ reason: 'maybe_later', source: 'locking', trigger: 'limit', item_type: undefined });
    expect(answerToSend({ source: 'stats' as const, trigger: 'user', itemType: 'habit' }, 'skipped', false))
      .toEqual({ reason: 'skipped', source: 'stats', trigger: 'user', item_type: 'habit' });
  });

  it('sends nothing once the user became Premium while it was open, or with no question open', () => {
    expect(answerToSend(asking, 'too_expensive', true)).toBeNull();
    expect(answerToSend(null, 'too_expensive', false)).toBeNull();
  });
});
