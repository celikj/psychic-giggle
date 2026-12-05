import {
  isoWeek,
  daysBetween,
  bucketDaysSinceInstall,
  bucketSessionIndex,
  bucketActiveDays,
  bucketSinceLastOpen,
} from './telemetryBuckets';
import { toLocalDateStr } from './date';

/**
 * Local usage counters behind the cohort properties on `appLaunched` and
 * `app_open` (roadmap P1-11). Stored on the device only; events carry the
 * buckets from telemetryBuckets.ts, never these raw values.
 *
 * Two Preferences keys, both new in 1.1 and both optional, so an older build
 * that finds them simply ignores them:
 * - `tl_install_date`: JSON string, the local day this build first ran
 *   (`"2026-12-04"`), or `"pre"` when the app already had data from an
 *   earlier build, whose install day nobody recorded.
 * - `tl_usage_stats`: JSON `UsageState` (versioned).
 */
export const INSTALL_DATE_KEY = 'tl_install_date';
export const USAGE_KEY = 'tl_usage_stats';

/** Install date of an install that predates this build (unknown). */
export const PRE_INSTALL = 'pre';

/**
 * Every Preferences key the 1.0.0 release wrote (tags v1.0.0,
 * signed-20260831-230553 and signed-20260901-154738 agree). One of them
 * being present means the app ran before this build. A fixed list, not
 * "any tl_ key", so a key that a later build writes early in a launch
 * can't make a fresh install look old.
 */
export const KEYS_1_0_0: readonly string[] = [
  'tl_dailies',
  'tl_emergency_pass',
  'tl_focus',
  'tl_freeze_month',
  'tl_freezes_used',
  'tl_habits',
  'tl_last_backup',
  'tl_locale',
  'tl_notif_prompted',
  'tl_notifications_enabled',
  'tl_onboarded',
  'tl_schedules',
  'tl_screentime_enabled',
  'tl_starter_done',
  'tl_strict',
  'tl_tasks',
  'tl_track_apps_selected',
  'tl_track_authorized',
  'tl_track_first_locking',
];

export interface UsageState {
  v: 1;
  /** Epoch ms of the latest app open (cold start or resume). */
  lastOpenAt: number | null;
  /** Local day of `opensToday`. */
  day: string | null;
  opensToday: number;
  /** Distinct local days with at least one open, counted from this build on. */
  activeDays: number;
}

export const EMPTY_USAGE: UsageState = { v: 1, lastOpenAt: null, day: null, opensToday: 0, activeDays: 0 };

const DAY_KEY = /^\d{4}-\d{2}-\d{2}$/;

function count(v: unknown): number {
  return typeof v === 'number' && Number.isInteger(v) && v >= 0 ? v : 0;
}

/** Reads the stored counters; anything missing, corrupted or from an unknown version starts over. */
export function parseUsage(raw: string | null): UsageState {
  if (!raw) return EMPTY_USAGE;
  try {
    const p = JSON.parse(raw);
    if (!p || typeof p !== 'object' || p.v !== 1) return EMPTY_USAGE;
    return {
      v: 1,
      lastOpenAt: typeof p.lastOpenAt === 'number' && Number.isFinite(p.lastOpenAt) ? p.lastOpenAt : null,
      day: typeof p.day === 'string' && DAY_KEY.test(p.day) ? p.day : null,
      opensToday: count(p.opensToday),
      activeDays: count(p.activeDays),
    };
  } catch {
    return EMPTY_USAGE;
  }
}

export interface OpenRecord {
  next: UsageState;
  /** 1-based index of this open on the local day. */
  sessionIndex: number;
  activeDays: number;
  /** Null for the first open on record. */
  sinceLastOpenMs: number | null;
}

/** Counts one app open at `nowMs` on local day `today`. Pure. */
export function recordOpen(prev: UsageState, nowMs: number, today: string): OpenRecord {
  const sameDay = prev.day === today;
  const opensToday = (sameDay ? prev.opensToday : 0) + 1;
  const activeDays = sameDay ? Math.max(prev.activeDays, 1) : prev.activeDays + 1;
  return {
    next: { v: 1, lastOpenAt: nowMs, day: today, opensToday, activeDays },
    sessionIndex: opensToday,
    activeDays,
    sinceLastOpenMs: prev.lastOpenAt === null ? null : nowMs - prev.lastOpenAt,
  };
}

/**
 * Decides the install date. A stored value wins. Without one, this is
 * either a fresh install (today) or the first run of 1.1 over an existing
 * install (a 1.0.0 key present: `pre`). `write` says whether the result
 * still has to be stored.
 */
