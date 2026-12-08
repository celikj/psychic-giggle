/**
 * The Blocker handover's two halves (P3-04b, src/lib/blockerWriter.ts):
 *
 * - `blockerDrivenNatively`, the platform flag of steps 3 to 5: false in the
 *   browser build, where the web layer's effects drive; true on iOS, where
 *   `ShieldCoordinator` does and those effects return early. The same
 *   contract as itemWriter.ts and taskWriter.ts.
 * - `createBlockerWriter` and `forwardBlocker` (step 5): the two web callers
 *   a device still has, the onboarding channel's three handlers and the React
 *   intro's fallback, hand their request to the `Blocker` plugin after the web
 *   writes of the key still on their way have landed, in the order made, and
 *   never write the key here, as `taskWriter.ts` does for to-dos.
 *
 * And, read as text, where the five keys are read-only and where the web
 * effects stop: the guards that make the coordinator the only driver.
 */
import { describe, it, expect, vi, beforeEach } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import type { BlockerOutcome, BlockerRequest } from '../native/blocker';

const h = vi.hoisted(() => ({
  platform: 'web' as string,
  apply: vi.fn(),
}));

vi.mock('@capacitor/core', () => ({
  Capacitor: {
    getPlatform: () => h.platform,
    isNativePlatform: () => h.platform !== 'web',
  },
  registerPlugin: () => ({ apply: h.apply, takeFirstShield: async () => ({}) }),
}));

import { blockerDrivenNatively, blockerWriter, createBlockerWriter, forwardBlocker, KEY_OF_REQUEST } from './blockerWriter';

const start: BlockerRequest = { kind: 'start_focus', minutes: 30, tryNow: true };
const cancel: BlockerRequest = { kind: 'cancel_focus', reason: 'cancelled' };
const chosen: BlockerRequest = { kind: 'apps_chosen', count: 3, hadSelection: false };

/** Lets every promise step of the writer's chain run. */
const settle = async () => { for (let n = 0; n < 5; n++) await new Promise(r => setTimeout(r, 0)); };

describe('blockerDrivenNatively', () => {
  beforeEach(() => {
    h.platform = 'web';
  });

  it('is false in the browser build', () => {
    expect(blockerDrivenNatively).toBe(false);
  });

  it('is true on iOS, where the coordinator drives', async () => {
    vi.resetModules();
    h.platform = 'ios';
    const ios = await import('./blockerWriter');
    expect(ios.blockerDrivenNatively).toBe(true);
  });
});

describe('createBlockerWriter', () => {
  it('waits for the web writes of the request\'s key, and answers what native did', async () => {
    const settled = vi.fn(async () => undefined);
    const apply = vi.fn(async () => ({ started: true }));
    const writer = createBlockerWriter({ apply, settled });
    const outcome = writer.forward(start);
    await settle();
    expect(settled).toHaveBeenCalledWith(KEY_OF_REQUEST.start_focus);
    expect(settled).toHaveBeenCalledWith('tl_focus');
    expect(apply).toHaveBeenCalledWith(start);
    expect(await outcome).toEqual({ started: true });
  });

  it('keeps the order made: a start and its end, a first selection and the next', async () => {
    const stored: Array<() => void> = [];
    const apply = vi.fn((_request: BlockerRequest) => new Promise<BlockerOutcome>(resolve => { stored.push(() => resolve(undefined)); }));
    const settled = vi.fn(async () => undefined);
    const writer = createBlockerWriter({ apply, settled });
    writer.forward(start);
    writer.forward(cancel);
    writer.forward(chosen);
    await settle();
    // The second waits for the first to be stored: native reads the session the first wrote.
    expect(apply).toHaveBeenCalledTimes(1);
    stored.shift()!();
    await settle();
    expect(apply).toHaveBeenNthCalledWith(2, cancel);
    expect(settled).toHaveBeenLastCalledWith('tl_focus');
    stored.shift()!();
    await settle();
    expect(apply).toHaveBeenNthCalledWith(3, chosen);
    expect(settled).toHaveBeenLastCalledWith('tl_screentime_enabled');
  });

  it('drops a request native refuses without rejecting, answers undefined, and the next one still goes', async () => {
    const apply = vi.fn()
      .mockRejectedValueOnce(Object.assign(new Error('"Blocker.apply()" is not implemented on ios'), { code: 'UNIMPLEMENTED' }))
      .mockResolvedValue({});
    const settled = vi.fn(async () => undefined);
    const writer = createBlockerWriter({ apply, settled });
    const first = writer.forward(start);
    const second = writer.forward(cancel);
    await settle();
    expect(await first).toBeUndefined();
    expect(await second).toEqual({});
    expect(apply).toHaveBeenCalledTimes(2);
  });

  it('drops a request whose wait for a web write fails: whether that write landed is unknown, so native is not asked', async () => {
    const apply = vi.fn(async () => ({}));
    const settled = vi.fn().mockRejectedValueOnce(new Error('bridge')).mockResolvedValue(undefined);
    const writer = createBlockerWriter({ apply, settled });
    const outcome = writer.forward(start);
    await settle();
    expect(await outcome).toBeUndefined();
    expect(apply).not.toHaveBeenCalled();
  });
});

