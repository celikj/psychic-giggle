import { describe, it, expect } from 'vitest';
import { canOpenWeeklyReport, openWeeklyReport, type WeeklyReportBridge } from './weeklyReportEntry';

/** The shell as the tests make it answer: records the payload, resolves what the test says. */
function bridge(answer: 'dismissed' | 'failed' | 'throws'): WeeklyReportBridge & { asked: unknown[] } {
  const asked: unknown[] = [];
  return {
    asked,
    isNative: () => true,
    present: async payload => {
      asked.push(payload);
      if (answer === 'throws') throw new Error('no bridge');
      return { outcome: answer };
    },
  };
}

describe('the Settings card\'s way to the weekly report (P2-06b, item 5)', () => {
  it('exists on a device and nowhere else: the browser build has no such screen', () => {
    expect(canOpenWeeklyReport(true)).toBe(true);
    expect(canOpenWeeklyReport(false)).toBe(false);
  });

  it('asks the shell for the cover as a report the user opened', async () => {
    const shell = bridge('dismissed');
    expect(await openWeeklyReport(shell)).toEqual({ outcome: 'dismissed' });
    expect(shell.asked).toEqual([{ trigger: 'user' }]);
  });

  it('never asks for the day-7 report, which is the app\'s own', async () => {
    const shell = bridge('dismissed');
    await openWeeklyReport(shell);
    for (const payload of shell.asked) expect(payload).toEqual({ trigger: 'user' });
  });

  it('a cover that never appeared is failed, and so is a bridge that throws', async () => {
    expect(await openWeeklyReport(bridge('failed'))).toEqual({ outcome: 'failed' });
    expect(await openWeeklyReport(bridge('throws'))).toEqual({ outcome: 'failed' });
  });

  it('asks nothing in the browser build', async () => {
    const shell = bridge('dismissed');
    expect(await openWeeklyReport({ ...shell, isNative: () => false })).toEqual({ outcome: 'failed' });
    expect(shell.asked).toEqual([]);
  });
});
