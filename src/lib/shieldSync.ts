import type { ScreenTimeStatus } from '../native/screenTime';

/**
 * Which native shield stores should be on. Each feature has its own store
 * (ShieldContext in ios/App/Shared/TaskLockShield.swift) and iOS blocks an
 * app while any store shields it, so the three are decided independently:
 * a focus session ending no longer lifts a scheduled block's shield, and
 * finishing the day's tasks no longer lifts a focus session's.
 */
export interface ShieldTargets {
  /** Locking to-dos/dailies pending: the main selection, until they're done. */
  tasks: boolean;
  /** Inside a scheduled block's window: the main selection. */
  schedule: boolean;
  /** A focus session is running: the focus selection. */
  focus: boolean;
}

export interface ShieldInputs {
  /** "Lock until tasks done" is on. It also governs scheduled blocks. */
  enabled: boolean;
  /** Some locking item is still gating apps (`!allLockingDone`). */
  tasksPending: boolean;
  /** A scheduled block is in its window right now. */
  scheduleActive: boolean;
  /** A focus session is running. Focus works with the switch off too. */
  focusActive: boolean;
  /** An emergency pass pauses the task lock and scheduled blocks. */
  emergencyActive: boolean;
}

export function desiredShields(i: ShieldInputs): ShieldTargets {
  return {
    tasks: i.enabled && i.tasksPending && !i.emergencyActive,
    schedule: i.enabled && i.scheduleActive && !i.emergencyActive,
    focus: i.focusActive,
  };
}

type ShieldStatus = Pick<
  ScreenTimeStatus,
  'authorization' | 'selectionCount' | 'tasksBlocking' | 'scheduleBlocking' | 'focusBlocking'
>;

/**
 * What to send to the native `setShields`, or null when nothing should
 * change.
 *
 * Nothing changes unless Screen Time access reads "approved". Right after
 * launch AuthorizationCenter can briefly report "notDetermined" (useScreenTime
 * reads it again after 1.5 s), and lifting shields on that reading unlocked
 * the task lock, a running block and a focus session until a later status
 * arrived; if the user left the app first, they stayed unlocked. "denied" is
 * left alone too: when access is really revoked, iOS voids the tokens the
 * shields were set with (FamilyActivitySelection docs), so they no longer
 * block anything, and doing nothing can never unlock apps by mistake. This is what the sync did before
 * the stores were split.
 *
 * With access, a shield on the main selection is lifted when there are no
 * apps to block (selectionCount 0).
 */
export function planShieldSync(want: ShieldTargets, status: ShieldStatus): ShieldTargets | null {
  if (status.authorization !== 'approved') return null;
  const target: ShieldTargets = {
    tasks: want.tasks && status.selectionCount > 0,
    schedule: want.schedule && status.selectionCount > 0,
    focus: want.focus,
  };
  const unchanged =
    target.tasks === status.tasksBlocking &&
    target.schedule === status.scheduleBlocking &&
    target.focus === status.focusBlocking;
  return unchanged ? null : target;
}

/** True when this plan shields the main selection where it wasn't shielded. */
export function appliesMainShield(plan: ShieldTargets, status: ShieldStatus): boolean {
  return (plan.tasks && !status.tasksBlocking) || (plan.schedule && !status.scheduleBlocking);
}

/**
 * Whether to send the midnight and timed-daily schedules to native now
 * (useScreenTime.updateSchedule). Native unregisters them unless access is
 * approved, so the same rule as planShieldSync applies: a launch-time
 * "notDetermined" reading (or the "unavailable" default before the first
 * status) must not reach it, or the next midnight and timed re-locks stay
 * unscheduled until the app runs again. Only a definite answer goes through:
 * "approved" (arm), or "denied" (nothing to arm; dropping the schedules is
 * right). Switching blocking off always goes through, since that only ever
 * disarms. And nothing goes before the stored items and switch have loaded.
 */
export function shouldSyncNativeSchedules(i: {
  storeReady: boolean;
  enabledReady: boolean;
  enabled: boolean;
  authorization: ScreenTimeStatus['authorization'];
}): boolean {
  if (!i.storeReady || !i.enabledReady) return false;
  if (!i.enabled) return true;
  return i.authorization === 'approved' || i.authorization === 'denied';
}
