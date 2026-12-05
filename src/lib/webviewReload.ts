/**
 * Web view reloads (roadmap P1-13). WKWebView's content process can die
 * (memory pressure, a crash) while the app itself keeps running; Capacitor
 * then reloads the page, which looks exactly like a cold start to the web
 * layer and to analytics, and throws away whatever the user was doing.
 *
 * This module holds the pure decisions: what kind of load this is, whether
 * the previous page's UI may be put back, and what to report. Storage,
 * native calls and telemetry live in src/lib/pageSession.ts.
 *
 * Privacy: everything recorded here is an enum, a boolean or a time. No
 * item titles, no ids, no app names, nothing the user typed.
 */

/** Capacitor Preferences key for the current page's record (UserDefaults on iOS). */
export const PAGE_SESSION_KEY = 'tl_page_session';

/** A cold load this soon after the previous page's last sign of life is a "fast relaunch". */
export const FAST_RELAUNCH_WINDOW_MS = 30_000;
/** UI state is put back only this soon after the previous page was last alive... */
export const RESTORE_WINDOW_MS = 2 * 60_000;
/** ...or this soon, when native confirms only the page reloaded and the app process lived on. */
export const SAME_PROCESS_RESTORE_WINDOW_MS = 30 * 60_000;
/** A reload counts as one we asked for (reloadApp) only this long after asking. */
export const RELOAD_INTENT_WINDOW_MS = 60_000;
/** Restores in a row with no user activity in between before we stop (crash-loop guard). */
export const MAX_CONSECUTIVE_RESTORES = 2;
/** A native termination record older than this is stale and ignored. */
export const TERMINATION_MAX_AGE_MS = 60 * 60_000;

export const UI_TABS = ['tasks', 'dailies', 'habits', 'blocker', 'settings'] as const;
export type UiTab = typeof UI_TABS[number];

/** Where the user was: a tab, or a full-screen first-run flow. */
export const SCREENS = [...UI_TABS, 'onboarding', 'starter'] as const;
export type Screen = typeof SCREENS[number];

/** App-level breadcrumbs: the user's last step before a reload. */
export const ACTIONS = [
  'locking_tick',   // a locking item was completed, others still lock
  'unlock',         // the last locking item was completed: apps unlock
  'locking_added',  // a locking item was added or unchecked (or a new day began)
  'tab_change',
  'onboarding_step',
  'starter_open',
  'starter_closed',
  'background',     // the page became hidden (app left)
  'foreground',
] as const;
export type Breadcrumb = typeof ACTIONS[number];

/** Native Screen Time calls, by what they do (src/native/screenTime.ts maps methods to these). */
export const NATIVE_CALLS = [
  'screen_time_auth',
  'app_picker',
  'set_shields',
  'stop_blocking',
  'update_schedule',
  'update_widget',
  'update_shield_state',
  'focus_start',
  'focus_cancel',
  'scheduled_blocks',
  'emergency_pass',
] as const;
export type NativeCall = typeof NATIVE_CALLS[number];

/** Why we reloaded the page ourselves (every window.location.reload goes through reloadApp). */
export const RELOAD_REASONS = ['backup_restore', 'backup_import', 'error_reload', 'error_reset'] as const;
export type ReloadReason = typeof RELOAD_REASONS[number];

/** UI state worth putting back after a reload. Only values the user chose are stored. */
export interface UiSnapshot {
  tab?: UiTab;
  /** First-run intro step (index); absent once the intro is closed. */
  onboardingStep?: number;
  /** The first-run starter questions were open. */
  starterOpen?: boolean;
  /** What the first-run intro produced so far (P1-14); absent once the intro is closed. */
  firstRun?: FirstRunRecord;
}

/**
 * The first-run intro's result so far (P1-14), kept with its step so a
 * reload on the try-now step still reports and lands on the first item.
 * Enums only: never the item's title.
 */
export interface FirstRunRecord {
  firstItem: 'typed' | 'suggestion' | 'none';
  firstItemKind?: 'task' | 'daily';
  /** Unset until the try-now step decided it. */
  tryNow?: 'started' | 'declined' | 'locked_by_item' | 'unavailable';
}

const FIRST_ITEMS = ['typed', 'suggestion', 'none'] as const;
const ITEM_KINDS = ['task', 'daily'] as const;
const TRY_NOW = ['started', 'declined', 'locked_by_item', 'unavailable'] as const;

