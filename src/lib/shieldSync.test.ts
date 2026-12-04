import { describe, it, expect } from 'vitest';
import { desiredShields, planShieldSync, appliesMainShield, shouldSyncNativeSchedules, type ShieldInputs } from './shieldSync';

const inputs = (over: Partial<ShieldInputs> = {}): ShieldInputs => ({
  enabled: true, tasksPending: false, scheduleActive: false, focusActive: false, emergencyActive: false, ...over,
});

const status = (over: Partial<Parameters<typeof planShieldSync>[1]> = {}) => ({
  authorization: 'approved' as const,
  selectionCount: 3,
  tasksBlocking: false,
  scheduleBlocking: false,
  focusBlocking: false,
  ...over,
});

describe('desiredShields', () => {
  it('decides each store on its own', () => {
    expect(desiredShields(inputs({ tasksPending: true }))).toEqual({ tasks: true, schedule: false, focus: false });
    expect(desiredShields(inputs({ scheduleActive: true }))).toEqual({ tasks: false, schedule: true, focus: false });
    expect(desiredShields(inputs({ focusActive: true }))).toEqual({ tasks: false, schedule: false, focus: true });
    expect(desiredShields(inputs({ tasksPending: true, scheduleActive: true, focusActive: true })))
      .toEqual({ tasks: true, schedule: true, focus: true });
  });

  it('keeps a scheduled block shielded when the tasks are done, and the reverse', () => {
    expect(desiredShields(inputs({ tasksPending: false, scheduleActive: true })).schedule).toBe(true);
    expect(desiredShields(inputs({ tasksPending: true, scheduleActive: false })).tasks).toBe(true);
  });

  it('pauses the task lock and scheduled blocks, not focus, during an emergency pass', () => {
    expect(desiredShields(inputs({ tasksPending: true, scheduleActive: true, focusActive: true, emergencyActive: true })))
      .toEqual({ tasks: false, schedule: false, focus: true });
  });

  it('turns tasks and schedules off with the switch, but not focus', () => {
    expect(desiredShields(inputs({ enabled: false, tasksPending: true, scheduleActive: true, focusActive: true })))
      .toEqual({ tasks: false, schedule: false, focus: true });
  });
});

describe('planShieldSync', () => {
  it('does nothing when every store already matches', () => {
    expect(planShieldSync({ tasks: false, schedule: false, focus: false }, status())).toBeNull();
    expect(planShieldSync({ tasks: true, schedule: true, focus: true },
      status({ tasksBlocking: true, scheduleBlocking: true, focusBlocking: true }))).toBeNull();
  });

  it('ending a focus session lifts only the focus store', () => {
    const plan = planShieldSync({ tasks: false, schedule: true, focus: false },
      status({ scheduleBlocking: true, focusBlocking: true }));
    expect(plan).toEqual({ tasks: false, schedule: true, focus: false });
  });

  it('finishing the tasks inside a scheduled block keeps the block shielded', () => {
    const plan = planShieldSync({ tasks: false, schedule: true, focus: false },
      status({ tasksBlocking: true, scheduleBlocking: true }));
    expect(plan).toEqual({ tasks: false, schedule: true, focus: false });
  });

  it('never turns a shield on without apps to block', () => {
    expect(planShieldSync({ tasks: true, schedule: true, focus: false }, status({ selectionCount: 0 }))).toBeNull();
  });

  it('lifts a main-selection shield when there are no apps to block', () => {
    expect(planShieldSync({ tasks: true, schedule: true, focus: false },
      status({ selectionCount: 0, scheduleBlocking: true })))
      .toEqual({ tasks: false, schedule: false, focus: false });
  });

  it('changes nothing while access briefly reads notDetermined at launch, even with every shield up', () => {
    const allUp = { tasksBlocking: true, scheduleBlocking: true, focusBlocking: true };
    // The stored state may not even want them (e.g. judged before a re-read):
    // still no change, so a cold launch can't unlock anything.
    expect(planShieldSync({ tasks: false, schedule: false, focus: false },
      status({ authorization: 'notDetermined', ...allUp }))).toBeNull();
    expect(planShieldSync({ tasks: true, schedule: true, focus: true },
      status({ authorization: 'notDetermined', ...allUp }))).toBeNull();
    expect(planShieldSync({ tasks: true, schedule: true, focus: true },
      status({ authorization: 'notDetermined' }))).toBeNull();
  });

  it('changes nothing when access is denied or unavailable (iOS drops a revoked app\'s shields itself)', () => {
    for (const authorization of ['denied', 'unavailable'] as const) {
      expect(planShieldSync({ tasks: false, schedule: false, focus: false },
        status({ authorization, tasksBlocking: true, focusBlocking: true }))).toBeNull();
      expect(planShieldSync({ tasks: true, schedule: true, focus: true }, status({ authorization }))).toBeNull();
    }
  });

  it('lifts a focus shield left over after its session ended', () => {
    expect(planShieldSync({ tasks: false, schedule: false, focus: false }, status({ focusBlocking: true })))
      .toEqual({ tasks: false, schedule: false, focus: false });
  });
});

describe('appliesMainShield', () => {
  it('is true only when the task lock or a block newly shields the main selection', () => {
    expect(appliesMainShield({ tasks: true, schedule: false, focus: false }, status())).toBe(true);
    expect(appliesMainShield({ tasks: false, schedule: true, focus: false }, status())).toBe(true);
    expect(appliesMainShield({ tasks: true, schedule: false, focus: false }, status({ tasksBlocking: true }))).toBe(false);
    expect(appliesMainShield({ tasks: false, schedule: false, focus: true }, status())).toBe(false);
  });
});

describe('shouldSyncNativeSchedules', () => {
  const ready = { storeReady: true, enabledReady: true, enabled: true };

  it('waits for the stored items and switch', () => {
    expect(shouldSyncNativeSchedules({ ...ready, storeReady: false, authorization: 'approved' })).toBe(false);
    expect(shouldSyncNativeSchedules({ ...ready, enabledReady: false, authorization: 'approved' })).toBe(false);
    expect(shouldSyncNativeSchedules({ ...ready, enabledReady: false, enabled: false, authorization: 'approved' })).toBe(false);
  });

  it("doesn't let a launch-time notDetermined (or the default before the first status) tear the schedules down", () => {
    expect(shouldSyncNativeSchedules({ ...ready, authorization: 'notDetermined' })).toBe(false);
    expect(shouldSyncNativeSchedules({ ...ready, authorization: 'unavailable' })).toBe(false);
  });

  it('syncs on a definite answer', () => {
    expect(shouldSyncNativeSchedules({ ...ready, authorization: 'approved' })).toBe(true);
    expect(shouldSyncNativeSchedules({ ...ready, authorization: 'denied' })).toBe(true);
  });

  it('always lets switching blocking off through, which only disarms', () => {
    for (const authorization of ['approved', 'denied', 'notDetermined', 'unavailable'] as const) {
      expect(shouldSyncNativeSchedules({ ...ready, enabled: false, authorization })).toBe(true);
    }
  });
});
