import { useEffect, useRef, useState } from 'react';
import type { Daily, Task } from '../types';
import type { ScreenTimeStatus } from '../native/screenTime';
import { usePersisted } from './usePersisted';
import { firstRunWrittenNatively } from '../lib/firstRunWriter';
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
  /** Opens the paywall (source `first_unlock`); false if it didn't open. */
  offer: () => boolean;
}

/**
 * D11: Premium is offered once, right after the user's first unlock: the
 * first time completing a locking item actually lifts the shield and the
 * apps open (stepUnlockWatch). It waits for the "Apps Unlocked!" celebration
 * to finish, and is dropped if the item was un-checked meanwhile. "Shown" is
 * stored only once it opens, so an unlock that couldn't show it (another
 * paywall open, the intro replaying) leaves it for the next one.
 *
 * Off-device there is no shield, so this never fires there, except that the
 * e2e suite can set `window.__tlMockShield = true` to stand in for a device
 * with blocking set up: the task shield then reads "on" exactly while
 * locking items are pending. Like the other web mocks, never reachable on a
 * device, where the real shield status is used.
 *
 * On iOS the watch is native from P3-02b (`FirstUnlockWatch` in TaskLockKit),
 * the only driver and the only writer of `tl_first_unlock_paywall_shown`:
 * there this hook only reads, and never steps or offers (`native`). It is
 * the browser build's until P3-08.
 */
export function useFirstUnlockOffer(i: Inputs, native: boolean = firstRunWrittenNatively) {
  const [shown, setShown, shownReady] = usePersisted('tl_first_unlock_paywall_shown', false, { readOnly: native });
  // Stored by builds before P1-12 after their end-of-setup paywall (D11
  // dropped it). Read only, never written.
  const [legacyShown, , legacyReady] = usePersisted('tl_onboarding_paywall_shown', false, { readOnly: native });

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
    if (native || !i.ready) return;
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
      if (now.offer()) setShown?.(true);
    }, FIRST_UNLOCK_OFFER_DELAY_MS);
    return () => clearTimeout(id);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [pending]);
}
