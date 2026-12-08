import { useCallback } from 'react';
import { Capacitor, type PermissionState } from '@capacitor/core';
import { usePersisted } from './usePersisted';

const isNative = Capacitor.isNativePlatform();

/**
 * The reminders switch, for the browser build.
 *
 * On a device the reminders are native from P3-06: `ReminderRules` and
 * `ReminderScheduler` (ios/App/TaskLockKit) plan and schedule them through
 * UNUserNotificationCenter, the Settings switch is the native Settings tab's
 * and the Dailies tab's prompt goes to the same scheduler; the Capacitor
 * Local Notifications plugin is gone. Nothing is scheduled here any more, and
 * the switch only keeps the flag consistent in a browser, as it did.
 */
export function useNotifications() {
  const [enabled, setEnabledPersisted] = usePersisted('tl_notifications_enabled', false);

  // `source` says where the user asked for reminders (the prompt after their
  // first timed locking daily, or the Settings switch); on a device it is the
  // native scheduler's to read, and a browser has no permission to ask for.
  const setEnabled = useCallback(async (value: boolean, _source: 'prompt' | 'settings' = 'settings') => {
    if (!value) {
      setEnabledPersisted(false);
      return;
    }
    if (!isNative) {
      setEnabledPersisted(true); // no-op on web, but keep the toggle consistent
    }
    // A device: the native scheduler carries the switch out (`ReminderScheduler.setEnabled`).
  }, [setEnabledPersisted]);

  // The permission is the native scheduler's business; a browser has none, so the word stays the first one.
  return { enabled, setEnabled, permission: 'prompt' as PermissionState, isNative };
}

export type NotificationsController = ReturnType<typeof useNotifications>;
