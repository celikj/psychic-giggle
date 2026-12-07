/**
 * The platform flag of the Blocker handover (P3-04b, src/lib/blockerWriter.ts):
 * false in the browser build, where the web layer's effects drive; true on
 * iOS, where `ShieldCoordinator` does and those effects return early. The
 * same contract as itemWriter.ts and taskWriter.ts.
 */
import { describe, it, expect, vi, beforeEach } from 'vitest';

const h = vi.hoisted(() => ({ platform: 'web' as string }));

vi.mock('@capacitor/core', () => ({
  Capacitor: {
    getPlatform: () => h.platform,
    isNativePlatform: () => h.platform !== 'web',
  },
  registerPlugin: () => ({}),
}));

import { blockerDrivenNatively } from './blockerWriter';

describe('blockerDrivenNatively', () => {
  beforeEach(() => {
    h.platform = 'web';
  });

  it('is false in the browser build', () => {
    expect(blockerDrivenNatively).toBe(false);
  });

  it('is true on iOS, where the coordinator drives', async () => {
    vi.resetModules();
    h.platform = 'ios';
    const ios = await import('./blockerWriter');
    expect(ios.blockerDrivenNatively).toBe(true);
  });
});
