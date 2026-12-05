import { describe, it, expect, vi } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import {
  FAST_RELAUNCH_WINDOW_MS,
  MAX_CONSECUTIVE_RESTORES,
  NATIVE_CALLS,
  RELOAD_INTENT_WINDOW_MS,
  RESTORE_WINDOW_MS,
  SAME_PROCESS_RESTORE_WINDOW_MS,
  TERMINATION_MAX_AGE_MS,
  classifyPageLoad,
  durationBucket,
  newPageSession,
  normalizeNavType,
  parseNativeLoadInfo,
  parsePageSession,
  planRestore,
  reloadEventProps,
  withCallBreadcrumbs,
  type ClassifyInput,
  type NativeLoadInfo,
  type PageSessionRecord,
} from './webviewReload';

const NOW = Date.UTC(2026, 11, 4, 12, 0, 0);
const sec = (n: number) => n * 1000;
const min = (n: number) => n * 60_000;

function previousPage(overrides: Partial<PageSessionRecord> = {}): PageSessionRecord {
  return { ...newPageSession(NOW - min(5)), aliveAt: NOW - sec(5), ui: { tab: 'blocker' }, ...overrides };
}

const coldNative: NativeLoadInfo = { pageLoad: 1, termination: null };
const reloadNative: NativeLoadInfo = { pageLoad: 2, termination: null };

function classify(input: Partial<ClassifyInput>) {
  return classifyPageLoad({ now: NOW, navType: 'navigate', native: null, previous: null, ...input });
}

describe('stored page record', () => {
  // The exact shape written to Capacitor Preferences by src/lib/pageSession.ts.
  const V1_FIXTURE = JSON.stringify({
    v: 1,
    loadedAt: NOW - min(3),
    aliveAt: NOW - sec(4),
    visible: true,
    screen: 'onboarding',
    lastAction: 'unlock',
    lastActionAt: NOW - sec(4),
    lastNative: 'update_widget',
    inFlight: ['set_shields'],
    ui: { tab: 'dailies', onboardingStep: 3, starterOpen: true },
    restoreCount: 1,
    chain: 1,
    reloadIntent: { reason: 'backup_import', at: NOW - sec(4) },
  });

  it('reads the v1 format', () => {
    expect(parsePageSession(V1_FIXTURE)).toEqual(JSON.parse(V1_FIXTURE));
  });

  it('round-trips a fresh record', () => {
    const fresh = newPageSession(NOW);
    expect(parsePageSession(JSON.stringify(fresh))).toEqual(fresh);
  });

  it('treats missing, corrupt or unknown-version data as absent', () => {
    expect(parsePageSession(null)).toBeNull();
    expect(parsePageSession('')).toBeNull();
    expect(parsePageSession('{not json')).toBeNull();
    expect(parsePageSession('[]')).toBeNull();
    expect(parsePageSession(JSON.stringify({ ...JSON.parse(V1_FIXTURE), v: 2 }))).toBeNull();
    expect(parsePageSession(JSON.stringify({ v: 1, loadedAt: 'x', aliveAt: NOW }))).toBeNull();
  });

  it('drops values it does not know instead of trusting them', () => {
    const parsed = parsePageSession(JSON.stringify({
      v: 1, loadedAt: NOW, aliveAt: NOW,
      screen: 'paywall', lastAction: 'typed something', lastActionAt: NOW,
      lastNative: 'delete_everything', inFlight: ['set_shields', 'nope', 7],
      ui: { tab: 'secret', onboardingStep: -1, starterOpen: 'yes' },
      restoreCount: -3, reloadIntent: { reason: 'because', at: NOW },
    }));
    expect(parsed).toMatchObject({
      screen: null, lastAction: null, lastActionAt: null, lastNative: null,
      inFlight: ['set_shields'], ui: {}, restoreCount: 0, reloadIntent: null,
    });
  });
});