function parseFirstRun(value: unknown): FirstRunRecord | null {
  if (!value || typeof value !== 'object') return null;
  const v = value as Record<string, unknown>;
  const firstItem = oneOf(FIRST_ITEMS, v.firstItem);
  if (!firstItem) return null;
  const rec: FirstRunRecord = { firstItem };
  const kind = oneOf(ITEM_KINDS, v.firstItemKind);
  if (kind && firstItem !== 'none') rec.firstItemKind = kind;
  const tryNow = oneOf(TRY_NOW, v.tryNow);
  if (tryNow) rec.tryNow = tryNow;
  return rec;
}

/** One page load's record, persisted on every change so the next load can read it. */
export interface PageSessionRecord {
  v: 1;
  loadedAt: number;
  /** Last sign of life: any recorded change, including going to the background. */
  aliveAt: number;
  visible: boolean;
  screen: Screen | null;
  lastAction: Breadcrumb | null;
  lastActionAt: number | null;
  lastNative: NativeCall | null;
  /** Native calls started and not yet finished, oldest first. */
  inFlight: NativeCall[];
  ui: UiSnapshot;
  /** Restores in a row with no user activity since (see MAX_CONSECUTIVE_RESTORES). */
  restoreCount: number;
  /** Reload-kind loads in a row ending with this one (0 for an ordinary launch). */
  chain: number;
  reloadIntent: { reason: ReloadReason; at: number } | null;
}

export function newPageSession(now: number, visible = true): PageSessionRecord {
  return {
    v: 1,
    loadedAt: now,
    aliveAt: now,
    visible,
    screen: null,
    lastAction: null,
    lastActionAt: null,
    lastNative: null,
    inFlight: [],
    ui: {},
    restoreCount: 0,
    chain: 0,
    reloadIntent: null,
  };
}

// ---- Parsing (stored and native data are untrusted) ----

function oneOf<T extends string>(list: readonly T[], value: unknown): T | null {
  return typeof value === 'string' && (list as readonly string[]).includes(value) ? (value as T) : null;
}

function finiteNumber(value: unknown): number | null {
  return typeof value === 'number' && Number.isFinite(value) ? value : null;
}

function parseUi(value: unknown): UiSnapshot {
  if (!value || typeof value !== 'object') return {};
  const v = value as Record<string, unknown>;
  const ui: UiSnapshot = {};
  const tab = oneOf(UI_TABS, v.tab);
  if (tab) ui.tab = tab;
  const step = finiteNumber(v.onboardingStep);
  if (step !== null && Number.isInteger(step) && step >= 0 && step < 20) ui.onboardingStep = step;
  if (v.starterOpen === true) ui.starterOpen = true;
  const firstRun = parseFirstRun(v.firstRun);
  if (firstRun) ui.firstRun = firstRun;
  return ui;
}

/** Reads a stored record; anything unreadable or from an unknown version is treated as absent. */
export function parsePageSession(raw: string | null | undefined): PageSessionRecord | null {
  if (!raw) return null;
  let data: unknown;
  try {
    data = JSON.parse(raw);
  } catch {
    return null;
  }
  if (!data || typeof data !== 'object') return null;
  const d = data as Record<string, unknown>;
  if (d.v !== 1) return null;
  const loadedAt = finiteNumber(d.loadedAt);
  const aliveAt = finiteNumber(d.aliveAt);
  if (loadedAt === null || aliveAt === null) return null;

  const intent = d.reloadIntent as Record<string, unknown> | null | undefined;
  const intentReason = intent && typeof intent === 'object' ? oneOf(RELOAD_REASONS, intent.reason) : null;
  const intentAt = intent && typeof intent === 'object' ? finiteNumber(intent.at) : null;
  const lastAction = oneOf(ACTIONS, d.lastAction);

  return {
    v: 1,
    loadedAt,
    aliveAt,
    visible: d.visible !== false,
    screen: oneOf(SCREENS, d.screen),
    lastAction,
    lastActionAt: lastAction ? finiteNumber(d.lastActionAt) : null,
    lastNative: oneOf(NATIVE_CALLS, d.lastNative),
    inFlight: Array.isArray(d.inFlight)
      ? d.inFlight.map(n => oneOf(NATIVE_CALLS, n)).filter((n): n is NativeCall => n !== null)
      : [],
    ui: parseUi(d.ui),
    restoreCount: Math.max(0, Math.floor(finiteNumber(d.restoreCount) ?? 0)),
    chain: Math.max(0, Math.floor(finiteNumber(d.chain) ?? 0)),
    reloadIntent: intentReason && intentAt !== null ? { reason: intentReason, at: intentAt } : null,
  };
}

