import { describe, expect, it, vi } from 'vitest';
import { createOnboardingBridge, parseOnboardingMessage, type OnboardingBridgeDeps } from './onboardingBridge';

function fakeApp(overrides: Partial<OnboardingBridgeDeps> = {}) {
  const items = new Map<string, unknown>();
  let focus = false;
  const deps: OnboardingBridgeDeps = {
    setVisible: vi.fn(),
    recordSkip: vi.fn(),
    itemExists: id => items.has(id),
    createItem: vi.fn(item => { items.set(item.id, item); }),
    focusActive: () => focus,
    startFocus: vi.fn(async () => { focus = true; return true; }),
    endFocus: vi.fn(async () => { focus = false; }),
    tryNowState: vi.fn(async () => (focus ? 'running' as const : 'offer' as const)),
    appsChosen: vi.fn(async () => undefined),
    focusEndsAt: () => (focus ? 1_700_000_000_000 : undefined),
    recordMilestones: vi.fn(),
    ...overrides,
  };
  return { deps, items };
}

const item = (seq: number, extra: Record<string, unknown> = {}) => ({
  seq, type: 'create_first_item', id: 'item-1', title: '  Finish my homework  ', when: 'today', time: '', origin: 'typed', ...extra,
});
const finish = (seq: number, extra: Record<string, unknown> = {}) => ({
  seq, type: 'finish', replay: false, firstItem: 'typed', firstItemKind: 'task', tryNow: 'started', ...extra,
});

describe('parsing messages from native', () => {
  it.each([
    null, 'x', [], {}, { seq: 0, type: 'end_focus' }, { seq: 1.5, type: 'end_focus' }, { seq: -1, type: 'end_focus' },
    { seq: 1, type: 'unknown' }, { seq: 1, type: 'visibility' }, { seq: 1, type: 'skipped', replay: 'no' },
    { seq: 1, type: 'start_focus', minutes: 25 }, { seq: 1, type: 'start_focus', minutes: '30' },
    item(1, { id: '' }), item(1, { when: 'weekly' }), item(1, { origin: 'chip' }), item(1, { title: 3 }),
    finish(1, { tryNow: 'maybe' }), finish(1, { firstItem: 'other' }), finish(1, { firstItemKind: 'habit' }), finish(1, { replay: undefined }),
  ])('refuses %j', raw => {
    expect(parseOnboardingMessage(raw)).toBeNull();
  });

  it('reads each message type', () => {
    expect(parseOnboardingMessage({ seq: 1, type: 'visibility', visible: true })).toEqual({ seq: 1, type: 'visibility', visible: true });
    expect(parseOnboardingMessage({ seq: 2, type: 'start_focus', minutes: 45 })).toEqual({ seq: 2, type: 'start_focus', minutes: 45 });
    expect(parseOnboardingMessage(item(3, { time: undefined }))).toMatchObject({ type: 'create_first_item', time: '' });
    // A kind without an item is dropped rather than trusted.
    expect(parseOnboardingMessage(finish(4, { firstItem: 'none' }))).toEqual({
      seq: 4, type: 'finish', replay: false, firstItem: 'none', tryNow: 'started',
    });
  });
});

