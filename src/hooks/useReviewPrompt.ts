import { useCallback, useEffect, useRef } from 'react';
import { Preferences } from '@capacitor/preferences';
import pkgJson from '../../package.json';
import { telemetry } from '../lib/telemetry';
import { requestStoreReview } from '../native/review';
import { FIRST_UNLOCK_OFFER_DELAY_MS } from '../lib/paywallTiming';
import {
  EMPTY_REVIEW_STATE,
  REVIEW_STATE_KEY,
  loadReviewState,
  recordRequest,
  recordUnlockDay,
  reviewBlockedBy,
  type ReviewState,
  type ReviewTrigger,
} from '../lib/reviewPrompt';

/**
 * After an unlock, wait until the celebration is over and the first-unlock
 * offer (D11) has had its chance to open: the rules then see that paywall
 * and stay quiet.
 */
export const REVIEW_AFTER_UNLOCK_MS = FIRST_UNLOCK_OFFER_DELAY_MS + 1500;
/** After the "streak saved" note goes away. */
export const REVIEW_AFTER_STREAK_SAVED_MS = 1000;

interface Live {
  /** A paywall or the dismiss-reason question is on screen. */
  paywallOpen: boolean;
  /** When a paywall last closed (usePaywall). */
  paywallClosedAt: number | null;
  onboardingVisible: boolean;
  /** Any shield is on, or locking items are left (src/lib/reviewPrompt.ts). */
  shieldOn: boolean;
  /** All of today's locking items are still done (an unlock wasn't undone). */
  allLockingDone: boolean;
  /** Today, local `YYYY-MM-DD`. */
  today: string;
}

/**
 * The review prompt's wiring (P1-17). App.tsx reports the positive moments
 * (`noteUnlock`, `noteStreakSaved`) and keeps `live` current; the rules in
 * src/lib/reviewPrompt.ts decide, after a short wait, with the values of
 * that moment.
 */
export function useReviewPrompt(live: Live) {
  const state = useRef<ReviewState | null>(null);
  const loading = useRef<Promise<ReviewState> | null>(null);
  const load = useCallback(() => {
    if (state.current) return Promise.resolve(state.current);
    loading.current ??= loadReviewState(Preferences).then(s => (state.current = s));
    return loading.current;
  }, []);
  const save = (next: ReviewState) => {
    state.current = next;
    Preferences.set({ key: REVIEW_STATE_KEY, value: JSON.stringify(next) }).catch(() => { /* best effort */ });
  };

  const liveRef = useRef(live);
  liveRef.current = live;

  // Close times of the moments that rule a request out for a while.
  const onboardingClosedAt = useRef<number | null>(null);
  const sheetClosedAt = useRef<number | null>(null);
  const wasOnboarding = useRef(live.onboardingVisible);
  const wasPaywall = useRef(live.paywallOpen);
  useEffect(() => {
    if (wasOnboarding.current && !live.onboardingVisible) onboardingClosedAt.current = Date.now();
    wasOnboarding.current = live.onboardingVisible;
  }, [live.onboardingVisible]);
  useEffect(() => {
    if (wasPaywall.current && !live.paywallOpen) sheetClosedAt.current = Date.now();
    wasPaywall.current = live.paywallOpen;
  }, [live.paywallOpen]);

  const timers = useRef<number[]>([]);
  useEffect(() => () => { for (const t of timers.current) window.clearTimeout(t); }, []);

  const consider = useCallback(async (trigger: ReviewTrigger) => {
    const current = await load();
    const l = liveRef.current;
    if (trigger === 'unlock_day' && !l.allLockingDone) return; // un-checked meanwhile
    const now = Date.now();
    const closed = [l.paywallClosedAt, sheetClosedAt.current].filter((t): t is number => t !== null);
    const blocked = reviewBlockedBy({
      trigger,
      state: current,
      version: pkgJson.version,
      now,
      paywallOpen: l.paywallOpen,
      paywallClosedAt: closed.length ? Math.max(...closed) : null,
      onboardingVisible: l.onboardingVisible,
      onboardingClosedAt: onboardingClosedAt.current,
      errorAt: telemetry.lastErrorAt(),
      shieldOn: l.shieldOn,
    });
    if (blocked) return;
    save(recordRequest(current, now, pkgJson.version));
    telemetry.track('review_prompt_requested', { trigger });
    void requestStoreReview();
  }, [load]);

  const later = (trigger: ReviewTrigger, ms: number) => {
    timers.current.push(window.setTimeout(() => { void consider(trigger); }, ms));
  };

  /** The day's locking items are all done and the apps unlocked (the celebration). */
  const noteUnlock = useCallback(() => {
    void load().then(s => {
      save(recordUnlockDay(s ?? EMPTY_REVIEW_STATE, liveRef.current.today));
      later('unlock_day', REVIEW_AFTER_UNLOCK_MS);
    });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [load]);

  /** The "streak saved" note went away. */
  const noteStreakSaved = useCallback(() => {
    later('streak_saved', REVIEW_AFTER_STREAK_SAVED_MS);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  return { noteUnlock, noteStreakSaved };
}