export function resolveInstallDate(raw: string | null, keys: string[], today: string): { installDate: string; write: boolean } {
  if (raw) {
    try {
      const v = JSON.parse(raw);
      if (v === PRE_INSTALL || (typeof v === 'string' && DAY_KEY.test(v))) return { installDate: v, write: false };
    } catch { /* corrupted: decide again below */ }
  }
  const hadData = keys.some(k => KEYS_1_0_0.includes(k));
  return { installDate: hadData ? PRE_INSTALL : today, write: true };
}

/** Install date that couldn't be read (storage failed, or the launch timed out). */
export const UNKNOWN_INSTALL = 'unknown';

/**
 * `install_week` and `days_since_install`; both `pre` for an install older
 * than this build, and both `unknown` when the date couldn't be read. Sent
 * on every event (P1-17), computed at send time so a session that crosses
 * midnight moves to the next day's bucket.
 */
export function installProps(installDate: string, today: string): { install_week: string; days_since_install: string } {
  if (installDate === PRE_INSTALL) return { install_week: PRE_INSTALL, days_since_install: PRE_INSTALL };
  if (installDate === UNKNOWN_INSTALL || !DAY_KEY.test(installDate)) {
    return { install_week: UNKNOWN_INSTALL, days_since_install: UNKNOWN_INSTALL };
  }
  const days = daysBetween(installDate, today);
  return {
    install_week: isoWeek(installDate) ?? 'unknown',
    days_since_install: days === null ? 'unknown' : bucketDaysSinceInstall(days),
  };
}

export interface KeyValueStore {
  get(options: { key: string }): Promise<{ value: string | null }>;
  set(options: { key: string; value: string }): Promise<void>;
  keys(): Promise<{ keys: string[] }>;
}

export type OpenProps = { since_last_open: string; session_index: string };
export type LaunchProps = {
  install_week: string;
  days_since_install: string;
  /** Absent for a page load in the background, which is not an open. */
  session_index?: string;
  active_days_total: string;
};

/**
 * The stateful side: loads the counters once, counts each open, writes back.
 * Opens are recorded one after another, so a resume that lands while the
 * launch is still reading storage can't lose an update.
 */
export function createUsageTracker(store: KeyValueStore, now: () => Date = () => new Date()) {
  let state: Promise<UsageState> | null = null;
  let chain: Promise<unknown> = Promise.resolve();

  const load = () => {
    if (!state) {
      state = store.get({ key: USAGE_KEY }).then(r => parseUsage(r.value)).catch(() => EMPTY_USAGE);
    }
    return state;
  };

  const open = (): Promise<{ record: OpenRecord; props: OpenProps }> => {
    const run = chain.then(async () => {
      const at = now();
      const today = toLocalDateStr(at);
      const record = recordOpen(await load(), at.getTime(), today);
      state = Promise.resolve(record.next);
      store.set({ key: USAGE_KEY, value: JSON.stringify(record.next) }).catch(() => { /* best effort */ });
      return {
        record,
        props: {
          since_last_open: bucketSinceLastOpen(record.sinceLastOpenMs),
          session_index: bucketSessionIndex(record.sessionIndex),
        },
      };
    });
    chain = run.catch(() => undefined);
    return run;
  };

  return {
    /**
     * A page load: settles the install date and, when the page loaded in
     * the foreground (`isOpen`), counts it as an open. A load in the
     * background (e.g. the web view reloading while the app is away) is not
     * an open; the next foregrounding is. Returns the props of `appLaunched`
     * and, for an open, of the cold-start `app_open`.
     */
    async launch(isOpen = true): Promise<{ launch: LaunchProps; open: OpenProps | null; installDate: string }> {
      // Queued first, so the launch is always the day's earlier open.
      const opened = isOpen ? open() : null;
      const today = toLocalDateStr(now());
      let installDate = today;
      try {
        const [{ value }, { keys }] = await Promise.all([store.get({ key: INSTALL_DATE_KEY }), store.keys()]);
        const resolved = resolveInstallDate(value, keys, today);
        installDate = resolved.installDate;
        if (resolved.write) {
          store.set({ key: INSTALL_DATE_KEY, value: JSON.stringify(installDate) }).catch(() => { /* best effort */ });
        }
      } catch {
        installDate = UNKNOWN_INSTALL;
      }
      const install = installProps(installDate, today);
      if (!opened) {
        const current = await chain.then(load);
        return { launch: { ...install, active_days_total: bucketActiveDays(current.activeDays) }, open: null, installDate };
      }
      const { record, props } = await opened;
      return {
        launch: {
          ...install,
          session_index: props.session_index,
          active_days_total: bucketActiveDays(record.activeDays),
        },
        open: props,
        installDate,
      };
    },
    /** A return to the foreground. */
    async resume(): Promise<OpenProps> {
      return (await open()).props;
    },
  };
}
