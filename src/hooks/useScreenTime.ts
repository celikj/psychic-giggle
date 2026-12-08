import { useCallback, useEffect, useRef, useState } from 'react';
import { App as CapApp } from '@capacitor/app';
import ScreenTime, { isNativeIOS, type ScreenTimeStatus } from '../native/screenTime';
import { NativeBlocker } from '../native/blocker';
import { usePersisted } from './usePersisted';
import { telemetry } from '../lib/telemetry';
import { revenueAttributes } from '../lib/revenueAttributes';
import { classifyAuthResult, type AuthResult } from '../lib/screenTimeAuth';
import { firstShieldProps, type ShieldContextName } from '../lib/firstSession';
import { desiredShields, planShieldSync, appliesMainShield, type ShieldInputs } from '../lib/shieldSync';
import { blockerDrivenNatively, forwardBlocker } from '../lib/blockerWriter';

const DEFAULT_STATUS: ScreenTimeStatus = {
  supported: false,
  authorization: 'unavailable',
  selectionCount: 0,
  blocking: false,
  tasksBlocking: false,
  scheduleBlocking: false,
  focusBlocking: false,
};

// See the VITE_SCREENSHOT_MODE comment in native/screenTime.ts — the real
// plugin is unreachable in a browser, so screenshot mode seeds a plausible
// "set up and actively blocking" status instead of the empty default.
const SCREENSHOT_STATUS: ScreenTimeStatus = {
  supported: true,
  authorization: 'approved',
  selectionCount: 7,
  blocking: true,
  tasksBlocking: true,
  scheduleBlocking: false,
  focusBlocking: false,
};

/** `first_shield_applied`, once per install (P1-14 adds `context`, `try_now`, `user_set`). */
async function trackFirstShield(context: ShieldContextName, tryNow: boolean) {
  const sent = await telemetry.trackOnce('first_shield_applied', await firstShieldProps(context, tryNow));
  // RevenueCat milestone (P1-17): which kind of block came first.
  if (sent) void revenueAttributes.setOnce({ tl_first_shield: context });
}

/** Where a Screen Time action was started from — reported as the funnel `source`. */
export type ScreenTimeSource = 'onboarding' | 'blocker' | 'focus' | 'scheduled';

/**
 * Drives the native Screen Time blocker. On non-iOS platforms every action is a
 * no-op so the same UI renders harmlessly in the browser build.
 *
 * On iOS the native coordinator drives every Screen Time effect from P3-04b
 * (step 5) and the native Blocker tab writes the switch: the actions that
 * would drive are kept for the browser build and do nothing on a device,
 * where the hook keeps the status (`refresh`, `requestPermission`) and a
 * `chooseApps` that opens the picker and hands the first selection to the
 * Blocker bridge. The switch is read-only there.
 */
