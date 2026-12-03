import { useCallback, useEffect, useState } from 'react';
import { App as CapApp } from '@capacitor/app';
import ScreenTime, { isNativeIOS, type ScreenTimeStatus } from '../native/screenTime';
import { usePersisted } from './usePersisted';
import { telemetry } from '../lib/telemetry';

const DEFAULT_STATUS: ScreenTimeStatus = {
  supported: false,
  authorization: 'unavailable',
  selectionCount: 0,
  blocking: false,
};

// See the VITE_SCREENSHOT_MODE comment in native/screenTime.ts — the real
// plugin is unreachable in a browser, so screenshot mode seeds a plausible
// "set up and actively blocking" status instead of the empty default.
const SCREENSHOT_STATUS: ScreenTimeStatus = {
  supported: true,
  authorization: 'approved',
  selectionCount: 7,
  blocking: true,
};

/**
 * Drives the native Screen Time blocker. On non-iOS platforms every action is a
 * no-op so the same UI renders harmlessly in the browser build.
 */
export function useScreenTime() {
  const [status, setStatus] = useState<ScreenTimeStatus>(
    import.meta.env.VITE_SCREENSHOT_MODE === 'true' ? SCREENSHOT_STATUS : DEFAULT_STATUS,
  );
  const [enabled, setEnabledPersisted] = usePersisted<boolean>('tl_screentime_enabled', false);
  const [busy, setBusy] = useState(false);

  // Activation-funnel milestones — each fires once so the setup drop-off
  // (grant access -> pick apps) is visible in analytics.
  const [authorizedTracked, setAuthorizedTracked] = usePersisted('tl_track_authorized', false);
  const [appsSelectedTracked, setAppsSelectedTracked] = usePersisted('tl_track_apps_selected', false);

  const refresh = useCallback(async () => {
    if (!isNativeIOS) return;
    try {
      setStatus(await ScreenTime.getStatus());
    } catch {
      /* plugin unavailable — leave defaults */
    }
  }, []);

  const setEnabled = useCallback(async (value: boolean) => {
    setEnabledPersisted(value);
    // Turning the feature off should immediately release any active shield.
    if (!value && isNativeIOS) {
      try { await ScreenTime.stopBlocking(); } catch { /* ignore */ }
      await refresh();
    }
  }, [refresh, setEnabledPersisted]);

  useEffect(() => {
    refresh();
  }, [refresh]);

  // Re-sync when the app comes back to the foreground (shield state lives in the OS).
  useEffect(() => {
    if (!isNativeIOS) return;
    const handle = CapApp.addListener('resume', () => { refresh(); });
    return () => { handle.then(h => h.remove()); };
  }, [refresh]);

  const requestPermission = useCallback(async () => {
    if (!isNativeIOS) return;
    setBusy(true);
    try {
      const result = await ScreenTime.requestAuthorization();
      if (result.authorization === 'approved' && !authorizedTracked) {
        telemetry.track('screen_time_auth_granted');
        setAuthorizedTracked(true);
      }
    } catch {
      /* user declined; refresh reflects it */
    } finally {
      await refresh();
      setBusy(false);
    }
  }, [refresh, authorizedTracked, setAuthorizedTracked]);

  const chooseApps = useCallback(async (type: 'tasks' | 'focus' = 'tasks') => {
    if (!isNativeIOS) return;
    setBusy(true);
    try {
      const result = await ScreenTime.selectApps({ type });
      if (type === 'tasks' && result.count > 0 && !appsSelectedTracked) {
        telemetry.track('screen_time_apps_selected');
        setAppsSelectedTracked(true);
      }
    } catch {
      /* cancelled */
    } finally {
      await refresh();
      setBusy(false);
    }
  }, [refresh, appsSelectedTracked, setAppsSelectedTracked]);

  /**
   * Keep the native re-arm schedules in step with which upcoming days (and,
   * for timed locking dailies, which specific times of day) still have
   * incomplete locking items — so apps re-lock even if TaskLock is never
   * opened.
   */
  const updateSchedule = useCallback(async (dates: string[], timedDates: Record<string, string[]>) => {
    if (!isNativeIOS) return;
    try {
      await ScreenTime.updateSchedule({ dates, timedDates, enabled });
    } catch {
      /* older native build without the method — in-app sync still works */
    }
  }, [enabled]);

  /** Push today's lock state to the home screen widget. */
  const updateWidgetState = useCallback(async (state: {
    date: string; lockingLeft: number; allLockingDone: boolean; hasLockingToday: boolean;
  }) => {
    if (!isNativeIOS) return;
    try {
      await ScreenTime.updateWidgetState(state);
    } catch {
      /* older native build without the method — widget just stays stale */
    }
  }, []);

  const startFocus = useCallback(async (id: string, endsAt: string) => {
    if (!isNativeIOS) return;
    try {
      await ScreenTime.startFocus({ id, endsAt });
    } catch { /* ignore */ }
  }, []);

  const cancelFocus = useCallback(async (id: string) => {
    if (!isNativeIOS) return;
    try {
      await ScreenTime.cancelFocus({ id });
    } catch { /* ignore */ }
  }, []);

  const updateScheduledBlocks = useCallback(async (enabled: boolean, blocks: any[]) => {
    if (!isNativeIOS) return;
    try {
      await ScreenTime.updateScheduledBlocks({ enabled, blocks });
    } catch { /* ignore */ }
  }, []);

  const startEmergencyPass = useCallback(async (durationMinutes: number) => {
    if (!isNativeIOS) return;
    try {
      await ScreenTime.startEmergencyPass({ durationMinutes });
    } catch { /* ignore */ }
  }, []);

  /** Keep the OS shield in step with whether locking tasks are still pending. */
  const sync = useCallback(async (shouldBlock: boolean) => {
    if (!isNativeIOS || !enabled) return;
    if (status.authorization !== 'approved' || status.selectionCount === 0) return;
    try {
      if (shouldBlock && !status.blocking) {
        await ScreenTime.startBlocking();
        await refresh();
      } else if (!shouldBlock && status.blocking) {
        await ScreenTime.stopBlocking();
        await refresh();
      }
    } catch {
      /* ignore transient shield errors */
    }
  }, [enabled, status.authorization, status.selectionCount, status.blocking, refresh]);

  return { 
    status, enabled, setEnabled, busy, requestPermission, chooseApps, sync, 
    updateSchedule, updateWidgetState, refresh, isNativeIOS,
    startFocus, cancelFocus, updateScheduledBlocks, startEmergencyPass
  };
}

export type ScreenTimeController = ReturnType<typeof useScreenTime>;
