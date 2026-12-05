import { registerPlugin } from '@capacitor/core';

/**
 * Native telemetry (roadmap P2-08b): `Telemetry` in `ios/App/TaskLockKit`,
 * reached through `ios/App/App/TelemetryPlugin.swift`. On a device it is the
 * only sender: the web layer hands over the keys and the build context once
 * per page load and forwards what it is asked to track, and native adds the
 * cohort, the plan and the context, keeps the once-set, the install date and
 * the usage counters, and emits the launch events itself. In a browser, and
 * in e2e, nothing here runs.
 *
 * Calls are carried out in the order made (Capacitor's bridge queue is
 * serial) and never reject into the app: every method here is wrapped by
 * `src/lib/telemetryNative.ts` or `src/lib/firstSession.ts`.
 *
 * Native impl: ios/App/App/TelemetryPlugin.swift, over `Telemetry` in the
 * `TaskLockKit` package.
 */
export type NativeTelemetryValue = string | number | boolean;
export type NativeTelemetryProps = Record<string, NativeTelemetryValue>;

/** `build`, `ios_major` and `distribution`, as src/native/buildInfo.ts reads them. */
export interface NativeTelemetryContext {
  build: string;
  ios_major: string;
  distribution: string;
}

/** The keys and flags of this build. Empty keys leave a provider off there, as here. */
export interface NativeTelemetryConfig {
  aptabaseKey: string;
  /** Only a Vite dev build is debug. */
  isDebug: boolean;
  /** `package.json`'s version. */
  appVersion: string;
  postHogKey: string;
  postHogHost: string;
}

export interface NativeTelemetryApi {
  /** Once per page load; the native side starts once per process. `{ enabled }` is false in a build that sends nothing. */
  configure(options: Partial<NativeTelemetryConfig> & { context?: NativeTelemetryContext }): Promise<{ enabled: boolean }>;
  /** `{ event, props }`: the event's own properties, already sanitized. */
  track(options: { event: string; props?: NativeTelemetryProps }): Promise<void>;
  /** `{ event, props }` → `{ sent }`: false when the event had been sent on this install already. */
  trackOnce(options: { event: string; props?: NativeTelemetryProps }): Promise<{ sent: boolean }>;
  setPlan(options: { plan: 'free' | 'trial' | 'premium' | 'unknown' }): Promise<void>;
  /** `{ id }`: RevenueCat's anonymous app user ID. Anything else is ignored there too. */
  identify(options: { id: string }): Promise<void>;
  setPersonProperties(options: { props: Record<string, string>; once: boolean }): Promise<void>;
  /** → `{ week }`: `2026-W49`, `pre` or `unknown`. */
  getInstallWeek(): Promise<{ week: string }>;
  /** `{ userSet }`: records the install's first locking item, once. */
  rememberFirstLocking(options: { userSet: boolean }): Promise<void>;
  /** `{ context, tryNow }` → `{ props }` for `first_shield_applied`. */
  firstShieldProps(options: { context: string; tryNow: boolean }): Promise<{ props: NativeTelemetryProps }>;
}

export const NativeTelemetry = registerPlugin<NativeTelemetryApi>('Telemetry');
