import { Preferences } from '@capacitor/preferences';
import { telemetry } from './telemetry';
import { getNativeLoadInfo } from '../native/webViewLifecycle';
import {
  MAX_CONSECUTIVE_RESTORES,
  PAGE_SESSION_KEY,
  classifyPageLoad,
  newPageSession,
  normalizeNavType,
  parsePageSession,
  planRestore,
  reloadEventProps,
  type Breadcrumb,
  type LoadClassification,
  type NativeCall,
  type NavType,
  type PageSessionRecord,
  type ReloadReason,
  type Screen,
  type UiSnapshot,
} from './webviewReload';

/**
 * This page load's record (roadmap P1-13), kept in Capacitor Preferences so
 * the next load can tell a web view reload from a cold start, report what
 * happened just before it, and put the UI back. The decisions are in
 * webviewReload.ts; this module does the storage, the native call and the
 * telemetry. sessionStorage would not do: it dies with the content process.
 *
 * Writes wait until the previous page's record has been read (bootPageSession),
 * so this page never overwrites what it hasn't looked at yet.
 */

// Screenshot builds are driven by a script; putting a tab back between shots
// would put the wrong screen in an App Store image.
const DISABLED = import.meta.env.VITE_SCREENSHOT_MODE === 'true';

/** How long reloadApp waits on storage before reloading anyway. */
const RELOAD_WRITE_TIMEOUT_MS = 1000;

const pageVisible = () => typeof document === 'undefined' || document.visibilityState !== 'hidden';

const current: PageSessionRecord = newPageSession(Date.now(), pageVisible());
/** The page loaded hidden: the app was in the background (e.g. Capacitor reloaded it there). */
const loadVisible = current.visible;

export interface BootResult {
  classification: LoadClassification;
  /** UI state to put back, or null. */
  restore: UiSnapshot | null;
}

let boot: Promise<BootResult> | null = null;
let previousRead = false;
let activityBeforeBoot = false;
/** A render error reached the error boundary on this page: its UI is never put back. */
let broken = false;
let writeTimer: ReturnType<typeof setTimeout> | null = null;
const running = new Map<NativeCall, number>();

function currentNavType(): NavType {
  try {
    const [entry] = performance.getEntriesByType('navigation') as PerformanceNavigationTiming[];
    return normalizeNavType(entry?.type);
  } catch {
    return 'other';
  }
}

function write() {
  if (writeTimer) {
    clearTimeout(writeTimer);
    writeTimer = null;
  }
  if (DISABLED) return;
  if (!previousRead) {
    // bootPageSession writes once it has read the previous record.
    void bootPageSession();
    return;
  }
  Preferences.set({ key: PAGE_SESSION_KEY, value: JSON.stringify(current) }).catch(() => { /* best effort */ });
}

/** For changes that can wait a tick (several in a row become one write). */
function writeSoon() {
  if (!writeTimer) writeTimer = setTimeout(write, 0);
}

function listenForVisibility() {
  if (typeof document === 'undefined') return;
  // A page being unloaded (our own reload) also turns hidden, right after
  // pagehide; that isn't the app going to the background.
  let unloading = false;
  window.addEventListener('pagehide', () => { unloading = true; });
  window.addEventListener('pageshow', () => { unloading = false; });
  document.addEventListener('visibilitychange', () => {
    if (unloading) return;
    current.visible = pageVisible();
    recordAction(current.visible ? 'foreground' : 'background');
  });
}

/**
 * Real user input is what proves this page works: a tap, a key, or the click
 * assistive technology sends instead. Nothing the app does on its own (a
 * locking tick, a day rollover, coming back from the background) produces
 * these events. Input before this load's restore decision is known doesn't
 * count: a tap on the loading screen says nothing about the screen after it.
 * `click` is included for VoiceOver, which sends no pointer events; the only
 * clicks the app triggers itself (backup export and import) follow a tap.
 */
function listenForUserInput() {
  if (typeof document === 'undefined') return;
  for (const type of ['pointerdown', 'keydown', 'click']) {
    document.addEventListener(type, () => { if (previousRead) userActivity(); }, { capture: true, passive: true });
  }
}

/**
 * Reads the previous page's record and the native load info, reports a
 * reload as `webview_reloaded`, and settles what to restore. Runs once per
 * page load; every caller gets the same result. Never rejects.
 */
export function bootPageSession(): Promise<BootResult> {
  if (boot) return boot;
  boot = (async (): Promise<BootResult> => {
    const [raw, native] = await Promise.all([
      Preferences.get({ key: PAGE_SESSION_KEY }).then(r => r.value, () => null),
      getNativeLoadInfo(),
    ]);
    const previous = parsePageSession(raw);
    const now = Date.now();
    const navType = currentNavType();
    const classification: LoadClassification = DISABLED
      ? { kind: null, sameProcess: null }
      : classifyPageLoad({ now, navType, native, previous });
    // A page that already hit the error boundary (before this settled) puts nothing back.
    const restore = DISABLED || broken ? null : planRestore(classification, previous, now);

    if (restore) {
      // Anything already changed on this page wins over the old values.
      current.ui = { ...restore, ...current.ui };
      current.restoreCount = activityBeforeBoot ? 0 : (previous?.restoreCount ?? 0) + 1;
    }
    current.chain = classification.kind ? (previous?.chain ?? 0) + 1 : 0;
    previousRead = true;

    if (classification.kind) {
      telemetry.track('webview_reloaded', reloadEventProps({
        classification, previous, now, navType, loadVisible, restored: !!restore, chain: current.chain,
      }));
    }
    write();
    return { classification, restore };
  })().catch((): BootResult => {
    previousRead = true;
    return { classification: { kind: null, sameProcess: null }, restore: null };
  });
  listenForVisibility();
  listenForUserInput();
  return boot;
}