describe('first-run record (P1-14)', () => {
  const withUi = (ui: unknown) => parsePageSession(JSON.stringify({ v: 1, loadedAt: NOW, aliveAt: NOW, ui }))!.ui;

  it('keeps a valid record', () => {
    expect(withUi({ onboardingStep: 5, firstRun: { firstItem: 'typed', firstItemKind: 'task', tryNow: 'started' } }))
      .toEqual({ onboardingStep: 5, firstRun: { firstItem: 'typed', firstItemKind: 'task', tryNow: 'started' } });
    expect(withUi({ firstRun: { firstItem: 'none' } })).toEqual({ firstRun: { firstItem: 'none' } });
  });

  it('drops unknown values, and never keeps text', () => {
    expect(withUi({ firstRun: { firstItem: 'Write the essay' } })).toEqual({});
    expect(withUi({ firstRun: 'typed' })).toEqual({});
    expect(withUi({ firstRun: { firstItem: 'typed', firstItemKind: 'note', tryNow: 'maybe', title: 'x' } }))
      .toEqual({ firstRun: { firstItem: 'typed' } });
    // No kind without an item.
    expect(withUi({ firstRun: { firstItem: 'none', firstItemKind: 'task' } })).toEqual({ firstRun: { firstItem: 'none' } });
  });
});

describe('native load info', () => {
  it('reads what WebViewLifecycle returns', () => {
    expect(parseNativeLoadInfo({
      pageLoad: 2, terminations: 1,
      termination: { at: NOW, appState: 'background', count: 1, sameProcess: true },
    })).toEqual({ pageLoad: 2, termination: { at: NOW, appState: 'background', count: 1, sameProcess: true } });
  });

  it('rejects garbage and fills unknown app states', () => {
    expect(parseNativeLoadInfo(null)).toBeNull();
    expect(parseNativeLoadInfo({ pageLoad: 0 })).toBeNull();
    expect(parseNativeLoadInfo({ pageLoad: 1, termination: { at: NOW, appState: 'weird' } })?.termination)
      .toEqual({ at: NOW, appState: 'unknown', count: 1, sameProcess: false });
  });
});

describe('fast relaunch heuristic', () => {
  it('flags a cold load right after the previous page was last alive', () => {
    const previous = previousPage({ aliveAt: NOW - sec(8) });
    expect(classify({ native: coldNative, previous }).kind).toBe('fast_relaunch');
    expect(classify({ native: null, previous }).kind).toBe('fast_relaunch');
  });

  it('uses an inclusive window and nothing beyond it', () => {
    expect(classify({ previous: previousPage({ aliveAt: NOW - FAST_RELAUNCH_WINDOW_MS }) }).kind).toBe('fast_relaunch');
    expect(classify({ previous: previousPage({ aliveAt: NOW - FAST_RELAUNCH_WINDOW_MS - 1 }) }).kind).toBeNull();
  });

  it('is an ordinary launch with no previous page or a clock that went backwards', () => {
    expect(classify({ native: coldNative }).kind).toBeNull();
    expect(classify({ previous: previousPage({ aliveAt: NOW + sec(5) }) }).kind).toBeNull();
  });

  it('reports the last step before it', () => {
    const previous = previousPage({
      aliveAt: NOW - sec(3), lastAction: 'unlock', lastActionAt: NOW - sec(3),
      lastNative: 'update_widget', inFlight: ['update_schedule', 'set_shields'], screen: 'tasks',
    });
    const classification = classify({ native: coldNative, previous });
    expect(reloadEventProps({
      classification, previous, now: NOW, navType: 'navigate', loadVisible: true, restored: true, chain: 1,
    })).toEqual({
      kind: 'fast_relaunch', nav_type: 'navigate', load_visible: true, restored: true, chain: '1',
      same_process: false, was_visible: true, screen: 'tasks',
      last_action: 'unlock', since_action: '2-10s', last_native: 'update_widget', in_flight: 'set_shields',
    });
  });
});

