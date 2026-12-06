import { msg } from './i18n';
import { Capacitor } from '@capacitor/core';
import { Store } from './store';
import { NativeTelemetry, type NativeTelemetryProps } from '../native/telemetry';
import type { AuthorizationState } from '../native/screenTime';
import type { TelemetryProps } from './telemetry';

/**
 * The first session (roadmap P1-14): the first locking item is the user's
 * own, and the session ends with a working block. Pure decisions here; the
 * screens are the last two intro steps in components/Onboarding.tsx.
 */

/** Minutes offered for the one-off "try it now" lock. The first is preselected. */
export const TRY_NOW_MINUTES = [30, 45, 60] as const;
export type TryNowMinutes = typeof TRY_NOW_MINUTES[number];

export const FIRST_ITEM_MAX_LENGTH = 80;
/** Time a new "every day" first item starts locking at, unless changed. */
export const FIRST_ITEM_DEFAULT_TIME = '09:00';

export type FirstItemWhen = 'today' | 'daily';

/**
 * Ideas the user can tap to fill the field. None is preselected: the field
 * starts empty, so the first locking item is always typed or chosen.
 */
export interface FirstItemSuggestion {
  title: string;
  when: FirstItemWhen;
  time?: string;
}

export const FIRST_ITEM_SUGGESTIONS: readonly FirstItemSuggestion[] = [
  { title: msg('finish.my.homework'), when: 'today' },
  { title: msg('work.on.my.project.for.an.hour'), when: 'today' },
  { title: msg('clean.up.the.kitchen'), when: 'today' },
  // The locking morning routine from the first-run choices (P1-15).
  { title: msg('morning.routine'), when: 'daily', time: '07:30' },
];

export interface FirstItemDraft {
  title: string;
  when: FirstItemWhen;
  /** "HH:MM", used when `when` is `daily`. */
  time: string;
  /** The suggestion the title was filled from, if it wasn't edited since. */
  fromSuggestion: boolean;
}

export type FirstItemPlan =
  | { kind: 'task'; title: string }
  | { kind: 'daily'; title: string; time: string };

const TIME = /^([01]\d|2[0-3]):[0-5]\d$/;

/** What the "lock until it's done" button creates, or null while it can't. */
export function planFirstItem(draft: FirstItemDraft): FirstItemPlan | null {
  const title = draft.title.trim().slice(0, FIRST_ITEM_MAX_LENGTH);
  if (!title) return null;
  if (draft.when === 'today') return { kind: 'task', title };
  return { kind: 'daily', title, time: TIME.test(draft.time) ? draft.time : FIRST_ITEM_DEFAULT_TIME };
}

/**
 * What the intro's last step shows (`try_now`), from live state, so it is
 * right again after a web view reload (P1-13 restores the step):
 * - `running`: the try-it-now lock is on.
 * - `locked`: the first item already locks apps now, so a timed lock on top
 *   would block nothing more; the step says the apps are locked instead.
 * - `offer`: blocking is set up and nothing is locked: offer the lock.
 * - `none`: no block is possible here (browser, no Screen Time access, no
 *   apps chosen). The step is left out.
 *
 * Never offered without approved access: native refuses to shield then, and
 * a "not determined" reading must not look like a working block.
 */
export type TryNowState = 'running' | 'locked' | 'offer' | 'none';

export function tryNowState(i: {
  isNativeIOS: boolean;
  authorization: AuthorizationState;
  selectionCount: number;
  /** Blocking switch ("Lock until tasks done"). */
  enabled: boolean;
  focusActive: boolean;
  /** Some locking item gates apps right now (`!allLockingDone`). */
  lockingNow: boolean;
}): TryNowState {
  if (!i.isNativeIOS || i.authorization !== 'approved' || i.selectionCount === 0) return 'none';
  if (i.focusActive) return 'running';
  if (i.lockingNow && i.enabled) return 'locked';
  return 'offer';
}

/** How the intro ended, for `onboarding_completed`. */
export type TryNowOutcome = 'started' | 'declined' | 'locked_by_item' | 'unavailable';

export function onboardingCompletedProps(i: {
  firstItem: 'typed' | 'suggestion' | 'none';
  tryNow: TryNowOutcome;
}): TelemetryProps {
  return {
    first_item: i.firstItem,
    // P1-11's `user_set`: the intro's first item is always the user's own;
    // absent when none was created, so it isn't counted either way.
    user_set: i.firstItem === 'none' ? undefined : true,
    try_now: i.tryNow,
  };
}

