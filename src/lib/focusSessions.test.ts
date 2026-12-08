import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { computeActiveSchedules, isFocusActive, createFocusSession, type ScheduledBlock } from './focusSessions';

const COORDINATOR_SWIFT = fileURLToPath(new URL('../../ios/App/App/ShieldCoordinator.swift', import.meta.url));

describe('focusSessions', () => {
  describe('isFocusActive', () => {
    it('is true if session ends in the future and is not completed', () => {
      const now = new Date('2026-07-20T10:00:00');
      const session = createFocusSession(25, now);
      expect(isFocusActive(session, now)).toBe(true);
      expect(isFocusActive(session, new Date('2026-07-20T10:24:00'))).toBe(true);
      expect(isFocusActive(session, new Date('2026-07-20T10:26:00'))).toBe(false);
    });
  });

  describe('endsAt, as sent to native startFocus', () => {
    it('is toISOString() output: UTC with milliseconds', () => {
      const s = createFocusSession(25, new Date('2026-12-04T07:35:00+02:00'));
      expect(s.endsAt).toBe('2026-12-04T06:00:00.000Z');
      expect(s.endsAt).toMatch(/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}\.\d{3}Z$/);
    });

    it('is parsed natively with fractional seconds allowed', () => {
      // A default ISO8601DateFormatter returns nil for ".000Z", which left
      // the focus session's native end unscheduled. startFocus must go
      // through dateFromJS, which tries .withFractionalSeconds first. Since
      // P3-04b both are the coordinator's; the plugin only hands it the call.
      const src = readFileSync(COORDINATOR_SWIFT, 'utf8');
      const startFocus = src.slice(src.indexOf('func startFocus(id:'), src.indexOf('static func dateFromJS('));
      expect(startFocus).toContain('Self.dateFromJS(endsAt)');
      expect(startFocus).not.toMatch(/ISO8601DateFormatter\(\)\.date|iso\.date\(/);
      const parser = src.slice(src.indexOf('static func dateFromJS('));
      expect(parser.slice(0, parser.indexOf('\n    }\n'))).toContain('.withFractionalSeconds');
    });
  });

  describe('computeActiveSchedules', () => {
    it('matches schedule within same day', () => {
      const schedule = { id: '1', label: 'Work', startTime: '09:00', endTime: '17:00', days: [1, 2, 3, 4, 5], enabled: true };
      
      // Monday 10:00 (inside)
      const inside = new Date('2026-07-20T10:00:00'); // 2026-07-20 is Monday
      expect(computeActiveSchedules([schedule], inside).length).toBe(1);

      // Monday 08:00 (before)
      const before = new Date('2026-07-20T08:00:00');
      expect(computeActiveSchedules([schedule], before).length).toBe(0);

      // Sunday 10:00 (wrong day)
      const sunday = new Date('2026-07-19T10:00:00');
      expect(computeActiveSchedules([schedule], sunday).length).toBe(0);
    });

    it('matches schedule crossing midnight the way the native schedule runs it', () => {
      // A Monday 10 PM to 6 AM block runs from Monday night into Tuesday
      // morning (the native schedule ends on the next weekday).
      const schedule = { id: '2', label: 'Sleep', startTime: '22:00', endTime: '06:00', days: [1], enabled: true };

      // Monday 11 PM
      const night = new Date('2026-07-20T23:00:00');
      expect(computeActiveSchedules([schedule], night).length).toBe(1);

      // Tuesday 5 AM, still inside Monday's block
      expect(computeActiveSchedules([schedule], new Date('2026-07-21T05:00:00')).length).toBe(1);
      // Tuesday 6 AM, its end
      expect(computeActiveSchedules([schedule], new Date('2026-07-21T06:00:00')).length).toBe(0);

      // Monday 5 AM belongs to a Sunday block, and Sunday isn't selected.
      const morning = new Date('2026-07-20T05:00:00');
      expect(computeActiveSchedules([schedule], morning).length).toBe(0);

      // Monday 12 PM (noon)
      const noon = new Date('2026-07-20T12:00:00');
      expect(computeActiveSchedules([schedule], noon).length).toBe(0);
    });

    it('carries a Saturday-night block into Sunday', () => {
      const schedule = { id: '3', label: 'Weekend', startTime: '23:00', endTime: '07:00', days: [6], enabled: true };
      expect(computeActiveSchedules([schedule], new Date('2026-07-26T02:00:00')).length).toBe(1); // Sunday
      expect(computeActiveSchedules([schedule], new Date('2026-07-25T02:00:00')).length).toBe(0); // Saturday
    });

    it('agrees with the native weekly windows at every minute of a week', () => {
      // How ShieldCoordinator.updateScheduledBlocks registers a block (one
      // window per weekday, ending on the next weekday when end <= start) and
      // how TaskLockShared.weeklyWindowContains checks one, in minutes of the
      // week from Sunday 00:00.
      const WEEK = 7 * 24 * 60;
      const mins = (t: string) => Number(t.slice(0, 2)) * 60 + Number(t.slice(3));
      const nativeActive = (b: ScheduledBlock, minuteOfWeek: number) => b.enabled && b.days.some(day => {
        const start = day * 1440 + mins(b.startTime);
        const endDay = mins(b.endTime) <= mins(b.startTime) ? (day + 1) % 7 : day;
        let end = endDay * 1440 + mins(b.endTime);
        if (end <= start) end += WEEK;
        const n = minuteOfWeek < start ? minuteOfWeek + WEEK : minuteOfWeek;
        return n < end;
      });

      const blocks: ScheduledBlock[] = [
        { id: 'a', label: 'Work', startTime: '09:00', endTime: '17:30', days: [1, 2, 3, 4, 5], enabled: true },
        { id: 'b', label: 'Night', startTime: '22:00', endTime: '06:00', days: [0, 3, 6], enabled: true },
        { id: 'c', label: 'All day', startTime: '08:00', endTime: '08:00', days: [2], enabled: true },
        { id: 'd', label: 'Off', startTime: '00:00', endTime: '23:00', days: [0, 1, 2, 3, 4, 5, 6], enabled: false },
      ];
      const sunday = new Date('2026-07-19T00:00:00'); // a Sunday, local time
      for (let m = 0; m < WEEK; m += 1) {
        const now = new Date(sunday);
        now.setMinutes(m);
        for (const b of blocks) {
          const ts = computeActiveSchedules([b], now).length === 1;
          if (ts !== nativeActive(b, m)) {
            throw new Error(`block ${b.id} disagrees at minute ${m} (${now.toString()}): TS ${ts}`);
          }
        }
      }
    });
  });
});
