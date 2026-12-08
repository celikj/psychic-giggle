import { useEffect, useMemo, useRef } from 'react';
import ScreenTime, { isNativeIOS } from '../native/screenTime';
import { blockerDrivenNatively } from '../lib/blockerWriter';
import type { Store } from './useStore';
import {
  buildShieldSnapshot,
  serializeShieldSnapshot,
  shieldSnapshotContentKey,
} from '../lib/shieldSnapshot';
import { effectiveShieldStyle, type ShieldPrefs } from '../lib/shieldThemes';

/**
 * Keeps the block screen's App Group snapshot (src/lib/shieldSnapshot.ts) in
 * step with the app, so the shield can say why apps are locked and what's
 * left even when the app hasn't been opened today.
 *
 * Writes only once everything has loaded (`ready`), so a premium user's look
 * or a streak is never overwritten by the defaults shown before hydration,
 * and only when the content actually changed.
 *
 * On iOS this hook is the browser build's only (P3-04b, step 3): the native
 * `ShieldCoordinator` builds and writes the snapshot there, from the same
 * rules (`ShieldSnapshotBuilder`), and this one calls nothing.
 */
export function useShieldSnapshotSync(
  store: Store,
  isPremium: boolean,
  prefs: ShieldPrefs,
  ready: boolean,
) {
  const style = useMemo(
    () => effectiveShieldStyle(prefs, isPremium),
    [prefs.theme, prefs.message, isPremium], // eslint-disable-line react-hooks/exhaustive-deps
  );

  const snapshot = useMemo(
    () => buildShieldSnapshot({
      tasks: store.tasks,
      dailies: store.dailies,
      habits: store.habits,
      focusSession: store.focusSession,
      scheduledBlocks: store.scheduledBlocks,
      strictEnabled: store.strictEnabled,
      style,
    }),
    // store.today: the agenda starts at today, so it must be rebuilt at midnight.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [store.tasks, store.dailies, store.habits, store.focusSession, store.scheduledBlocks, store.strictEnabled, style, store.today],
  );

  const contentKey = shieldSnapshotContentKey(snapshot);
  const lastWritten = useRef<string | null>(null);

  useEffect(() => {
    if (!ready || !isNativeIOS || blockerDrivenNatively) return;
    if (lastWritten.current === contentKey) return;
    lastWritten.current = contentKey;
    ScreenTime.updateShieldState({ json: serializeShieldSnapshot(snapshot) }).catch(() => {
      // Older native build without the method, or a rejected write: try
      // again on the next change rather than never.
      lastWritten.current = null;
    });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [ready, contentKey]);
}
