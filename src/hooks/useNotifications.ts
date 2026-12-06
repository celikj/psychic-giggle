import { formatTime, msg } from '../lib/i18n';
import { useCallback, useEffect, useState } from 'react';
import { Capacitor, type PermissionState } from '@capacitor/core';
import type { LocalNotificationSchema } from '@capacitor/local-notifications';
import { usePersisted } from './usePersisted';
import { telemetry } from '../lib/telemetry';
import type { Daily } from '../types';
import { computeLeadReminder, deferOutOfQuietHours } from '../lib/notificationTimes';
import { webOwnedNotifications } from '../lib/trialReminder';

const isNative = Capacitor.isNativePlatform();

/** Fixed id for tonight's "still locked" nudge — at most one is ever pending. */
const EVENING_NUDGE_ID = 2_000_000_000;
/** Fixed id for the "emergency pass ended" note — at most one is ever pending. */
const EMERGENCY_END_ID = 2_000_000_001;

/** Deterministic 0..99,999,999 id from a daily's uuid, so re-syncing reschedules the same slot instead of piling up duplicates. */
function hashId(id: string): number {
  let h = 2166136261;
  for (let i = 0; i < id.length; i++) {
    h ^= id.charCodeAt(i);
    h = Math.imul(h, 16777619);
  }
  return Math.abs(h) % 100_000_000;
}

/**
 * Local reminders for the app-blocking side of TaskLock:
 * - a weekly heads-up before each timed locking daily starts gating apps,
 *   so it isn't a surprise — never between 00:00 and 00:30 local (the lead
 *   is moved to the evening before; see computeLeadReminder)
 * - a one-shot nudge tonight if locking items are still open by evening
 * - a note when an emergency pass runs out and apps lock again
 *
 * All three are recomputed from scratch on every sync (cancel everything
 * this app's web layer has scheduled, then reschedule the current set) —
 * simpler and more robust than trying to diff a small, cheap-to-rebuild
 * notification set. Since P2-05b "everything" means the web layer's own ids
 * only: native's day-5 trial reminder (`webOwnedNotifications`) stays.
 * The only time computed here is the lead reminder's, in
 * src/lib/notificationTimes.ts; the other two are fixed or given.
 */
export function useNotifications() {
  const [enabled, setEnabledPersisted] = usePersisted('tl_notifications_enabled', false);
  const [permission, setPermission] = useState<PermissionState>('prompt');

  const refreshPermission = useCallback(async () => {
    if (!isNative) return;
    try {
      const { LocalNotifications } = await import('@capacitor/local-notifications');
      const { display } = await LocalNotifications.checkPermissions();
      setPermission(display);
    } catch { /* plugin unavailable */ }
  }, []);

  useEffect(() => { refreshPermission(); }, [refreshPermission]);

  /**
   * `source` says where the user asked for reminders: the prompt after their
   * first timed locking daily, or the Settings switch (the default).
   */
  const setEnabled = useCallback(async (value: boolean, source: 'prompt' | 'settings' = 'settings') => {
    if (!value) {
      setEnabledPersisted(false);
      return;
    }
    if (!isNative) {
      setEnabledPersisted(true); // no-op on web, but keep the toggle consistent
      return;
    }
    // `prior` tells a real answer to the system dialog (prior = prompt) from
    // iOS repeating an earlier one without asking again.
    const prior = permission;
    try {
      const { LocalNotifications } = await import('@capacitor/local-notifications');
      const { display } = await LocalNotifications.requestPermissions();
      telemetry.track('notification_permission_result', { result: display, prior, source });
      setPermission(display);
      setEnabledPersisted(display === 'granted');
    } catch {
      telemetry.track('notification_permission_result', { result: 'error', prior, source });
      setEnabledPersisted(false);
    }
  }, [setEnabledPersisted, permission]);

  /** Rebuilds every notification this app owns from the current app state. */
  const resync = useCallback(async (dailies: Daily[], hasOpenLockTonight: boolean, emergencyPassExpiresAt?: number | null) => {
    if (!isNative) return;
    try {
      const { LocalNotifications } = await import('@capacitor/local-notifications');
      const pending = await LocalNotifications.getPending();
      // Only the web layer's own ids are cancelled (P2-05b): the day-5 trial
      // reminder is native's, is listed here too, and every sync used to
      // remove everything pending.
      const ours = webOwnedNotifications(pending.notifications);
      if (ours.length) {
        await LocalNotifications.cancel({ notifications: ours });
      }
      if (!enabled || permission !== 'granted') return;

      const notifications: LocalNotificationSchema[] = [];

      for (const d of dailies.filter(d => d.isLocking && d.time)) {
        // The title says the real lead, which is longer than usual when the
        // reminder was moved out of the quiet hours.
        const { minuteOfDay, dayOffset, leadMinutes } = computeLeadReminder(d.time!);
        const leadHour = Math.floor(minuteOfDay / 60);
        const leadMinute = minuteOfDay % 60;

        for (const jsWeekday of d.targetDays) {
          const shifted = ((jsWeekday + dayOffset) % 7 + 7) % 7;
          notifications.push({
            id: hashId(d.id) * 10 + shifted,
            title: msg('in.min', { emoji: d.emoji, title: d.title, leadMinutes }),
            body: msg('apps.lock.at.until.it.s.done', { value: formatTime(d.time!) }),
            schedule: { on: { weekday: (shifted + 1) as 1 | 2 | 3 | 4 | 5 | 6 | 7, hour: leadHour, minute: leadMinute } },
          });
        }
      }

      // Fixed at 20:00, so never inside the quiet hours.
      if (hasOpenLockTonight) {
        const at = new Date();
        at.setHours(20, 0, 0, 0);
        if (at.getTime() > Date.now()) {
          notifications.push({
            id: EVENING_NUDGE_ID,
            title: msg('still.locked'),
            body: msg('you.ve.got.locking.items.open.tonight'),
            schedule: { at },
          });
        }
      }

      // Fires even if the app is closed when the pass runs out, so the
      // re-lock isn't silent. Like every reminder it respects the quiet
      // hours (D17): a pass ending between 00:00 and 00:30 is delivered at
      // 00:30. The lock itself still applies at the pass's end.
      if (emergencyPassExpiresAt && emergencyPassExpiresAt > Date.now()) {
        notifications.push({
          id: EMERGENCY_END_ID,
          title: msg('emergency.pass.ended'),
          body: msg('your.apps.are.locked.again.finish.your'),
          schedule: { at: deferOutOfQuietHours(new Date(emergencyPassExpiresAt)) },
        });
      }

      if (notifications.length) await LocalNotifications.schedule({ notifications });
    } catch {
      /* best effort — in-app blocking still works without reminders */
    }
  }, [enabled, permission]);

  return { enabled, setEnabled, permission, isNative, resync };
}

export type NotificationsController = ReturnType<typeof useNotifications>;
