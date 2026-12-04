import { describe, it, expect, vi } from 'vitest';

vi.mock('@capacitor/app', () => ({ App: { getInfo: async () => ({ build: '7' }) } }));

import { toBuildContext } from './buildInfo';

describe('toBuildContext', () => {
  it('passes through what the native plugin reports', () => {
    expect(toBuildContext('ios', { build: '42', osMajor: 26, distribution: 'testflight' }))
      .toEqual({ build: '42', ios_major: '26', distribution: 'testflight' });
    expect(toBuildContext('ios', { build: '43', osMajor: 17, distribution: 'appstore' }).distribution).toBe('appstore');
    expect(toBuildContext('ios', { build: '43', osMajor: 18, distribution: 'sandbox' }).distribution).toBe('sandbox');
  });

  it('falls back to the App plugin build number and unknown otherwise', () => {
    expect(toBuildContext('ios', null, '41')).toEqual({ build: '41', ios_major: 'unknown', distribution: 'unknown' });
    expect(toBuildContext('ios', null)).toEqual({ build: 'unknown', ios_major: 'unknown', distribution: 'unknown' });
  });

  it('never passes through unexpected values', () => {
    expect(toBuildContext('ios', { build: '', osMajor: 17.4, distribution: 'enterprise' }))
      .toEqual({ build: 'unknown', ios_major: 'unknown', distribution: 'unknown' });
    expect(toBuildContext('ios', { build: 5, osMajor: '17', distribution: null }))
      .toEqual({ build: 'unknown', ios_major: 'unknown', distribution: 'unknown' });
    expect(toBuildContext('ios', { build: 'x'.repeat(100), osMajor: 0 }).build).toHaveLength(20);
  });

  it('labels the web build as such', () => {
    expect(toBuildContext('web', null)).toEqual({ build: 'web', ios_major: 'unknown', distribution: 'web' });
  });
});