export type AppStateAtTermination = 'active' | 'inactive' | 'background' | 'unknown';

export interface NativeTermination {
  /** Epoch ms when WebKit reported the content process gone. */
  at: number;
  appState: AppStateAtTermination;
  /** Terminations so far in that app process. */
  count: number;
  /** Recorded by the app process that is still running (not by an earlier launch). */
  sameProcess: boolean;
}

export interface NativeLoadInfo {
  /** 1 for the first page load in this app process, 2+ for reloads. */
  pageLoad: number;
  termination: NativeTermination | null;
}

/** Validates what ios/App/App/MainViewController.swift (WebViewLifecycle) returns. */
export function parseNativeLoadInfo(raw: unknown): NativeLoadInfo | null {
  if (!raw || typeof raw !== 'object') return null;
  const r = raw as Record<string, unknown>;
  const pageLoad = finiteNumber(r.pageLoad);
  if (pageLoad === null || pageLoad < 1) return null;
  let termination: NativeTermination | null = null;
  const t = r.termination as Record<string, unknown> | undefined;
  if (t && typeof t === 'object') {
    const at = finiteNumber(t.at);
    if (at !== null) {
      termination = {
        at,
        appState: oneOf(['active', 'inactive', 'background'] as const, t.appState) ?? 'unknown',
        count: Math.max(1, Math.floor(finiteNumber(t.count) ?? 1)),
        sameProcess: t.sameProcess === true,
      };
    }
  }
  return { pageLoad: Math.floor(pageLoad), termination };
}

export type NavType = 'navigate' | 'reload' | 'back_forward' | 'other';

/** Normalizes PerformanceNavigationTiming.type. */
export function normalizeNavType(type: unknown): NavType {
  return type === 'navigate' || type === 'reload' || type === 'back_forward' ? type : 'other';
}

// ---- Classification ----

export type ReloadKind =
  /** Native saw the web content process die; Capacitor reloaded the page. */
  | 'process_terminated'
  /** We reloaded on purpose (reloadApp): backup restore/import, error screen. */
  | 'self_initiated'
  /** The page reloaded with no termination or intent on record. */
  | 'reload'
  /** A cold start right after the previous page was alive: crash or kill, then reopened. */
  | 'fast_relaunch';

export interface LoadClassification {
  /** null: an ordinary launch. */
  kind: ReloadKind | null;
  reason?: ReloadReason;
  /** Did the app process outlive the previous page? null when native couldn't say. */
  sameProcess: boolean | null;
  termination?: NativeTermination;
}

export interface ClassifyInput {
  now: number;
  navType: NavType;
  /** null in a browser, or when the native call failed. */
  native: NativeLoadInfo | null;
  previous: PageSessionRecord | null;
}

/** True while a reload we asked for (reloadApp) is recent enough to be the reason for this load. */
function isFreshIntent(
  intent: { reason: ReloadReason; at: number } | null | undefined,
  now: number,
): intent is { reason: ReloadReason; at: number } {
  return !!intent && now - intent.at >= 0 && now - intent.at <= RELOAD_INTENT_WINDOW_MS;
}

export function classifyPageLoad({ now, navType, native, previous }: ClassifyInput): LoadClassification {
  const sameProcess = native ? native.pageLoad > 1 : null;
  const termination = native?.termination && now - native.termination.at <= TERMINATION_MAX_AGE_MS
    ? native.termination
    : null;
  const intent = previous?.reloadIntent;
  const intentFresh = isFreshIntent(intent, now);

  // A termination after (or without) our own reload request explains this load.
  if (termination && (!intentFresh || termination.at >= intent.at)) {
    return { kind: 'process_terminated', sameProcess: termination.sameProcess, termination };
  }
  // Our own reload keeps the app process; a fresh process means it died first.
  if (intentFresh && sameProcess !== false) {
    return { kind: 'self_initiated', reason: intent.reason, sameProcess };
  }
  const reloaded = native ? native.pageLoad > 1 : navType === 'reload' || navType === 'back_forward';
  if (reloaded) return { kind: 'reload', sameProcess };

  if (previous) {
    const gap = now - previous.aliveAt;
    if (gap >= 0 && gap <= FAST_RELAUNCH_WINDOW_MS) return { kind: 'fast_relaunch', sameProcess };
  }
  return { kind: null, sameProcess };
}