export function useScreenTime() {
  const [status, setStatus] = useState<ScreenTimeStatus>(
    import.meta.env.VITE_SCREENSHOT_MODE === 'true' ? SCREENSHOT_STATUS : DEFAULT_STATUS,
  );
  const statusRef = useRef(status);
  statusRef.current = status;
  // Read-only where native writes it (P3-04b): the native Blocker tab's switch and the Blocker bridge.
  const [enabled, setEnabledPersisted, enabledReady] = usePersisted<boolean>('tl_screentime_enabled', false, { readOnly: blockerDrivenNatively });
  const enabledRef = useRef(enabled);
  enabledRef.current = enabled;
  const [busy, setBusy] = useState(false);

  const refresh = useCallback(async (): Promise<ScreenTimeStatus | null> => {
    if (!isNativeIOS) return null;
    try {
      const next = await ScreenTime.getStatus();
      setStatus(next);
      return next;
    } catch {
      /* plugin unavailable — leave defaults */
      return null;
    }
  }, []);

  /**
   * `source` is set only for a deliberate user toggle or an automatic switch,
   * so the funnel sees why blocking turned on/off.
   */
  const setEnabled = useCallback(async (value: boolean, source?: 'toggle' | 'auto' | ScreenTimeSource) => {
    // On iOS the switch is the native Blocker tab's (P3-04b): the key, its event and the release of the lock are native's.
    if (blockerDrivenNatively) return;
    setEnabledPersisted?.(value);
    if (source) telemetry.track(value ? 'blocking_enabled' : 'blocking_disabled', { source });
    // Turning the feature off should immediately release the task lock and
    // scheduled blocks (a running focus session keeps its own shield).
    if (!value && isNativeIOS) {
      try { await ScreenTime.stopBlocking(); } catch { /* ignore */ }
      await refresh();
    }
  }, [refresh, setEnabledPersisted]);

  useEffect(() => {
    let timer: ReturnType<typeof setTimeout> | undefined;
    refresh().then(s => {
      // AuthorizationCenter can report notDetermined for a moment after
      // launch before it has loaded the real value; read it once more so an
      // already-authorized user isn't shown the "allow access" step.
      if (s?.authorization === 'notDetermined') timer = setTimeout(() => { refresh(); }, 1500);
    });
    return () => clearTimeout(timer);
  }, [refresh]);

  // Re-sync when the app comes back to the foreground (shield state lives in the OS).
  useEffect(() => {
    if (!isNativeIOS) return;
    const handle = CapApp.addListener('resume', () => { refresh(); });
    return () => { handle.then(h => h.remove()); };
  }, [refresh]);

  /** Ask for Screen Time access, and say what happened (for the UI and the funnel). */
  const requestPermission = useCallback(async (source: ScreenTimeSource = 'blocker'): Promise<AuthResult> => {
    if (!isNativeIOS) return { outcome: 'unavailable' };
    setBusy(true);
    telemetry.track('screen_time_auth_requested', { source });
    let resolved: string | undefined;
    let rejected = false;
    let errorCode: string | undefined;
    try {
      resolved = (await ScreenTime.requestAuthorization()).authorization;
    } catch (e) {
      rejected = true;
      const code = (e as { code?: unknown } | null)?.code;
      errorCode = code === undefined || code === null ? undefined : String(code);
    }
    const after = await refresh();
    setBusy(false);

    const result = classifyAuthResult({ resolved, rejected, errorCode, statusAfter: after?.authorization });
    if (result.outcome === 'granted') telemetry.track('screen_time_auth_granted', { source });
    else if (result.outcome === 'denied') telemetry.track('screen_time_auth_denied', { source, code: result.code });
    else telemetry.track('screen_time_auth_failed', { source, code: result.code ?? result.outcome });
    return result;
  }, [refresh]);

  /** Opens Apple's app picker. Resolves with how many apps/categories/sites are selected. */
  const chooseApps = useCallback(async (type: 'tasks' | 'focus' = 'tasks', source: ScreenTimeSource = type === 'focus' ? 'focus' : 'blocker'): Promise<number> => {
    if (!isNativeIOS) return 0;
    const hadSelection = statusRef.current.selectionCount > 0;
    setBusy(true);
    let count = 0;
    try {
      count = (await ScreenTime.selectApps({ type })).count;
      if (count > 0) telemetry.track('screen_time_apps_selected', { source, type, count });
      else telemetry.track('screen_time_apps_picker_dismissed', { source, type });
    } catch {
      /* cancelled */
    } finally {
      await refresh();
      setBusy(false);
    }
    // Choosing apps to block for the first time *is* the decision to block
    // them. Previously the "Lock until tasks done" switch also had to be
    // found and flipped, or nothing was ever blocked — a third setup step
    // most new users never discovered. Only on the first selection, so a
    // deliberate "off" is never overridden later.
    if (type === 'tasks' && count > 0) {
      if (blockerDrivenNatively) {
        // iOS (P3-04b): the Blocker bridge applies the rule from the stored
        // switch, and sends `blocking_enabled` itself.
        forwardBlocker({ kind: 'apps_chosen', count, hadSelection });
      } else if (!hadSelection && !enabledRef.current) {
        await setEnabled(true, 'auto');
      }
    }
    return count;
  }, [refresh, setEnabled]);

  /**
   * Keep the native re-arm schedules in step with which upcoming days (and,
   * for timed locking dailies, which specific times of day) still have
   * incomplete locking items — so apps re-lock even if TaskLock is never
   * opened.
   */
  const updateSchedule = useCallback(async (dates: string[], timedDates: Record<string, string[]>) => {
    if (!isNativeIOS || blockerDrivenNatively) return;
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

  /**
   * Resolves false when nothing could be shielded (e.g. no focus apps chosen
   * yet). `tryNow`: the first run's one-off lock (P1-14), which may use the
   * apps chosen for the task lock when no focus apps were chosen.
   */
  const startFocus = useCallback(async (id: string, endsAt: string, opts: { tryNow?: boolean } = {}): Promise<boolean> => {
    // On iOS the session's start goes through the Blocker bridge (P3-04b): the callers that remain reach it there.
    if (!isNativeIOS || blockerDrivenNatively) return true;
    let ok = true;
    try {
      await ScreenTime.startFocus(opts.tryNow ? { id, endsAt, seedFromMain: true } : { id, endsAt });
    } catch {
      ok = false;
    }
    const after = await refresh();
    // A focus session blocks apps too: the first one counts as the first
    // shield (P1-14 measures it), with its context so it can be told apart.
    if (ok && after?.focusBlocking) void trackFirstShield('focus', !!opts.tryNow);
    return ok;
  }, [refresh]);

  const cancelFocus = useCallback(async (id: string) => {
    if (!isNativeIOS || blockerDrivenNatively) return;
    try {
      await ScreenTime.cancelFocus({ id });
    } catch { /* ignore */ }
    await refresh();
  }, [refresh]);

  const updateScheduledBlocks = useCallback(async (enabled: boolean, blocks: any[]) => {
    if (!isNativeIOS || blockerDrivenNatively) return;
    try {
      await ScreenTime.updateScheduledBlocks({ enabled, blocks });
    } catch { /* ignore */ }
  }, []);

  const startEmergencyPass = useCallback(async (durationMinutes: number) => {
    if (!isNativeIOS || blockerDrivenNatively) return;
    try {
      await ScreenTime.startEmergencyPass({ durationMinutes });
    } catch { /* ignore */ }
  }, []);

  /**
   * Keep the native shield stores in step with the app's state: the task
   * lock, scheduled blocks and focus sessions each have their own store
   * (see src/lib/shieldSync.ts), so one ending can't lift another's shield.
   * Also lifts shields left over from while the app was closed.
   *
   * Waits for the stored switch to load: judged on its default (off), the
   * first sync after launch would lift every shield for a moment.
   *
   * On iOS the native coordinator syncs (P3-04b): the browser build's.
   */
  const sync = useCallback(async (inputs: Omit<ShieldInputs, 'enabled'>) => {
    if (!isNativeIOS || !enabledReady || blockerDrivenNatively) return;
    const plan = planShieldSync(desiredShields({ ...inputs, enabled }), status);
    if (!plan) return;
    try {
      await ScreenTime.setShields(plan);
      if (appliesMainShield(plan, status)) void trackFirstShield(plan.tasks && !status.tasksBlocking ? 'tasks' : 'schedule', false);
    } catch {
      /* ignore transient shield errors */
    }
    await refresh();
  }, [enabled, enabledReady, status, refresh]);

  // The install's first shield, applied by the native coordinator on iOS
  // (P3-04b): it sends `first_shield_applied` itself and keeps the context
  // for this layer, which records the RevenueCat milestone (`tl_rc_attributes`
  // stays its key). Taken once, when the page is ready, after a reload, and
  // when the plugin says there is one; first value wins, so taking again is
  // harmless.
  const takeFirstShield = useCallback(async () => {
    if (!isNativeIOS || !blockerDrivenNatively) return;
    try {
      const { context } = await NativeBlocker.takeFirstShield();
      if (context === 'tasks' || context === 'schedule' || context === 'focus') void revenueAttributes.setOnce({ tl_first_shield: context });
    } catch {
      /* a build without the plugin: nothing is kept */
    }
  }, []);
  useEffect(() => {
    if (!isNativeIOS || !blockerDrivenNatively) return;
    // The listener first, then the take: a shield applied in the gap between
    // the two would otherwise be recovered only at the next launch.
    const listening = NativeBlocker.addListener('firstShield', () => { void takeFirstShield(); });
    void takeFirstShield();
    return () => { void listening.then(h => h.remove()).catch(() => undefined); };
  }, [takeFirstShield]);

  return {
    status, enabled, enabledReady, setEnabled, busy, requestPermission, chooseApps, sync,
    updateSchedule, updateWidgetState, refresh, isNativeIOS,
    startFocus, cancelFocus, updateScheduledBlocks, startEmergencyPass
  };
}

export type ScreenTimeController = ReturnType<typeof useScreenTime>;