// ---- first_shield_applied ----

/**
 * `tl_first_locking`: JSON `{ "user_set": boolean }`, the `user_set` of the
 * install's first locking item, so `first_shield_applied` can carry it.
 * Telemetry only and optional: written only when `first_block_created` fires
 * (noteFirstLocking), so an install whose first locking item predates this
 * build never has it, and its events leave `user_set` out.
 *
 * On a device the native telemetry keeps the marker (P2-08b): both functions
 * below ask it there, and the bookkeeping in this file serves browsers and
 * e2e only.
 */
const nativeKeepsIt = () => Capacitor.isNativePlatform();
export const FIRST_LOCKING_KEY = 'tl_first_locking';

export function parseFirstLocking(raw: string | null): { user_set: boolean } | null {
  if (raw === null) return null;
  try {
    const v = JSON.parse(raw) as unknown;
    if (v && typeof v === 'object' && typeof (v as { user_set?: unknown }).user_set === 'boolean') {
      return { user_set: (v as { user_set: boolean }).user_set };
    }
  } catch { /* corrupted: treat as unknown */ }
  return null;
}

/** The stored value once read (null: none stored). */
let stored: { user_set: boolean } | null | undefined;
/** Noted this session before the stored value was known; used when none is stored. */
let noted: { user_set: boolean } | null = null;

async function loadStored(): Promise<{ user_set: boolean } | null> {
  if (stored !== undefined) return stored;
  let value: string | null = null;
  try {
    value = (await Store.get({ key: FIRST_LOCKING_KEY })).value;
  } catch { /* unavailable: unknown */ }
  if (stored === undefined) stored = parseFirstLocking(value);
  return stored;
}

async function loadFirstLocking(): Promise<{ user_set: boolean } | null> {
  return (await loadStored()) ?? noted;
}

/**
 * Records the first locking item's `user_set`, once: later items never
 * overwrite it. Noted in memory at once, so a shield applied a moment later
 * (the first item locks apps right away) already carries it.
 */
export async function rememberFirstLocking(userSet: boolean): Promise<void> {
  if (nativeKeepsIt()) {
    await NativeTelemetry.rememberFirstLocking({ userSet }).catch(() => { /* best effort */ });
    return;
  }
  if (stored || noted) return;
  noted = { user_set: userSet };
  if ((await loadStored()) !== null) return;
  stored = noted;
  await Store.set({ key: FIRST_LOCKING_KEY, value: JSON.stringify(stored) }).catch(() => { /* best effort */ });
}

/** A first_block_created that may be firing right now, and its `user_set`. */
let pending: Promise<void> | null = null;

/**
 * Keeps `userSet` as the first locking item's if `fired` (the result of
 * `telemetry.trackOnce('first_block_created')`) resolves true. Called in the
 * same tick the item is added, so a shield applied for it right after waits
 * for the answer instead of missing it.
 */
export function noteFirstLocking(fired: Promise<boolean>, userSet: boolean): void {
  const prev = pending;
  pending = (async () => {
    if (prev) await prev;
    let didFire = false;
    try { didFire = await fired; } catch { /* unknown: keep nothing */ }
    if (didFire) await rememberFirstLocking(userSet);
  })();
}

export type ShieldContextName = 'tasks' | 'schedule' | 'focus';

/** Props for `first_shield_applied`: which shield, whether it was the try-it-now lock, and `user_set`. */
export async function firstShieldProps(context: ShieldContextName, tryNow: boolean): Promise<TelemetryProps> {
  if (nativeKeepsIt()) {
    // `user_set` is the marker's; it is left out when there is none, or when native cannot answer.
    const { props } = await NativeTelemetry.firstShieldProps({ context, tryNow })
      .catch((): { props: NativeTelemetryProps } => ({ props: {} }));
    return { context, try_now: tryNow, ...(typeof props.user_set === 'boolean' ? { user_set: props.user_set } : {}) };
  }
  if (pending) await pending;
  const first = await loadFirstLocking();
  return { context, try_now: tryNow, user_set: first?.user_set };
}

/** Test-only. */
export function __resetFirstLockingForTests() {
  stored = undefined;
  noted = null;
  pending = null;
}
