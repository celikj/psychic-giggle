import type { KeyValueStore } from './telemetryUsage';

/**
 * When to ask iOS for its App Store review prompt (roadmap P1-17). Pure, so
 * the rules are unit tested; src/hooks/useReviewPrompt.ts wires them to the
 * app and src/native/review.ts makes the call.
 *
 * There is deliberately no "Do you like the app?" step in front of it:
 * routing unhappy users away from the review prompt is review gating, which
 * the App Store Review Guidelines don't allow. iOS decides whether the
 * prompt is actually shown (at most three times a year per app) and never
 * says, so `review_prompt_requested` counts requests, not prompts.
 *
 * The rules:
 * - Trigger: `unlock_day`, the "Apps Unlocked!" moment, all of the day's
 *   locking items done, once the celebration (and a first-unlock offer, if
 *   one is due) has had its turn. A saved streak (an automatic freeze) was
 *   considered and dropped: its note shows at the first open of a day after
 *   a missed one, while that day's locking items still hold the shield up,
 *   so the shield rule below would almost always stop it, and a missed day
 *   is a doubtful "positive moment" anyway.
 * - Engagement: at least REVIEW_MIN_UNLOCK_DAYS distinct days with that
 *   unlock on this install (counted from this build on), so the person has
 *   used the app for real.
 * - At most once per app version, and REVIEW_MIN_GAP_DAYS between requests.
 * - Never right after the paywall, the dismiss-reason question, onboarding
 *   or an app error: none open, and none within REVIEW_QUIET_MS.
 * - Never right after a block screen: not while any shield is on (the task
 *   lock, a scheduled block or a focus session). The app can't see the
 *   shield itself, so "a shield is up" stands for "may have just come from
 *   one".
 */

/** Kept a union so another positive moment can be added without changing the event. */
export type ReviewTrigger = 'unlock_day';

export const REVIEW_MIN_UNLOCK_DAYS = 3;
export const REVIEW_MIN_GAP_DAYS = 120;
export const REVIEW_QUIET_MS = 10 * 60 * 1000;

const DAY_MS = 24 * 60 * 60 * 1000;

/**
 * `tl_review_prompt`, JSON. New in P1-17 and additive: absent in earlier
 * data, which reads as EMPTY_REVIEW_STATE (no unlock days yet, never asked).
 */
export const REVIEW_STATE_KEY = 'tl_review_prompt';

export interface ReviewState {
  v: 1;
  /** Distinct local days with an unlock, counted from this build on. */
  unlockDays: number;
  /** Local `YYYY-MM-DD` of the latest counted unlock. */
  lastUnlockDay: string | null;
  /** Epoch ms of the latest request. */
  lastRequestedAt: number | null;
  /** App version (`package.json`, e.g. `1.1.0`) of the latest request. */
  lastRequestedVersion: string | null;
}

export const EMPTY_REVIEW_STATE: ReviewState = {
  v: 1, unlockDays: 0, lastUnlockDay: null, lastRequestedAt: null, lastRequestedVersion: null,
};

const DAY_KEY = /^\d{4}-\d{2}-\d{2}$/;

/** Reads the stored state; anything missing, corrupted or unknown starts over (which only delays a request). */
export function parseReviewState(raw: string | null): ReviewState {
  if (!raw) return EMPTY_REVIEW_STATE;
  try {
    const p = JSON.parse(raw);
    if (!p || typeof p !== 'object' || p.v !== 1) return EMPTY_REVIEW_STATE;
    const count = typeof p.unlockDays === 'number' && Number.isInteger(p.unlockDays) && p.unlockDays >= 0 ? p.unlockDays : 0;
    return {
      v: 1,
      unlockDays: count,
      lastUnlockDay: typeof p.lastUnlockDay === 'string' && DAY_KEY.test(p.lastUnlockDay) ? p.lastUnlockDay : null,
      lastRequestedAt: typeof p.lastRequestedAt === 'number' && Number.isFinite(p.lastRequestedAt) ? p.lastRequestedAt : null,
      lastRequestedVersion: typeof p.lastRequestedVersion === 'string' ? p.lastRequestedVersion : null,
    };
  } catch {
    return EMPTY_REVIEW_STATE;
  }
}