describe('reload classification', () => {
  it('a native termination explains the load, with the app state at the time', () => {
    const termination = { at: NOW - sec(2), appState: 'background' as const, count: 1, sameProcess: true };
    const c = classify({ native: { pageLoad: 2, termination }, previous: previousPage() });
    expect(c).toEqual({ kind: 'process_terminated', sameProcess: true, termination });
  });

  it('ignores a stale termination record', () => {
    const termination = { at: NOW - TERMINATION_MAX_AGE_MS - 1, appState: 'active' as const, count: 1, sameProcess: false };
    expect(classify({ native: { pageLoad: 1, termination } }).kind).toBeNull();
  });

  it('a second page load in the same app process is a reload', () => {
    expect(classify({ native: reloadNative })).toEqual({ kind: 'reload', sameProcess: true });
  });

  it('in a browser, the navigation type tells', () => {
    expect(classify({ navType: 'reload' }).kind).toBe('reload');
    expect(classify({ navType: 'back_forward' }).kind).toBe('reload');
    expect(classify({ navType: 'navigate' }).kind).toBeNull();
  });

  it('our own reload is self-initiated, only while the request is fresh', () => {
    const asked = (at: number) => previousPage({ reloadIntent: { reason: 'error_reload', at } });
    expect(classify({ native: reloadNative, previous: asked(NOW - sec(1)) }))
      .toEqual({ kind: 'self_initiated', reason: 'error_reload', sameProcess: true });
    expect(classify({ navType: 'reload', previous: asked(NOW - RELOAD_INTENT_WINDOW_MS - 1) }).kind).toBe('reload');
  });

  it('a termination after our request wins; a fresh app process means it died first', () => {
    const previous = previousPage({ reloadIntent: { reason: 'backup_import', at: NOW - sec(3) } });
    const termination = { at: NOW - sec(1), appState: 'active' as const, count: 1, sameProcess: true };
    expect(classify({ native: { pageLoad: 2, termination }, previous }).kind).toBe('process_terminated');
    expect(classify({ native: coldNative, previous }).kind).toBe('fast_relaunch');
  });
});

describe('restore window', () => {
  const restoreAfter = (gap: number, c = classify({ native: null, navType: 'reload' }), extra: Partial<PageSessionRecord> = {}) =>
    planRestore(c, previousPage({ aliveAt: NOW - gap, ...extra }), NOW);

  it('puts the UI back within the short window', () => {
    expect(restoreAfter(sec(5))).toEqual({ tab: 'blocker' });
    expect(restoreAfter(RESTORE_WINDOW_MS)).toEqual({ tab: 'blocker' });
    expect(restoreAfter(RESTORE_WINDOW_MS + 1)).toBeNull();
  });

  it('allows longer when native confirms only the page reloaded', () => {
    const sameProcess = classify({ native: reloadNative });
    expect(restoreAfter(min(20), sameProcess)).toEqual({ tab: 'blocker' });
    expect(restoreAfter(SAME_PROCESS_RESTORE_WINDOW_MS + 1, sameProcess)).toBeNull();
  });

  it('never after an ordinary launch or our own reload', () => {
    expect(planRestore(classify({}), previousPage(), NOW)).toBeNull();
    const ours = classify({ native: reloadNative, previous: previousPage({ reloadIntent: { reason: 'error_reload', at: NOW - sec(1) } }) });
    expect(ours.kind).toBe('self_initiated');
    expect(restoreAfter(sec(1), ours)).toBeNull();
  });

  it('never after a reload we asked for, however the load is classified', () => {
    // Right after "Clear data & reload": the app process died before the new load.
    const previous = previousPage({ reloadIntent: { reason: 'error_reset', at: NOW - sec(2) } });
    const diedFirst = classify({ native: coldNative, previous });
    expect(diedFirst.kind).toBe('fast_relaunch');
    expect(planRestore(diedFirst, previous, NOW)).toBeNull();
    // ...or the content process died right after our request.
    const termination = { at: NOW - sec(1), appState: 'active' as const, count: 1, sameProcess: true };
    const terminatedAfterOurs = classify({ native: { pageLoad: 2, termination }, previous });
    expect(terminatedAfterOurs.kind).toBe('process_terminated');
    expect(planRestore(terminatedAfterOurs, previous, NOW)).toBeNull();
    // Once the request is stale it no longer blocks an ordinary restore.
    const stale = { reloadIntent: { reason: 'error_reset' as const, at: NOW - RELOAD_INTENT_WINDOW_MS - 1 } };
    expect(restoreAfter(sec(5), undefined, stale)).toEqual({ tab: 'blocker' });
  });

  it('stops after repeated restores without user input (crash loop)', () => {
    expect(restoreAfter(sec(5), undefined, { restoreCount: MAX_CONSECUTIVE_RESTORES - 1 })).not.toBeNull();
    expect(restoreAfter(sec(5), undefined, { restoreCount: MAX_CONSECUTIVE_RESTORES })).toBeNull();
  });

  it('has nothing to do without saved UI, or with a clock that went backwards', () => {
    expect(restoreAfter(sec(5), undefined, { ui: {} })).toBeNull();
    expect(restoreAfter(-sec(5))).toBeNull();
  });

  it('restores the intro step and the starter questions too', () => {
    expect(restoreAfter(sec(5), undefined, { ui: { onboardingStep: 3 } })).toEqual({ onboardingStep: 3 });
    expect(restoreAfter(sec(5), undefined, { ui: { tab: 'tasks', starterOpen: true } })).toEqual({ tab: 'tasks', starterOpen: true });
  });
});