/**
 * What to put back on screen, or null. Never after an ordinary launch or a
 * reload we asked for (a restore or a data reset wants a fresh start, and an
 * error screen must not reopen the screen that failed), at most
 * MAX_CONSECUTIVE_RESTORES times in a row with no user activity in between,
 * and only within a short window of the previous page's last sign of life.
 */
export function planRestore(c: LoadClassification, previous: PageSessionRecord | null, now: number): UiSnapshot | null {
  if (!previous || !c.kind) return null;
  // A reload we asked for starts fresh whatever this load is classed as: the
  // app process may have died between the request and the new load (then it
  // reads as fast_relaunch), or the content process right after it
  // (process_terminated).
  if (c.kind === 'self_initiated' || isFreshIntent(previous.reloadIntent, now)) return null;
  if (previous.restoreCount >= MAX_CONSECUTIVE_RESTORES) return null;
  const gap = now - previous.aliveAt;
  const window = c.sameProcess ? SAME_PROCESS_RESTORE_WINDOW_MS : RESTORE_WINDOW_MS;
  if (gap < 0 || gap > window) return null;
  const ui = parseUi(previous.ui);
  return Object.keys(ui).length > 0 ? ui : null;
}

// ---- Reporting ----

/** Coarse duration buckets, so no event carries an exact time. */
export function durationBucket(ms: number): string {
  if (!Number.isFinite(ms) || ms < 0) return 'unknown';
  const s = ms / 1000;
  if (s < 2) return '<2s';
  if (s < 10) return '2-10s';
  if (s < 30) return '10-30s';
  if (s < 120) return '30s-2m';
  if (s < 600) return '2-10m';
  if (s < 3600) return '10-60m';
  return '1h+';
}

function countBucket(n: number): string {
  return n >= 3 ? '3+' : String(n);
}

export interface ReloadEventInput {
  classification: LoadClassification;
  previous: PageSessionRecord | null;
  now: number;
  navType: NavType;
  /** The new page loaded while hidden (app in the background). */
  loadVisible: boolean;
  restored: boolean;
  /** This load's position in a run of reload-kind loads (1 = first). */
  chain: number;
}

/** Properties of the `webview_reloaded` event. */
export function reloadEventProps(input: ReloadEventInput): Record<string, string | number | boolean> {
  const { classification: c, previous, now, navType, loadVisible, restored, chain } = input;
  const props: Record<string, string | number | boolean> = {
    kind: c.kind ?? 'none',
    nav_type: navType,
    load_visible: loadVisible,
    restored,
    chain: countBucket(chain),
  };
  if (c.reason) props.reason = c.reason;
  if (c.termination) props.app_state = c.termination.appState;
  if (c.sameProcess !== null) props.same_process = c.sameProcess;
  if (previous) {
    props.was_visible = previous.visible;
    props.screen = previous.screen ?? 'unknown';
    props.last_action = previous.lastAction ?? 'none';
    if (previous.lastActionAt !== null) props.since_action = durationBucket(now - previous.lastActionAt);
    if (previous.lastNative) props.last_native = previous.lastNative;
    // The most recent call still running when the page went away.
    if (previous.inFlight.length > 0) props.in_flight = previous.inFlight[previous.inFlight.length - 1];
  }
  return props;
}

// ---- Native call breadcrumbs ----

export interface CallHooks {
  start(name: NativeCall): void;
  end(name: NativeCall): void;
}

/**
 * Wraps a Capacitor plugin so the listed methods report when they start and
 * finish. The start is reported before the call is sent, so the breadcrumb
 * reaches native storage ahead of a call that might take the app down.
 * Hook failures never affect the call; other methods pass through untouched.
 */
export function withCallBreadcrumbs<T extends object>(
  plugin: T,
  names: Partial<Record<Extract<keyof T, string>, NativeCall>>,
  hooks: CallHooks,
): T {
  const safe = (fn: () => void) => {
    try { fn(); } catch { /* breadcrumbs are best effort */ }
  };
  return new Proxy(plugin, {
    get(target, prop, receiver) {
      const value = Reflect.get(target, prop, receiver);
      const name = typeof prop === 'string' ? names[prop as Extract<keyof T, string>] : undefined;
      if (!name || typeof value !== 'function') return value;
      return (...args: unknown[]) => {
        safe(() => hooks.start(name));
        let result: unknown;
        try {
          result = (value as (...a: unknown[]) => unknown).apply(target, args);
        } catch (e) {
          safe(() => hooks.end(name));
          throw e;
        }
        return Promise.resolve(result).finally(() => safe(() => hooks.end(name)));
      };
    },
  });
}
