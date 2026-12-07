import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { FUNNEL_EVENTS, sanitizeProps, type TelemetryEvent, type TelemetryProps } from './telemetry';
import {
  bucketActiveDays,
  bucketDaysSinceInstall,
  bucketForegroundTime,
  bucketSessionIndex,
  bucketSinceLastOpen,
  bucketSmallCount,
  daysBetween,
  isoWeek,
} from './telemetryBuckets';
import { bucketWeeklyAttempts } from './nativeWeeklyReportPlan';
import { KEYS_1_0_0, installProps, recordOpen, resolveInstallDate, type UsageState } from './telemetryUsage';
import { identityAction, isRevenueCatAnonymousId } from './analyticsIdentity';
import { PERSON_PROPERTY_VALUES, sanitizePersonProperties } from './telemetryPostHog';

/**
 * The web side's half of telemetry parity (roadmap P2-08, ADR 0001 exit
 * criterion 3). The Swift half of telemetry is `ios/App/TaskLockKit`, tested
 * on a simulator by `TelemetryParityTests`. Both layers read the same
 * fixtures under `src/lib/__fixtures__/`:
 *
 * - `telemetry-events.json`: the event names, so a native screen reports what
 *   the React screen it replaces reported;
 * - the buckets, the usage counters, the property sanitizer, PostHog's person
 *   properties and the identity rules, so an event means the same whichever
 *   layer sent it.
 *
 * Each case is what the function here returns; `TelemetryParityTests` holds
 * the Swift port to the same answers. A number that is not finite cannot be
 * in JSON, so those cases stay in each layer's own tests.
 */
const fixture = <T>(name: string): T =>
  JSON.parse(readFileSync(fileURLToPath(new URL(`./__fixtures__/${name}`, import.meta.url)), 'utf8'));

describe('telemetry events', () => {
  /** Every name of `TelemetryEvent`; the record's type makes a missing one a compile error. */
  const EVERY_EVENT: Record<TelemetryEvent, true> = {
    onboarding_started: true,
    onboarding_step_viewed: true,
    onboarding_skipped: true,
    screen_time_auth_requested: true,
    screen_time_auth_granted: true,
    screen_time_auth_denied: true,
    screen_time_auth_failed: true,
    screen_time_apps_selected: true,
    screen_time_apps_picker_dismissed: true,
    blocking_enabled: true,
    blocking_disabled: true,
    onboarding_completed: true,
    starter_setup_completed: true,
    starter_setup_skipped: true,
    first_block_created: true,
    first_shield_applied: true,
    paywall_viewed: true,
    offerings_unavailable: true,
    paywall_dismissed: true,
    purchase_started: true,
    trial_started: true,
    purchase_completed: true,
    purchase_cancelled: true,
    purchase_pending: true,
    purchase_failed: true,
    restore_started: true,
    restore_completed: true,
    restore_failed: true,
    appLaunched: true,
    addTask: true,
    completeTask: true,
    addHabit: true,
    checkoffHabit: true,
    addDaily: true,
    checkoffDaily: true,
    applyFreeze: true,
    shield_customized: true,
    app_open: true,
    app_background: true,
    webview_reloaded: true,
    item_unchecked: true,
    item_edited: true,
    item_deleted: true,
    item_delete_undone: true,
    notification_permission_result: true,
    focus_started: true,
    focus_ended: true,
    scheduled_block_changed: true,
    strict_mode_changed: true,
    emergency_pass_used: true,
    widget_mark_done: true,
    paywall_dismiss_reason: true,
    review_prompt_requested: true,
    weekly_report_viewed: true,
    app_error: true,
  };

  it('are the same names, in the same order, as the fixture the Swift list is held to', () => {
    const groups: Record<string, string[]> = fixture('telemetry-events.json');
    const names = Object.values(groups).flat();
    expect(new Set(names).size).toBe(names.length);
    expect(names).toEqual(Object.keys(EVERY_EVENT));
    expect(groups.funnel).toEqual(FUNNEL_EVENTS);
  });
});