describe('forwardBlocker', () => {
  beforeEach(() => {
    h.apply.mockReset();
    h.platform = 'web';
  });

  it('answers null in the browser build and forwards nothing', async () => {
    expect(blockerDrivenNatively).toBe(false);
    expect(forwardBlocker(start)).toBeNull();
    await settle();
    expect(h.apply).not.toHaveBeenCalled();
  });

  it('answers native\'s outcome on iOS, and forwards to the Blocker plugin as apply(request)', async () => {
    vi.resetModules();
    h.platform = 'ios';
    h.apply.mockResolvedValue({ started: true });
    const ios = await import('./blockerWriter');
    expect(ios.blockerDrivenNatively).toBe(true);
    const outcome = ios.forwardBlocker(start);
    expect(await outcome).toEqual({ started: true });
    await settle();
    expect(h.apply.mock.calls.map(call => call[0])).toEqual([start]);
  });

  it('the writer forwardBlocker uses is the exported one', () => {
    expect(typeof blockerWriter.forward).toBe('function');
  });
});

describe('the keys and the effects the handover makes the web layer give up (P3-04b, step 5)', () => {
  const read = (path: string) => readFileSync(fileURLToPath(new URL(path, import.meta.url)), 'utf8');
  const useStore = read('../hooks/useStore.ts');
  const useScreenTime = read('../hooks/useScreenTime.ts');
  const app = read('../App.tsx');
  const intro = read('../components/Onboarding.tsx');

  it('the five keys are read-only where the coordinator drives', () => {
    for (const [file, keys] of [
      [useStore, ['tl_focus', 'tl_schedules', 'tl_strict', 'tl_focus_telemetry']],
      [useScreenTime, ['tl_screentime_enabled']],
    ] as const) {
      for (const key of keys) {
        expect(file).toMatch(new RegExp(`usePersisted<[^>]+>\\('${key}', [^)]*\\{ readOnly: blockerDrivenNatively \\}\\)`));
      }
    }
  });

  it("App.tsx's sync effect and the focus-runout effect return early where the coordinator drives", () => {
    expect(app).toMatch(/if \(!store\.ready \|\| !store\.emergencyReady \|\| blockerDrivenNatively\) return;\s+st\.sync\(\{/);
    const runout = app.slice(app.indexOf('const prevFocusActive = useRef(focusActive);'), app.indexOf('// Keep native scheduled-block DeviceActivity schedules'));
    expect(runout.startsWith('const prevFocusActive')).toBe(true);
    expect(runout).toMatch(/useEffect\(\(\) => \{\s+if \(blockerDrivenNatively\) return;\s+const session = store\.focusSession;/);
  });

  it("useStore's focus-end report does nothing where the coordinator reports it", () => {
    expect(useStore).toMatch(/if \(!focusReady \|\| !focusMarkerReady \|\| blockerDrivenNatively\) return;/);
  });

  it("useScreenTime's drivers are the browser build's, and its chooseApps hands the first selection to the bridge", () => {
    expect(useScreenTime).toMatch(/const setEnabled = useCallback\(async[\s\S]*?\{\s+(?:\/\/[^\n]*\n\s+)*if \(blockerDrivenNatively\) return;/);
    expect(useScreenTime).toMatch(/const startFocus = useCallback\(async[\s\S]*?\{\s+(?:\/\/[^\n]*\n\s+)*if \(!isNativeIOS \|\| blockerDrivenNatively\) return true;/);
    expect(useScreenTime).toMatch(/const cancelFocus = useCallback\(async \(id: string\) => \{\s+if \(!isNativeIOS \|\| blockerDrivenNatively\) return;/);
    expect(useScreenTime).toMatch(/const startEmergencyPass = useCallback\(async \(durationMinutes: number\) => \{\s+if \(!isNativeIOS \|\| blockerDrivenNatively\) return;/);
    expect(useScreenTime).toMatch(/const sync = useCallback\(async[\s\S]*?if \(!isNativeIOS \|\| !enabledReady \|\| blockerDrivenNatively\) return;/);
    expect(useScreenTime).toMatch(/if \(blockerDrivenNatively\) \{\s+(?:\/\/[^\n]*\n\s+)*forwardBlocker\(\{ kind: 'apps_chosen', count, hadSelection \}\);/);
  });

  it('the onboarding channel\'s three handlers and the React intro\'s Try Now forward, and decide nothing, where the coordinator drives', () => {
    expect(app).toMatch(/startFocus: async minutes => \{\s+(?:\/\/[^\n]*\n\s+)*if \(blockerDrivenNatively\) return \(await forwardBlocker\(\{ kind: 'start_focus', minutes, tryNow: true \}\)\)\?\.started === true;/);
    expect(app).toMatch(/endFocus: async \(\) => \{\s+if \(blockerDrivenNatively\) \{ await forwardBlocker\(\{ kind: 'cancel_focus', reason: 'cancelled' \}\); return; \}/);
    expect(app).toMatch(/appsChosen: async \(count, hadSelection\) => \{\s+if \(blockerDrivenNatively\) \{\s+await forwardBlocker\(\{ kind: 'apps_chosen', count, hadSelection \}\);/);
    expect(intro).toMatch(/if \(blockerDrivenNatively\) \{\s+(?:\/\/[^\n]*\n\s+)*ok = \(await forwardBlocker\(\{ kind: 'start_focus', minutes, tryNow: true \}\)\)\?\.started === true;/);
    expect(intro).toMatch(/const endEarly = async \(\) => \{\s+if \(blockerDrivenNatively\) \{\s+await forwardBlocker\(\{ kind: 'cancel_focus', reason: 'cancelled' \}\);/);
  });

  it("App.tsx skips the web Blocker tab where the shell shows the native one, and takes the first shield's context from the Blocker plugin", () => {
    expect(app).toContain("{activeTab === 'blocker' && !shell.mirror.embedded && <BlockerView store={store} st={st} />}");
    expect(useScreenTime).toContain("await NativeBlocker.takeFirstShield()");
    expect(useScreenTime).toContain("void revenueAttributes.setOnce({ tl_first_shield: context })");
    // The listener is attached before the take: a first shield the plugin announces in the gap between the two would be recovered only at the next launch.
    expect(useScreenTime).toMatch(/const listening = NativeBlocker\.addListener\('firstShield', \(\) => \{ void takeFirstShield\(\); \}\);\n\s+void takeFirstShield\(\);/);
  });
});
