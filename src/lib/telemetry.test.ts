import { describe, it, expect, vi, beforeEach } from 'vitest';

// In-memory stand-in for Capacitor Preferences (UserDefaults on device).
const store = new Map<string, string>();
vi.mock('@capacitor/preferences', () => ({
  Preferences: {
    get: async ({ key }: { key: string }) => ({ value: store.get(key) ?? null }),
    set: async ({ key, value }: { key: string; value: string }) => { store.set(key, value); },
  },
}));

import { telemetry, sanitizeProps, FUNNEL_EVENTS, __resetTelemetryForTests, type TelemetryProvider, type TelemetryValue } from './telemetry';

function recorder() {
  const events: { event: string; props?: Record<string, TelemetryValue> }[] = [];
  const provider: TelemetryProvider = {
    name: 'test',
    init: () => true,
    track: (event, props) => { events.push({ event, props }); },
  };
  return { events, provider };
}

describe('telemetry', () => {
  beforeEach(() => store.clear());

  it('sends nothing when no provider is active', () => {
    __resetTelemetryForTests([]);
    expect(() => telemetry.track('paywall_viewed', { source: 'settings' })).not.toThrow();
  });

  it('fans an event out to every active provider with sanitized props', () => {
    const a = recorder();
    const b = recorder();
    __resetTelemetryForTests([a.provider, b.provider]);
    telemetry.track('paywall_viewed', { source: 'onboarding', skipped: undefined });
    expect(a.events).toEqual([{ event: 'paywall_viewed', props: { source: 'onboarding' } }]);
    expect(b.events).toEqual(a.events);
  });

  it('keeps going when one provider throws', () => {
    const good = recorder();
    const bad: TelemetryProvider = { name: 'bad', init: () => true, track: () => { throw new Error('boom'); } };
    __resetTelemetryForTests([bad, good.provider]);
    telemetry.track('restore_started');
    expect(good.events).toHaveLength(1);
  });

  it('trackOnce fires a milestone once per install, even across concurrent calls', async () => {
    const r = recorder();
    __resetTelemetryForTests([r.provider]);
    await Promise.all([
      telemetry.trackOnce('first_block_created', { type: 'task' }),
      telemetry.trackOnce('first_block_created', { type: 'daily' }),
    ]);
    await telemetry.trackOnce('first_block_created', { type: 'task' });
    expect(r.events).toEqual([{ event: 'first_block_created', props: { type: 'task' } }]);

    // A fresh session (module state reset) still remembers it via storage.
    __resetTelemetryForTests([r.provider]);
    await telemetry.trackOnce('first_block_created', { type: 'task' });
    expect(r.events).toHaveLength(1);
  });

  it('reports only the error name, once per kind per session', () => {
    const r = recorder();
    __resetTelemetryForTests([r.provider]);
    const err = new SyntaxError('JSON Parse error: Unexpected identifier "my secret task"');
    telemetry.trackError('unhandled_rejection', err);
    telemetry.trackError('unhandled_rejection', err);
    telemetry.trackError('boundary', new TypeError('x'));
    expect(r.events).toEqual([
      { event: 'app_error', props: { kind: 'unhandled_rejection', name: 'SyntaxError' } },
      { event: 'app_error', props: { kind: 'boundary', name: 'TypeError' } },
    ]);
    expect(JSON.stringify(r.events)).not.toContain('secret');
  });
});

describe('sanitizeProps', () => {
  it('drops empty values and non-finite numbers, clamps long strings', () => {
    expect(sanitizeProps({ a: null, b: undefined, c: NaN, d: 3, e: true })).toEqual({ d: 3, e: true });
    expect((sanitizeProps({ s: 'x'.repeat(500) })!.s as string).length).toBe(100);
    expect(sanitizeProps({})).toBeUndefined();
  });
});

describe('FUNNEL_EVENTS', () => {
  it('has no duplicates and uses snake_case', () => {
    expect(new Set(FUNNEL_EVENTS).size).toBe(FUNNEL_EVENTS.length);
    for (const e of FUNNEL_EVENTS) expect(e).toMatch(/^[a-z]+(_[a-z]+)*$/);
  });
});
