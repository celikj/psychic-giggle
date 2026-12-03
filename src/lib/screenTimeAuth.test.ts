import { describe, it, expect } from 'vitest';
import { classifyAuthResult, authFailureMessage, DENIED_MESSAGE } from './screenTimeAuth';

describe('classifyAuthResult', () => {
  it('is granted when the request resolves approved', () => {
    expect(classifyAuthResult({ resolved: 'approved', statusAfter: 'approved' })).toEqual({ outcome: 'granted' });
  });

  it('trusts an approved status even if the call rejected', () => {
    expect(classifyAuthResult({ rejected: true, errorCode: 'unknown', statusAfter: 'approved' }).outcome).toBe('granted');
  });

  it("reads Don't Allow from the native code", () => {
    const r = classifyAuthResult({ rejected: true, errorCode: 'canceled', statusAfter: 'denied' });
    expect(r).toMatchObject({ outcome: 'denied', code: 'canceled' });
    expect(r.message).toBe(DENIED_MESSAGE);
  });

  it('falls back to the denied status for native builds without codes', () => {
    expect(classifyAuthResult({ rejected: true, errorCode: undefined, statusAfter: 'denied' }))
      .toMatchObject({ outcome: 'denied', code: 'none' });
  });

  it('reports device-level failures as failed, with a specific message', () => {
    const r = classifyAuthResult({ rejected: true, errorCode: 'noPasscode', statusAfter: 'notDetermined' });
    expect(r).toMatchObject({ outcome: 'failed', code: 'noPasscode' });
    expect(r.message).toMatch(/passcode/);

    // A real failure isn't relabelled as a denial just because status is denied.
    expect(classifyAuthResult({ rejected: true, errorCode: 'restricted', statusAfter: 'denied' }).outcome).toBe('failed');
  });

  it('reports a missing plugin as unavailable', () => {
    expect(classifyAuthResult({ rejected: true, statusAfter: 'unavailable' }).outcome).toBe('unavailable');
  });
});

describe('authFailureMessage', () => {
  it('has a generic fallback', () => {
    expect(authFailureMessage(undefined)).toMatch(/try again/);
    expect(authFailureMessage('somethingNew')).toMatch(/try again/);
  });
});
