import { useEffect, useRef, useState } from 'react';
import type { Daily, Task } from '../types';
import type { ScreenTimeStatus } from '../native/screenTime';
import { usePersisted } from './usePersisted';
import {
  countCompletedLocking,
  stepUnlockWatch,
  shouldOfferAfterUnlock,
  UNLOCK_WATCH_START,
  FIRST_UNLOCK_OFFER_DELAY_MS,
  type UnlockWatch,
} from '../lib/paywallTiming';

interface Inputs {
  /** Stored items and settings have loaded (App.tsx `ready`). */
  ready: boolean;
  tasks: Task[];
  dailies: Daily[];
  today: string;
  allLockingDone: boolean;
  isNativeIOS: boolean;
  status: ScreenTimeStatus;
  isPremium: boolean;
  /** The intro or the routine builder is on screen. */
  onboardingVisible: boolean;
  /**
   * Opens the paywall (source `first_unlock`); false if it didn't open.
   * `onNotShown` runs if the cover turns out not to have appeared after all
   * (on a device the native router refuses a cover while another is up: the
   * Tasks tab's limit paywall, or the day-7 weekly report, P2-06b).
   */
  offer: (onNotShown: () => void) => boolean;
}

/**
 * D11: Premium is offered once, right after the user's first unlock: the
 * first time completing a locking item actually lifts the shield and the
 * apps open (stepUnlockWatch). It waits for the "Apps Unlocked!" celebration
 * to finish, and is dropped if the item was un-checked meanwhile. "Shown" is
 * stored only once it opens, so an unlock that couldn't show it (another
 * paywall open, the intro replaying) leaves it for the next one: on a device
 * the flag is taken back when the cover was refused.
 *
 * Off-device there is no shield, so this never fires there, except that the
 * e2e suite can set `window.__tlMockShield = true` to stand in for a device
 * with blocking set up: the task shield then reads "on" exactly while
 * locking items are pending. Like the other web mocks, never reachable on a
 * device, where the real shield status is used.
 */
export function useFirstUnlockOffer(i: Inputs) {
  const [shown, setShown, shownReady] = usePersisted('tl_first_unlock_paywall_shown', false);
  // Stored by builds before P1-12 after their end-of-setup paywall (D11
  // dropped it). Read only, never written.
  const [legacyShown, , legacyReady] = usePersisted('tl_onboarding_paywall_shown', false);

  const completedLocking = countCompletedLocking(i.tasks, i.dailies, i.today);
  const mockShield = !i.isNativeIOS && typeof window !== 'undefined'
    && (window as { __tlMockShield?: unknown }).__tlMockShield === true;
  const taskShield = i.isNativeIOS ? i.status.tasksBlocking : mockShield && !i.allLockingDone;
  const otherShield = i.isNativeIOS ? i.status.scheduleBlocking || i.status.focusBlocking : false;

  const watch = useRef<UnlockWatch>(UNLOCK_WATCH_START);
  const [pending, setPending] = useState(false);

  // Latest values for the delayed check.
  const live = useRef({ i, shown, legacyShown, flagsReady: shownReady && legacyReady });
  live.current = { i, shown, legacyShown, flagsReady: shownReady && legacyReady };

  useEffect(() => {
    if (!i.ready) return;
    const { next, unlocked } = stepUnlockWatch(watch.current, {
      lockingPending: !i.allLockingDone,
      completedLocking,
      taskShield,
      otherShield,
    });
    watch.current = next;
    if (unlocked) setPending(true);
  }, [i.ready, i.allLockingDone, completedLocking, taskShield, otherShield]);

  useEffect(() => {
    if (!pending) return;
    const id = setTimeout(() => {
      setPending(false);
      const { i: now, shown: wasShown, legacyShown: legacy, flagsReady } = live.current;
      // Un-checked during the celebration: the apps are locked again.
      if (!now.allLockingDone || !flagsReady) return;
      if (!shouldOfferAfterUnlock({
        shown: wasShown,
        legacyOnboardingOfferShown: legacy,
        isPremium: now.isPremium,
        onboardingVisible: now.onboardingVisible,
      })) return;
      // The flag is the cover's: if the native router refuses it, it is taken back and the offer stays due.
      if (now.offer(() => setShown(false))) setShown(true);
    }, FIRST_UNLOCK_OFFER_DELAY_MS);
    return () => clearTimeout(id);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [pending]);
}