describe('carrying out messages', () => {
  it('creates the first item with the web rules, as React does', async () => {
    const { deps } = fakeApp();
    const bridge = createOnboardingBridge(() => deps);
    expect(await bridge.handle(item(1))).toEqual({ seq: 1, reply: { ok: true } });
    expect(deps.createItem).toHaveBeenCalledWith({ kind: 'task', title: 'Finish my homework', id: 'item-1', origin: 'typed' });

    expect(await bridge.handle(item(2, { id: 'item-2', when: 'daily', time: '7am', origin: 'suggestion' }))).toEqual({ seq: 2, reply: { ok: true } });
    expect(deps.createItem).toHaveBeenLastCalledWith({ kind: 'daily', title: 'Finish my homework', time: '09:00', id: 'item-2', origin: 'suggestion' });
  });

  it('refuses an empty title without creating anything', async () => {
    const { deps } = fakeApp();
    expect(await createOnboardingBridge(() => deps).handle(item(1, { title: '   ' }))).toEqual({ seq: 1, reply: { ok: false, error: 'invalid' } });
    expect(deps.createItem).not.toHaveBeenCalled();
  });

  it('replies to a malformed message, so native never waits forever', async () => {
    const { deps } = fakeApp();
    expect(await createOnboardingBridge(() => deps).handle({ seq: 7, type: 'start_focus', minutes: 5 }))
      .toEqual({ seq: 7, reply: { ok: false, error: 'invalid' } });
    expect(await createOnboardingBridge(() => deps).handle({ type: 'end_focus' })).toBeNull();
  });

  it('reports whether the Try Now lock started', async () => {
    const { deps } = fakeApp({ startFocus: vi.fn(async () => false) });
    expect(await createOnboardingBridge(() => deps).handle({ seq: 1, type: 'start_focus', minutes: 30 }))
      .toEqual({ seq: 1, reply: { ok: true, started: false } });
    expect(deps.startFocus).toHaveBeenCalledWith(30);
  });

  it('records Skip only for a first run', async () => {
    const { deps } = fakeApp();
    const bridge = createOnboardingBridge(() => deps);
    await bridge.handle({ seq: 1, type: 'skipped', replay: true });
    expect(deps.recordSkip).not.toHaveBeenCalled();
    await bridge.handle({ seq: 2, type: 'skipped', replay: false });
    expect(deps.recordSkip).toHaveBeenCalledTimes(1);
  });

  it('records the milestones of a first run, never of a replay', async () => {
    const { deps } = fakeApp();
    const bridge = createOnboardingBridge(() => deps);
    await bridge.handle(finish(1, { replay: true }));
    expect(deps.recordMilestones).not.toHaveBeenCalled();
    await bridge.handle(finish(2));
    expect(deps.recordMilestones).toHaveBeenCalledWith({ firstItem: 'typed', firstItemKind: 'task', tryNow: 'started' });
    expect(deps.recordMilestones).toHaveBeenCalledTimes(1);
  });

  it('reads the live Try Now eligibility', async () => {
    const { deps } = fakeApp();
    const bridge = createOnboardingBridge(() => deps);
    expect(await bridge.handle({ seq: 1, type: 'try_now_state' })).toEqual({ seq: 1, reply: { ok: true, state: 'offer' } });
    await bridge.handle({ seq: 2, type: 'start_focus', minutes: 30 });
    expect(await bridge.handle({ seq: 3, type: 'try_now_state' })).toEqual({ seq: 3, reply: { ok: true, state: 'running', endsAt: 1_700_000_000_000 } });
  });

  it('passes a closed picker on, and refuses a malformed count', async () => {
    const { deps } = fakeApp();
    const bridge = createOnboardingBridge(() => deps);
    expect(await bridge.handle({ seq: 1, type: 'apps_chosen', count: 3, hadSelection: false })).toEqual({ seq: 1, reply: { ok: true } });
    expect(deps.appsChosen).toHaveBeenCalledWith(3, false);
    expect(await bridge.handle({ seq: 2, type: 'apps_chosen', count: -1, hadSelection: false })).toEqual({ seq: 2, reply: { ok: false, error: 'invalid' } });
    expect(await bridge.handle({ seq: 3, type: 'apps_chosen', count: 2 })).toEqual({ seq: 3, reply: { ok: false, error: 'invalid' } });
    expect(deps.appsChosen).toHaveBeenCalledTimes(1);
  });

  it('replies to a finish only after its write resolves', async () => {
    let written: () => void = () => undefined;
    const { deps } = fakeApp({ recordMilestones: vi.fn(() => new Promise<void>(resolve => { written = resolve; })) });
    const bridge = createOnboardingBridge(() => deps);
    let replied = false;
    const pending = bridge.handle(finish(1)).then(r => { replied = true; return r; });
    await new Promise(resolve => setTimeout(resolve, 0));
    expect(replied).toBe(false);
    written();
    expect(await pending).toEqual({ seq: 1, reply: { ok: true } });
  });

  it('passes visibility on and ends the focus lock', async () => {
    const { deps } = fakeApp();
    const bridge = createOnboardingBridge(() => deps);
    await bridge.handle({ seq: 1, type: 'visibility', visible: true });
    await bridge.handle({ seq: 2, type: 'end_focus' });
    expect(deps.setVisible).toHaveBeenCalledWith(true);
    expect(deps.endFocus).toHaveBeenCalledTimes(1);
  });

  it('turns a throwing handler into a failed reply and keeps going', async () => {
    const { deps } = fakeApp({ endFocus: vi.fn(async () => { throw new Error('native'); }) });
    const bridge = createOnboardingBridge(() => deps);
    expect(await bridge.handle({ seq: 1, type: 'end_focus' })).toEqual({ seq: 1, reply: { ok: false, error: 'failed' } });
    expect(await bridge.handle({ seq: 2, type: 'visibility', visible: false })).toEqual({ seq: 2, reply: { ok: true } });
  });

  it('reads the latest app state for every message', async () => {
    let exists = false;
    const createItem = vi.fn();
    const bridge = createOnboardingBridge(() => ({ ...fakeApp().deps, itemExists: () => exists, createItem }));
    exists = true;
    await bridge.handle(item(1));
    expect(createItem).not.toHaveBeenCalled();
  });
});

