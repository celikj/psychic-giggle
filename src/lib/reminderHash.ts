/**
 * The reminder id of a daily (roadmap P3-06): the hash `useNotifications.ts`
 * always computed, moved here unchanged so that `scripts/gen-fixtures.mjs` can
 * generate the rows the Swift port (`ReminderRules.hashId`) is held to. Pure:
 * no imports, no React, no Capacitor.
 */

/** Deterministic 0..99,999,999 id from a daily's uuid, so re-syncing reschedules the same slot instead of piling up duplicates. */
export function hashId(id: string): number {
  let h = 2166136261;
  for (let i = 0; i < id.length; i++) {
    h ^= id.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return Math.abs(h) % 100_000_000;
}