describe('telemetry buckets', () => {
  const functions: Record<string, (...args: never[]) => unknown> = {
    daysBetween,
    isoWeek,
    daysSinceInstall: bucketDaysSinceInstall,
    sessionIndex: bucketSessionIndex,
    activeDays: bucketActiveDays,
    sinceLastOpen: bucketSinceLastOpen,
    foregroundTime: bucketForegroundTime,
    smallCount: bucketSmallCount,
    weeklyAttempts: bucketWeeklyAttempts,
  };
  const cases: Record<string, unknown[][]> = fixture('telemetry-buckets.json');

  it.each(Object.keys(functions))('%s answers as the fixture says', name => {
    expect(cases[name].length).toBeGreaterThan(0);
    for (const row of cases[name]) {
      const expected = row[row.length - 1];
      const actual = (functions[name] as (...args: unknown[]) => unknown)(...row.slice(0, -1));
      expect(actual, `${name}(${row.slice(0, -1).join(', ')})`).toEqual(expected);
    }
  });
});

describe('telemetry usage counters', () => {
  const usage = fixture<{
    resolveInstallDate: { stored: string | null; keys: string[]; today: string; installDate: string; write: boolean }[];
    recordOpen: { prev: UsageState; nowMs: number; today: string; next: UsageState; sessionIndex: number; activeDays: number; sinceLastOpenMs: number | null }[];
    installProps: string[][];
  }>('telemetry-usage.json');

  it('decide the install date as the fixture says', () => {
    for (const c of usage.resolveInstallDate) {
      expect(resolveInstallDate(c.stored, c.keys, c.today), JSON.stringify(c)).toEqual({ installDate: c.installDate, write: c.write });
    }
    // The keys that date an install are the 1.0.0 release's, and nothing newer.
    expect(KEYS_1_0_0.length).toBe(19);
  });

  it('count an open as the fixture says', () => {
    for (const c of usage.recordOpen) {
      expect(recordOpen(c.prev, c.nowMs, c.today), JSON.stringify(c))
        .toEqual({ next: c.next, sessionIndex: c.sessionIndex, activeDays: c.activeDays, sinceLastOpenMs: c.sinceLastOpenMs });
    }
  });

  it('derive the cohort properties as the fixture says', () => {
    for (const [installDate, today, installWeek, daysSinceInstall] of usage.installProps) {
      expect(installProps(installDate, today), `${installDate} on ${today}`).toEqual({ install_week: installWeek, days_since_install: daysSinceInstall });
    }
  });
});

describe('telemetry property sanitizer', () => {
  it('answers as the fixture says', () => {
    const cases = fixture<{ name: string; in: TelemetryProps; out: Record<string, string | number | boolean> }[]>('telemetry-props.json');
    for (const c of cases) {
      expect(sanitizeProps(c.in) ?? {}, c.name).toEqual(c.out);
    }
  });
});

describe("PostHog's person properties", () => {
  const person = fixture<{
    allowedValues: Record<string, string[]>;
    cases: { in: Record<string, unknown>; out: Record<string, string> }[];
  }>('telemetry-person-properties.json');

  it('are the allowed ones, with the allowed values, in the fixture', () => {
    expect(PERSON_PROPERTY_VALUES).toEqual(person.allowedValues);
  });

  it('keep only what is allowed, as the fixture says', () => {
    for (const c of person.cases) {
      expect(sanitizePersonProperties(c.in), JSON.stringify(c.in)).toEqual(c.out);
    }
  });
});

describe('the analytics identity', () => {
  const cases = fixture<{
    revenueCatAnonymousIds: string[];
    otherIds: string[];
    actions: { current: { distinctId: string; identified: boolean }; id: string | null; action: 'none' | 'identify' | 'switch' }[];
  }>('telemetry-identity.json');

  it('accepts only a RevenueCat anonymous app user ID', () => {
    for (const id of cases.revenueCatAnonymousIds) expect(isRevenueCatAnonymousId(id), id).toBe(true);
    for (const id of cases.otherIds) expect(isRevenueCatAnonymousId(id), JSON.stringify(id)).toBe(false);
    expect(isRevenueCatAnonymousId(undefined)).toBe(false);
    expect(isRevenueCatAnonymousId(42)).toBe(false);
  });

  it('acts as the fixture says', () => {
    for (const c of cases.actions) {
      expect(identityAction(c.current, c.id).kind, JSON.stringify(c)).toBe(c.action);
    }
  });
});