describe('reload report', () => {
  it('carries the termination context and only enums, booleans and buckets', () => {
    const termination = { at: NOW - sec(1), appState: 'background' as const, count: 2, sameProcess: true };
    const previous = previousPage({ visible: false, lastAction: 'background', lastActionAt: NOW - sec(6), screen: 'blocker' });
    const props = reloadEventProps({
      classification: classify({ native: { pageLoad: 3, termination }, previous }),
      previous, now: NOW, navType: 'back_forward', loadVisible: false, restored: true, chain: 4,
    });
    expect(props).toEqual({
      kind: 'process_terminated', nav_type: 'back_forward', load_visible: false, restored: true, chain: '3+',
      app_state: 'background', same_process: true, was_visible: false, screen: 'blocker',
      last_action: 'background', since_action: '2-10s',
    });
  });

  it('buckets durations coarsely', () => {
    expect([0, 1999, 2000, 29_999, 60_000, min(5), min(30), min(90), -1, NaN].map(durationBucket))
      .toEqual(['<2s', '<2s', '2-10s', '10-30s', '30s-2m', '2-10m', '10-60m', '1h+', 'unknown', 'unknown']);
  });

  it('normalizes navigation types', () => {
    expect(['navigate', 'reload', 'back_forward', 'prerender', undefined].map(normalizeNavType))
      .toEqual(['navigate', 'reload', 'back_forward', 'other', 'other']);
  });
});

