import { Capacitor } from '@capacitor/core';

/**
 * Who writes the first run's flags (roadmap P3-02b; plan section 6 of
 * docs/research/native-dailies-habits-plan.md), the same handover as
 * `itemWriter.ts` gives the item keys:
 *
 * - **iOS:** native code writes `tl_onboarded`, `tl_starter_done` and
 *   `tl_first_unlock_paywall_shown` (`FirstRunFlags` in TaskLockKit). The
 *   onboarding's end, the routine builder and the first-unlock offer are
 *   native, and the web hooks of the three keys are read-only. The React
 *   intro, still the fallback when the native onboarding cannot present,
 *   hands its end to native (`NativeOnboarding.complete`). The one web write
 *   left is the backup restore's `tl_onboarded`, a key-level write followed
 *   by a reload, as restore and Clear data are for every key.
 * - **Browser build (dev, e2e):** the web layer writes them as before.
 */
export const firstRunWrittenNatively = Capacitor.getPlatform() === 'ios';
