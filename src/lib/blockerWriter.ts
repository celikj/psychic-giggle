import { Capacitor } from '@capacitor/core';

/**
 * Where the Blocker tab's Screen Time effects run (roadmap P3-04b;
 * docs/research/native-blocker-plan.md, section 3), the same handover as
 * `taskWriter.ts` gives `tl_tasks` (P3-01b) and `itemWriter.ts` the item
 * keys (P3-02):
 *
 * - **iOS:** native code drives. `ShieldCoordinator`
 *   (ios/App/App/ShieldCoordinator.swift) keeps the widgets' snapshot and
 *   the block screen's current (step 3), registers the re-lock and block
 *   schedules (step 4) and, from step 5, every shield store, with the native
 *   Blocker tab.
 * - **Browser build (dev, e2e):** there is no native side. The web layer's
 *   effects drive as they always did.
 *
 * An effect taken out returns early on this flag, in the very commit its
 * native driver starts (ADR 0001 decision 6: one driving layer per effect).
 */
export const blockerDrivenNatively = Capacitor.getPlatform() === 'ios';
