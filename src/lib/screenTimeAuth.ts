import type { AuthorizationState } from '../native/screenTime';
import { APP_DISPLAY_NAME } from './appName';

/**
 * Turning a Screen Time authorization attempt into something the UI and the
 * funnel can use. Kept pure (no plugin calls) so it's unit-testable.
 *
 * The native plugin rejects with a `code` naming the FamilyControlsError
 * (see ScreenTimePlugin.swift `authorizationErrorCode`): "canceled" when the
 * user tapped Don't Allow, or a reason the device can't grant access at all.
 * Builds that predate the code reject without one, so the authorization
 * status read right afterwards is the fallback signal for a denial.
 */

export type AuthOutcome = 'granted' | 'denied' | 'failed' | 'unavailable';

export interface AuthResult {
  outcome: AuthOutcome;
  /** Native error code, when the request was rejected. */
  code?: string;
  /** What to tell the user; absent on success. */
  message?: string;
}

/**
 * Every `code` the native `authorizationErrorCode` can reject with, one per
 * FamilyControlsError case plus "unknown" (any other error, or a case newer
 * than the app). They are also the `code` values of the
 * screen_time_auth_denied/_failed funnel events, so renaming one splits the
 * dashboard: add codes, don't rename them. screenTimeAuth.test.ts checks this
 * list against the Swift switch.
 */
export const AUTH_ERROR_CODES = [
  'canceled',
  'restricted',
  'unavailable',
  'invalidAccountType',
  'invalidArgument',
  'conflict',
  'network',
  'noPasscode',
  'unauthorized',
  'unknown',
] as const;

export type AuthErrorCode = (typeof AUTH_ERROR_CODES)[number];

export const DENIED_MESSAGE =
  `Screen Time access wasn't allowed, so ${APP_DISPLAY_NAME} can't block apps yet. Tap “Try again” to allow it — if no prompt appears, check Settings › Screen Time.`;

const FAILURE_MESSAGES: Partial<Record<AuthErrorCode, string>> = {
  noPasscode: 'Apple requires a device passcode before granting Screen Time access. Set one in Settings › Face ID & Passcode, then try again.',
  // FamilyControlsError.unauthorized (iOS 26.4+): Screen Time reports the
  // app as not authorized, which a retry or the Screen Time settings fix.
  unauthorized: `Screen Time hasn't authorized ${APP_DISPLAY_NAME} on this device. Tap “Try again”, or check Settings › Screen Time.`,
  restricted: 'Screen Time access is restricted on this device, for example by a parent or a device management profile.',
  conflict: 'Screen Time is already being managed by another app or by Family Sharing on this device.',
  invalidAccountType: "Screen Time access needs you to be signed in to iCloud. Check Settings › [your name], then try again.",
  network: "Couldn't reach Apple to confirm Screen Time access. Check your connection and try again.",
  unavailable: "Screen Time isn't available on this device right now. Please try again later.",
};

export function authFailureMessage(code: string | undefined): string {
  return (code && FAILURE_MESSAGES[code as AuthErrorCode]) || 'Something went wrong while asking for Screen Time access. Please try again.';
}

export function classifyAuthResult(input: {
  /** `authorization` from a resolved requestAuthorization() call. */
  resolved?: string;
  /** `code` from a rejected call (undefined when it resolved). */
  errorCode?: string | null;
  rejected?: boolean;
  /** Authorization status read back after the attempt. */
  statusAfter?: AuthorizationState;
}): AuthResult {
  const { resolved, errorCode, rejected, statusAfter } = input;
  if (!rejected && resolved === 'approved') return { outcome: 'granted' };
  if (statusAfter === 'approved') return { outcome: 'granted' };

  const code = errorCode ?? undefined;
  if (code === 'canceled') return { outcome: 'denied', code, message: DENIED_MESSAGE };
  // Older native builds reject without a code; a status of "denied" right
  // after the prompt means the user said no.
  if ((!code || code === 'unknown') && statusAfter === 'denied') {
    return { outcome: 'denied', code: code ?? 'none', message: DENIED_MESSAGE };
  }
  if (statusAfter === 'unavailable') return { outcome: 'unavailable', code, message: authFailureMessage('unavailable') };
  return { outcome: 'failed', code: code ?? 'unknown', message: authFailureMessage(code) };
}