/**
 * The user did something on this page, so it is alive and usable: a later
 * restore is not part of a crash loop. Called for a UI value the user changed
 * and for real input on the page (see listenForUserInput). Breadcrumbs the
 * app records on its own never go through here: a crash in one of those at
 * launch is exactly a loop.
 */
function userActivity() {
  // The error screen is up: nothing tapped on it shows the app works.
  if (broken) return;
  current.restoreCount = 0;
  if (!previousRead) activityBeforeBoot = true;
}

/**
 * A render error reached the error boundary: this page's UI must not be put
 * back on the next load, or the screen that just failed would reopen. Clears
 * what could be restored and keeps the crash-loop guard tripped for the rest
 * of this page (input on the error screen proves nothing). The load after a
 * "Reload App" starts fresh by itself; one after a crash lands on the default
 * screen. Written at once, because the error may be followed by the app
 * going away.
 */
export function markPageBroken(): void {
  broken = true;
  current.ui = {};
  current.restoreCount = MAX_CONSECUTIVE_RESTORES;
  write();
}

/**
 * Notes a step the page went through (an enum, never content): the user's
 * last action, a visibility change, or something the app did. Written at
 * once. Keeps the page alive for the restore window, but is not user
 * activity: a locking tick or a day rollover looks the same as a tap to
 * this record, so only input and UI changes end a run of restores.
 */
export function recordAction(action: Breadcrumb) {
  const now = Date.now();
  current.lastAction = action;
  current.lastActionAt = now;
  current.aliveAt = now;
  write();
}

function syncInFlight() {
  current.inFlight = [...running.keys()];
}

/** Written before the call goes out, so it lands even if the call takes the app down. */
export function nativeCallStarted(name: NativeCall) {
  const count = (running.get(name) ?? 0) + 1;
  running.delete(name); // re-inserted below, so the most recent comes last
  running.set(name, count);
  syncInFlight();
  current.lastNative = name;
  current.aliveAt = Date.now();
  write();
}

export function nativeCallEnded(name: NativeCall) {
  const left = (running.get(name) ?? 1) - 1;
  if (left > 0) running.set(name, left);
  else running.delete(name);
  syncInFlight();
  current.aliveAt = Date.now();
  writeSoon();
}

/**
 * Sets a restorable UI value; `undefined` (or `false`) clears it. Returns
 * whether it changed. Re-applying a restored value is not a change, so it
 * doesn't count as user activity.
 */
export function setUiSlot<K extends keyof UiSnapshot>(key: K, value: UiSnapshot[K] | false | undefined): boolean {
  const next = value === false ? undefined : value;
  if (current.ui[key] === next) return false;
  if (next === undefined) delete current.ui[key];
  else current.ui[key] = next as UiSnapshot[K];
  userActivity();
  current.aliveAt = Date.now();
  write();
  return true;
}

/** A restorable UI value as it stands on this page (restored values included), once known. */
export function getUiSlot<K extends keyof UiSnapshot>(key: K): UiSnapshot[K] | undefined {
  return previousRead ? current.ui[key] : undefined;
}

/** Where the user is, for the report only (not restored). */
export function setScreen(screen: Screen) {
  if (current.screen === screen) return;
  current.screen = screen;
  writeSoon();
}

/**
 * The one way to reload the page on purpose: records why first, so the next
 * load reports it as ours and starts fresh instead of restoring the old UI.
 */
export async function reloadApp(reason: ReloadReason): Promise<void> {
  const now = Date.now();
  current.reloadIntent = { reason, at: now };
  current.aliveAt = now;
  if (!DISABLED) {
    // Bounded: the error screen may be up because the bridge itself is failing.
    const timeout = () => new Promise<void>(resolve => setTimeout(resolve, RELOAD_WRITE_TIMEOUT_MS));
    await Promise.race([bootPageSession(), timeout()]);
    await Promise.race([
      Preferences.set({ key: PAGE_SESSION_KEY, value: JSON.stringify(current) }).catch(() => undefined),
      timeout(),
    ]);
  }
  window.location.reload();
}

/**
 * Synchronous hint for `appLaunched` and the cold-start `app_open` (P1-11):
 * this page was loaded by a reload rather than a fresh navigation. The entry
 * point hands it to `telemetry.init`, which tags both events with it. It
 * only sees the navigation type: a load that is not a reload navigation (a
 * crash followed by a relaunch) is not reported here. The precise kind of
 * every reload comes in this load's `webview_reloaded` event.
 */
export function isReloadNavigation(): boolean {
  const type = currentNavType();
  return type === 'reload' || type === 'back_forward';
}
