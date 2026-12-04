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
 * What to send to the native `setShields`, or null when every store is
 * already as it should be. A shield is only turned on with Screen Time
 * access and (for the main selection) apps to block; turning one off is
 * always allowed, so a leftover shield is lifted even then.
 */
export function planShieldSync(want: ShieldTargets, status: ShieldStatus): ShieldTargets | null {
  const canShield = status.authorization === 'approved';
  const target: ShieldTargets = {
    tasks: want.tasks && canShield && status.selectionCount > 0,
    schedule: want.schedule && canShield && status.selectionCount > 0,
    focus: want.focus && canShield,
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