export async function loadReviewState(storage: Pick<KeyValueStore, 'get'>): Promise<ReviewState> {
  try {
    return parseReviewState((await storage.get({ key: REVIEW_STATE_KEY })).value);
  } catch {
    return EMPTY_REVIEW_STATE;
  }
}

/** Counts an unlock on local day `today`, once per day. Pure. */
export function recordUnlockDay(state: ReviewState, today: string): ReviewState {
  if (state.lastUnlockDay === today) return state;
  return { ...state, unlockDays: state.unlockDays + 1, lastUnlockDay: today };
}

/** Records a request. Pure. */
export function recordRequest(state: ReviewState, now: number, version: string): ReviewState {
  return { ...state, lastRequestedAt: now, lastRequestedVersion: version };
}

export interface ReviewMoment {
  trigger: ReviewTrigger;
  state: ReviewState;
  version: string;
  now: number;
  /** A paywall or the dismiss-reason question is on screen. */
  paywallOpen: boolean;
  /** When a paywall or the dismiss-reason question last closed this session. */
  paywallClosedAt: number | null;
  /** The intro or the routine builder is on screen. */
  onboardingVisible: boolean;
  /** When the intro or the routine builder last closed this session. */
  onboardingClosedAt: number | null;
  /** The last app error this session. */
  errorAt: number | null;
  /** Any shield is on: locking items left, a scheduled block or a focus session. */
  shieldOn: boolean;
}

export type ReviewBlock =
  | 'too_few_days'
  | 'same_version'
  | 'too_soon'
  | 'paywall'
  | 'onboarding'
  | 'error'
  | 'shield';

/** Why not, or null when the prompt may be requested now. */
export function reviewBlockedBy(m: ReviewMoment): ReviewBlock | null {
  const recent = (at: number | null) => at !== null && m.now - at >= 0 && m.now - at < REVIEW_QUIET_MS;
  if (m.state.unlockDays < REVIEW_MIN_UNLOCK_DAYS) return 'too_few_days';
  if (m.state.lastRequestedVersion === m.version) return 'same_version';
  if (m.state.lastRequestedAt !== null) {
    const since = m.now - m.state.lastRequestedAt;
    // A clock set back can't prove the gap: wait.
    if (since < 0 || since < REVIEW_MIN_GAP_DAYS * DAY_MS) return 'too_soon';
  }
  if (m.paywallOpen || recent(m.paywallClosedAt)) return 'paywall';
  if (m.onboardingVisible || recent(m.onboardingClosedAt)) return 'onboarding';
  if (recent(m.errorAt)) return 'error';
  if (m.shieldOn) return 'shield';
  return null;
}

export interface RequestOutcome {
  /** Why not, when the rules said no; iOS wasn't asked. */
  blocked: ReviewBlock | null;
  /** iOS was asked (native reported the request as made). */
  requested: boolean;
  /** The state to store: changed only when the request was made. */
  state: ReviewState;
}

/**
 * Applies the rules and, when they allow it, asks iOS (`ask`). The
 * once-per-version and gap bookkeeping is recorded only when native reports
 * the request as made: a request that couldn't be made (no foreground window
 * scene, say, because the app went to the background meanwhile) uses up
 * nothing.
 */
export async function requestIfAllowed(m: ReviewMoment, ask: () => Promise<boolean>): Promise<RequestOutcome> {
  const blocked = reviewBlockedBy(m);
  if (blocked) return { blocked, requested: false, state: m.state };
  let requested = false;
  try {
    requested = await ask();
  } catch {
    requested = false;
  }
  return { blocked: null, requested, state: requested ? recordRequest(m.state, m.now, m.version) : m.state };
}