describe('native call breadcrumbs', () => {
  function fakePlugin() {
    return {
      setShields: vi.fn(async (o: { tasks: boolean }) => ({ blocking: o.tasks })),
      selectApps: vi.fn(async () => { throw new Error('cancelled'); }),
      getStatus: vi.fn(async () => ({ ok: true })),
      broken: vi.fn(() => { throw new Error('sync'); }),
    };
  }

  it('reports start before the call and end after it settles', async () => {
    const log: string[] = [];
    const plugin = fakePlugin();
    plugin.setShields.mockImplementation(async o => { log.push('call'); return { blocking: o.tasks }; });
    const wrapped = withCallBreadcrumbs(plugin, { setShields: 'set_shields' }, {
      start: n => log.push(`start:${n}`), end: n => log.push(`end:${n}`),
    });
    await expect(wrapped.setShields({ tasks: true })).resolves.toEqual({ blocking: true });
    expect(log).toEqual(['start:set_shields', 'call', 'end:set_shields']);
  });

  it('ends on rejection and on a synchronous throw, and keeps the error', async () => {
    const ended: string[] = [];
    const wrapped = withCallBreadcrumbs(fakePlugin(), { selectApps: 'app_picker', broken: 'stop_blocking' }, {
      start: () => {}, end: n => ended.push(n),
    });
    await expect(wrapped.selectApps()).rejects.toThrow('cancelled');
    expect(() => wrapped.broken()).toThrow('sync');
    expect(ended).toEqual(['app_picker', 'stop_blocking']);
  });

  it('leaves other methods alone and survives failing hooks', async () => {
    const plugin = fakePlugin();
    const wrapped = withCallBreadcrumbs(plugin, { setShields: 'set_shields' }, {
      start: () => { throw new Error('storage down'); }, end: () => { throw new Error('storage down'); },
    });
    expect(wrapped.getStatus).toBe(plugin.getStatus);
    await expect(wrapped.setShields({ tasks: false })).resolves.toEqual({ blocking: false });
  });
});

describe('reload telemetry wiring (P1-13b)', () => {
  const pageSession = readFileSync(fileURLToPath(new URL('./pageSession.ts', import.meta.url)), 'utf8');
  const telemetryTs = readFileSync(fileURLToPath(new URL('./telemetry.ts', import.meta.url)), 'utf8');
  const main = readFileSync(fileURLToPath(new URL('../main.tsx', import.meta.url)), 'utf8');

  it('the reload report is an ordinary telemetry event, with no cast left', () => {
    expect(pageSession).toContain("telemetry.track('webview_reloaded', reloadEventProps(");
    expect(pageSession).not.toContain('as TelemetryEvent');
    expect(telemetryTs).toContain("export type ReloadEvent = 'webview_reloaded';");
    expect(telemetryTs).toContain('| FeatureEvent | ReloadEvent |');
  });

  it('the entry point hands the navigation hint to telemetry.init, which tags the launch events with it', () => {
    expect(pageSession).toMatch(/export function isReloadNavigation\(\): boolean/);
    expect(main).toContain('telemetry.init({ isReload: isReloadNavigation })');
    expect(telemetryTs).toContain('const reloadTag = deps.isReload() ? { reload: true } : {};');
    expect(telemetryTs).toContain("send('appLaunched', { ...launch?.launch, ...reloadTag });");
    expect(telemetryTs).toContain("send('app_open', { trigger: 'cold_start', ...launch?.open, ...reloadTag });");
  });
});

describe('native side', () => {
  const swift = readFileSync(fileURLToPath(new URL('../../ios/App/App/MainViewController.swift', import.meta.url)), 'utf8');
  const screenTimeTs = readFileSync(fileURLToPath(new URL('../native/screenTime.ts', import.meta.url)), 'utf8');

  it('the plugin and the fields parseNativeLoadInfo reads exist in the Swift', () => {
    expect(swift).toContain('jsName = "WebViewLifecycle"');
    expect(swift).toContain('CAPPluginMethod(name: "getLoadInfo"');
    expect(swift).toContain('registerPluginInstance(WebViewLifecyclePlugin())');
    for (const key of ['"pageLoad"', '"termination"', '"sameProcess"', '"appState"', '"at"', '"count"']) {
      expect(swift).toContain(key);
    }
    for (const state of ['"active"', '"inactive"', '"background"']) expect(swift).toContain(state);
  });

  it('every breadcrumb name used by the Screen Time wrapper is a known native call', () => {
    const used = [...screenTimeTs.matchAll(/^\s+\w+: '([a-z_]+)',$/gm)].map(m => m[1]);
    expect(used.length).toBeGreaterThan(5);
    for (const name of used) expect(NATIVE_CALLS).toContain(name);
  });
});
