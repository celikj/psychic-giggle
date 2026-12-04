
import { uid } from './id';

export interface FocusSession {
  id: string;
  duration: number;      // minutes
  startedAt: string;     // ISO timestamp
  endsAt: string;        // ISO timestamp
  completed: boolean;
}

export interface ScheduledBlock {
  id: string;
  label: string;         // e.g., "Work hours"
  startTime: string;     // "HH:MM"
  endTime: string;       // "HH:MM"
  days: number[];        // weekday indices 0-6
  enabled: boolean;
}

export function createFocusSession(durationMins: number, now: Date = new Date()): FocusSession {
  const startedAt = now.toISOString();
  const ends = new Date(now.getTime() + durationMins * 60000);
  return {
    id: uid(),
    duration: durationMins,
    startedAt,
    endsAt: ends.toISOString(),
    completed: false,
  };
}

export function isFocusActive(session: FocusSession | null, now: Date = new Date()): boolean {
  if (!session || session.completed) return false;
  return new Date(session.endsAt).getTime() > now.getTime();
}

export function focusTimeRemaining(session: FocusSession | null, now: Date = new Date()): number {
  if (!session || session.completed) return 0;
  const ms = new Date(session.endsAt).getTime() - now.getTime();
  return Math.max(0, Math.ceil(ms / 1000));
}

export function isInScheduledBlock(blocks: ScheduledBlock[], now: Date = new Date()): boolean {
  return computeActiveSchedules(blocks, now).length > 0;
}

/**
 * Scheduled blocks in their window at `now`. Follows the native schedules
 * the blocks are registered as (ScreenTimePlugin.updateScheduledBlocks): a
 * block on day D starts at its start time on D, and when its end time is at
 * or before its start it runs into D + 1. So a Monday 22:00–06:00 block is
 * active Monday night and Tuesday morning, not Monday morning. This used to
 * check only today's weekday, which disagreed with the native schedule after
 * midnight: with the app open at 02:00 on Tuesday it lifted the block's
 * shield, and at 05:00 on Monday it shielded apps the native side would
 * never unlock.
 */
export function computeActiveSchedules(blocks: ScheduledBlock[], now: Date = new Date()): ScheduledBlock[] {
  const today = now.getDay();
  const yesterday = (today + 6) % 7;
  const currentMinutes = now.getHours() * 60 + now.getMinutes();
  const toMinutes = (t: string) => {
    const [h, m] = t.split(':').map(Number);
    return h * 60 + m;
  };

  return blocks.filter(b => {
    if (!b.enabled) return false;
    const startMins = toMinutes(b.startTime);
    const endMins = toMinutes(b.endTime);

    if (endMins > startMins) {
      return b.days.includes(today) && currentMinutes >= startMins && currentMinutes < endMins;
    }
    // Crosses midnight (e.g. 22:00 to 06:00): today's block from its start,
    // or yesterday's block until its end.
    return (b.days.includes(today) && currentMinutes >= startMins)
      || (b.days.includes(yesterday) && currentMinutes < endMins);
  });
}
