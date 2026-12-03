/**
 * Unique id for tasks, dailies, habits, focus sessions and scheduled blocks.
 * crypto.randomUUID only exists in secure contexts on newer WebKit, so it
 * gets a fallback rather than throwing (which would crash the action that
 * needed the id — starting a focus session, saving a schedule).
 */
export function uid(): string {
  return typeof crypto !== 'undefined' && typeof crypto.randomUUID === 'function'
    ? crypto.randomUUID()
    : `${Date.now()}-${Math.random().toString(36).slice(2, 11)}`;
}
