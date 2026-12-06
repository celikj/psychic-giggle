import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { classifyAuthResult, authFailureMessage, DENIED_MESSAGE, AUTH_ERROR_CODES } from './screenTimeAuth';
import { APP_DISPLAY_NAME } from './appName';

const PLUGIN_SWIFT = fileURLToPath(new URL('../../ios/App/App/ScreenTimePlugin.swift', import.meta.url));

/** The string literals `authorizationErrorCode` in ScreenTimePlugin.swift returns. */
function swiftAuthErrorCodes(): string[] {
  const src = readFileSync(PLUGIN_SWIFT, 'utf8');
  const start = src.indexOf('static func authorizationErrorCode(');
  expect(start, 'authorizationErrorCode not found in ScreenTimePlugin.swift').toBeGreaterThan(-1);
  // The function ends at the first line that closes it at its own indentation.
  const end = src.indexOf('\n    }\n', start);
  const body = src.slice(start, end);
  return [...body.matchAll(/return "([^"]+)"/g)].map(m => m[1]);
}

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

  it("reports iOS 26.4's .unauthorized as a failure with its own message", () => {
    const r = classifyAuthResult({ rejected: true, errorCode: 'unauthorized', statusAfter: 'notDetermined' });
    expect(r).toMatchObject({ outcome: 'failed', code: 'unauthorized' });
    expect(r.message).toMatch(/hasn't authorized/);
    // Never relabelled as the user saying no, even if the status reads denied.
    expect(classifyAuthResult({ rejected: true, errorCode: 'unauthorized', statusAfter: 'denied' }).outcome).toBe('failed');
  });

  it('reports a missing plugin as unavailable', () => {
    expect(classifyAuthResult({ rejected: true, statusAfter: 'unavailable' }).outcome).toBe('unavailable');
  });
});

describe('AUTH_ERROR_CODES', () => {
  it('matches the codes the native plugin can reject with, so telemetry codes stay comparable', () => {
    const swift = swiftAuthErrorCodes();
    expect(swift).toContain('unauthorized');
    expect(new Set(swift)).toEqual(new Set(AUTH_ERROR_CODES));
    // One code per FamilyControlsError case ("unknown" is also the fallback
    // for non-FamilyControls errors, so it appears twice).
    const known = swift.filter(c => c !== 'unknown');
    expect(known).toHaveLength(new Set(known).size);
  });

  it('gives every code a user-facing outcome and message', () => {
    for (const code of AUTH_ERROR_CODES) {
      const r = classifyAuthResult({ rejected: true, errorCode: code, statusAfter: 'notDetermined' });
      expect(r.code).toBe(code);
      expect(r.message).toBeTruthy();
      expect(r.outcome).toBe(code === 'canceled' ? 'denied' : 'failed');
    }
  });
});

describe('authFailureMessage', () => {
  it('has a generic fallback', () => {
    expect(authFailureMessage(undefined)).toMatch(/try again/);
    expect(authFailureMessage('somethingNew')).toMatch(/try again/);
  });
});

describe('shared fixture (ScreenTimeAuthClassifier.swift is held to the same file)', () => {
  // Regenerate with node scripts/gen-onboarding-fixture.mjs when a rule or a message changes.
  const fixture = JSON.parse(readFileSync(fileURLToPath(new URL('./__fixtures__/screen-time-auth.json', import.meta.url)), 'utf8'));

  it('is current', () => {
    expect(fixture.appName).toBe(APP_DISPLAY_NAME);
    expect(fixture.cases.length).toBeGreaterThan(50);
    for (const c of fixture.cases) {
      const result = c.approved
        ? classifyAuthResult({ resolved: 'approved', statusAfter: c.statusAfter })
        : classifyAuthResult({ rejected: true, errorCode: c.errorCode, statusAfter: c.statusAfter });
      expect(result).toEqual(c.expect);
    }
  });
});
