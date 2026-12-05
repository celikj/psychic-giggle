import { describe, it, expect, vi } from 'vitest';
import prefs11 from './__fixtures__/preferences-1.1.json';
import {
  createRevenueAttributes,
  sanitizeAttributes,
  parseSent,
  attributeUpdate,
  RC_ATTRIBUTES_KEY,
  RC_ATTRIBUTE_VALUES,
} from './revenueAttributes';

function memoryStore(seed: Record<string, string> = {}) {
  const data = new Map(Object.entries(seed));
  return {
    data,
    store: {
      get: async ({ key }: { key: string }) => ({ value: data.get(key) ?? null }),
      set: async ({ key, value }: { key: string; value: string }) => { data.set(key, value); },
    },
  };
}

describe('sanitizeAttributes', () => {
  it('keeps only the listed keys with their allowed values', () => {
    expect(sanitizeAttributes({
      tl_onboarding: 'completed',
      tl_first_item: 'typed',
      tl_try_now: 'locked_by_item',
      tl_first_shield: 'focus',
      tl_paywall_dismiss: 'too_expensive',
      tl_install_week: '2026-W49',
    })).toEqual({
      tl_onboarding: 'completed',
      tl_first_item: 'typed',
      tl_try_now: 'locked_by_item',
      tl_first_shield: 'focus',
      tl_paywall_dismiss: 'too_expensive',
      tl_install_week: '2026-W49',
    });
  });

  it('drops free text, unknown keys, reserved keys and unknown install weeks', () => {
    expect(sanitizeAttributes({
      tl_first_item: 'Send the invoice',
      $email: 'someone@example.com',
      tl_app: 'Instagram',
      tl_onboarding: 3,
      tl_install_week: 'unknown',
    })).toEqual({});
    expect(sanitizeAttributes({ tl_install_week: 'pre' })).toEqual({ tl_install_week: 'pre' });
    expect(sanitizeAttributes({ tl_install_week: '2026-12-04' })).toEqual({});
  });

  it('allows only short enum values (no PII can fit the list)', () => {
    for (const values of Object.values(RC_ATTRIBUTE_VALUES)) {
      for (const v of values) expect(v).toMatch(/^[a-z_]{2,20}$/);
    }
  });
});

describe('parseSent and attributeUpdate', () => {
  it('reads a stored record and starts over on anything else', () => {
    expect(parseSent(null)).toEqual({ v: 1, sent: {}, pending: {} });
    expect(parseSent('nope')).toEqual({ v: 1, sent: {}, pending: {} });
    expect(parseSent('{"v":2,"sent":{}}')).toEqual({ v: 1, sent: {}, pending: {} });
    expect(parseSent('{"v":1,"sent":{"tl_onboarding":"completed","tl_x":"y"}}'))
      .toEqual({ v: 1, sent: { tl_onboarding: 'completed' }, pending: {} });
  });

  it('writes only what changed', () => {
    expect(attributeUpdate({ tl_onboarding: 'completed' }, { tl_onboarding: 'completed' })).toBeNull();
    expect(attributeUpdate({ tl_onboarding: 'completed', tl_try_now: 'started' }, { tl_onboarding: 'completed' }))
      .toEqual({ tl_try_now: 'started' });
  });
});

describe('createRevenueAttributes', () => {
  it('upgrading from 1.1 (no record yet): writes once connected, and leaves every other key alone', async () => {
    const seed = prefs11 as Record<string, string>;
    expect(seed[RC_ATTRIBUTES_KEY]).toBeUndefined();
    const { data, store } = memoryStore(seed);
    const attrs = createRevenueAttributes(store);
    const write = vi.fn(async () => {});
    await attrs.set({ tl_install_week: 'pre' });
    expect(write).not.toHaveBeenCalled();
    await attrs.connect(write);
    expect(write).toHaveBeenCalledWith({ tl_install_week: 'pre' });
    for (const [k, v] of Object.entries(seed)) expect(data.get(k)).toBe(v);
  });

  it('writes each value once, and again only when it changes', async () => {
    const { store } = memoryStore();
    const attrs = createRevenueAttributes(store);
    const write = vi.fn(async () => {});
    await attrs.connect(write);
    await attrs.set({ tl_onboarding: 'completed', tl_first_item: 'typed' });
    await attrs.set({ tl_onboarding: 'completed' });
    await attrs.set({ tl_first_item: 'typed', tl_try_now: 'started' });
    expect(write.mock.calls).toEqual([
      [{ tl_onboarding: 'completed', tl_first_item: 'typed' }],
      [{ tl_try_now: 'started' }],
    ]);
  });

  it('setOnce keeps the first value of a milestone, before and after it is confirmed', async () => {
    const { store } = memoryStore();
    const attrs = createRevenueAttributes(store);
    await attrs.setOnce({ tl_onboarding: 'skipped' });
    await attrs.setOnce({ tl_onboarding: 'completed', tl_first_item: 'none' });
    const write = vi.fn(async () => {});
    await attrs.connect(write);
    await attrs.setOnce({ tl_onboarding: 'completed', tl_first_item: 'typed' });
    expect(write.mock.calls).toEqual([[{ tl_onboarding: 'skipped', tl_first_item: 'none' }]]);
  });

  it('remembers confirmed values across launches', async () => {
    const { store } = memoryStore();
    const first = createRevenueAttributes(store);
    await first.connect(async () => {});
    await first.set({ tl_first_shield: 'tasks' });

    const write = vi.fn(async () => {});
    const next = createRevenueAttributes(store);
    await next.connect(write);
    await next.set({ tl_first_shield: 'tasks' });
    expect(write).not.toHaveBeenCalled();
  });

  it('swallows errors and tries an unconfirmed value again later, even after a restart', async () => {
    const { store } = memoryStore();
    const attrs = createRevenueAttributes(store);
    const failing = vi.fn(async () => { throw new Error('offline'); });
    await attrs.connect(failing);
    await expect(attrs.set({ tl_paywall_dismiss: 'maybe_later' })).resolves.toBeUndefined();
    expect(failing).toHaveBeenCalledTimes(1);

    // The app was closed; the next launch connects and writes it.
    const write = vi.fn(async () => {});
    const relaunched = createRevenueAttributes(store);
    await relaunched.connect(write);
    expect(write).toHaveBeenCalledWith({ tl_paywall_dismiss: 'maybe_later' });
  });

  it('survives storage that fails', async () => {
    const broken = {
      get: async () => { throw new Error('no'); },
      set: async () => { throw new Error('no'); },
    };
    const attrs = createRevenueAttributes(broken);
    const write = vi.fn(async () => {});
    await attrs.connect(write);
    await expect(attrs.set({ tl_onboarding: 'skipped' })).resolves.toBeUndefined();
    expect(write).toHaveBeenCalledWith({ tl_onboarding: 'skipped' });
  });

  it('never writes anything when it is never connected (web, e2e)', async () => {
    const { store } = memoryStore();
    const attrs = createRevenueAttributes(store);
    const write = vi.fn(async () => {});
    await attrs.set({ tl_onboarding: 'completed', tl_install_week: '2026-W49' });
    expect(write).not.toHaveBeenCalled();
  });
});