describe('delivery', () => {
  it('handles messages one at a time in arrival order', async () => {
    const order: string[] = [];
    let release!: () => void;
    const { deps } = fakeApp({
      startFocus: vi.fn(() => new Promise<boolean>(resolve => { release = () => { order.push('focus'); resolve(true); }; })),
      setVisible: vi.fn(visible => { order.push(`visible:${visible}`); }),
    });
    const bridge = createOnboardingBridge(() => deps);
    const first = bridge.handle({ seq: 1, type: 'start_focus', minutes: 60 });
    const second = bridge.handle({ seq: 2, type: 'visibility', visible: false });
    await Promise.resolve();
    await Promise.resolve();
    expect(order).toEqual([]);
    release();
    await Promise.all([first, second]);
    expect(order).toEqual(['focus', 'visible:false']);
  });

  it('handles a number once per page load (event and pull can both bring it)', async () => {
    const { deps } = fakeApp();
    const bridge = createOnboardingBridge(() => deps);
    expect(await bridge.handle(item(1))).not.toBeNull();
    expect(await bridge.handle(item(1))).toBeNull();
    expect(deps.createItem).toHaveBeenCalledTimes(1);
  });

  it('is idempotent across a reload: a redelivered message changes nothing twice', async () => {
    const { deps, items } = fakeApp();
    // The first page carried everything out, but the reload cut off the replies.
    const before = createOnboardingBridge(() => deps);
    await before.handle(item(1));
    await before.handle({ seq: 2, type: 'start_focus', minutes: 30 });
    await before.handle(finish(3));

    const after = createOnboardingBridge(() => deps);
    expect(await after.handle(item(1))).toEqual({ seq: 1, reply: { ok: true } });
    expect(await after.handle({ seq: 2, type: 'start_focus', minutes: 30 })).toEqual({ seq: 2, reply: { ok: true, started: true } });
    expect(await after.handle(finish(3))).toEqual({ seq: 3, reply: { ok: true } });
    expect(items.size).toBe(1);
    expect(deps.createItem).toHaveBeenCalledTimes(1);
    expect(deps.startFocus).toHaveBeenCalledTimes(1);
    // Asked again, and first-value-wins (`revenueAttributes.setOnce`) keeps the values recorded the first time.
    expect(deps.recordMilestones).toHaveBeenCalledTimes(2);
  });
});
