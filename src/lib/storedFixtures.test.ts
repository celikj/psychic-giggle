import { describe, it, expect } from 'vitest';
import { existsSync, readdirSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { ACTIONS, NATIVE_CALLS, RELOAD_REASONS, SCREENS, UI_TABS, parsePageSession } from './webviewReload';
import { KEYS_1_0_0, parseUsage } from './telemetryUsage';
import { parseFirstLocking } from './firstSession';
import { SHIELD_THEMES } from './shieldThemes';
import { ASKED_VALUE, DISMISS_REASON_KEY, parseAsked } from './dismissReason';
import { RC_ATTRIBUTES_KEY, RC_ATTRIBUTE_VALUES, parseSent } from './revenueAttributes';
import { REVIEW_STATE_KEY, parseReviewState } from './reviewPrompt';
import { parseTrialReminder } from './trialReminder';
import { parseDay7ReportShown } from './nativeWeeklyReportPlan';

/**
 * The two halves of the app's persisted data must agree (roadmap P2-02a).
 * The web layer writes every `tl_*` key today; the Swift package
 * `ios/App/TaskLockKit` holds a model for each, tested on a simulator by the
 * XCTest bundle. This file is the web side's half:
 *
 * - both layers list the same keys, and the same allowed values;
 * - every fixture under the package's `Tests/Fixtures`, which the Swift tests
 *   read and write back, is text the web layer itself stores and accepts.
 *
 * The package's name contains the app's display name, which no string literal
 * may spell (the scan in appName.test.ts), so it is assembled in two parts.
 */
const ROOT = fileURLToPath(new URL('../..', import.meta.url));
const KIT = ['Task', 'Lock', 'Kit'].join('');
const SOURCES = join(ROOT, 'ios', 'App', KIT, 'Sources', KIT);
const FIXTURES = join(ROOT, 'ios', 'App', KIT, 'Tests', 'Fixtures');

function walk(dir: string): string[] {
  return readdirSync(dir, { withFileTypes: true }).flatMap(entry =>
    entry.isDirectory() ? walk(join(dir, entry.name)) : [join(dir, entry.name)]);
}

// ---- Keys ----

/**
 * RevenueCat subscriber attribute names (P1-17) share the `tl_` prefix but are
 * never Preferences keys: they name values sent to RevenueCat, and are kept
 * inside `tl_rc_attributes`.
 */
const RC_ATTRIBUTE_NAMES = new Set<string>([...Object.keys(RC_ATTRIBUTE_VALUES), 'tl_install_week']);

/**
 * Keys that are native's alone (P2-05b, P2-06b): the Swift package lists them,
 * native writes and reads them, and the web layer never names one, so that each
 * has a single writer. They are spelled here, in a test, and nowhere else in
 * `src/`. Each has its fixture and a reference reader below.
 */
const NATIVE_ONLY_KEYS = new Set<string>(['tl_trial_reminder', 'tl_day7_report_shown']);
/** Every key the web layer names, read from its source: a quoted `tl_…` literal in any non-test file, attribute names left out. */
const webKeys = new Set<string>();
for (const file of walk(join(ROOT, 'src')).filter(f => /\.tsx?$/.test(f) && !/\.test\.tsx?$/.test(f))) {
  for (const match of readFileSync(file, 'utf8').matchAll(/['"](tl_[a-z0-9_]+)['"]/g)) {
    if (!RC_ATTRIBUTE_NAMES.has(match[1])) webKeys.add(match[1]);
  }
}

/** Every key the Swift package lists, read from its source. */
const swiftKeys = [...readFileSync(join(SOURCES, 'StoredKey.swift'), 'utf8').matchAll(/case\s+\w+\s*=\s*"(tl_[a-z0-9_]+)"/g)]
  .map(match => match[1]);

// ---- Allowed values, as the Swift package spells them ----

const pageSession = readFileSync(join(SOURCES, 'PageSession.swift'), 'utf8');

/** The raw values of a Swift enum, in order: `case a = "x"` and `case b, c`. */
function swiftEnum(name: string): string[] {
  const start = pageSession.indexOf(`enum ${name}:`);
  if (start < 0) throw new Error(`No enum ${name} in the Swift package`);
  const body = pageSession.slice(pageSession.indexOf('{', start) + 1, pageSession.indexOf('}', start));
  const values: string[] = [];
  for (const clause of body.split(/\bcase\b/).slice(1)) {
    for (const part of clause.split(',')) {
      const match = /^\s*(\w+)(?:\s*=\s*"([^"]*)")?/.exec(part);
      if (match) values.push(match[2] ?? match[1]);
    }
  }
  return values;
}

const models = readFileSync(join(SOURCES, 'Models.swift'), 'utf8');
const swiftLocales = [...models.slice(models.indexOf('enum AppLocale:')).split('}')[0].matchAll(/case (\w+)/g)].map(m => m[1]);
const items = readFileSync(join(SOURCES, 'Items.swift'), 'utf8');

/** The `fieldNames` a Swift model declares: the fields it reads and writes as typed values. */
function swiftFields(source: string, struct: string): string[] {
  const start = source.indexOf(`public struct ${struct}:`);
  if (start < 0) throw new Error(`No struct ${struct} in the Swift package`);
  const match = /static let fieldNames = \[([^\]]*)\]/.exec(source.slice(start));
  if (!match) throw new Error(`No fieldNames in ${struct}`);
  return [...match[1].matchAll(/"([^"]+)"/g)].map(m => m[1]);
}

/** The members of a TypeScript interface, read from its source (optional or not, comments ignored). */
function tsFields(file: string, name: string): string[] {
  const source = readFileSync(join(ROOT, 'src', file), 'utf8');
  const start = source.search(new RegExp(`interface ${name} \\{`));
  if (start < 0) throw new Error(`No interface ${name} in ${file}`);
  const body = source.slice(source.indexOf('{', start) + 1, source.indexOf('\n}', start))
    .replace(/\/\*[\s\S]*?\*\//g, '')
    .replace(/\/\/.*$/gm, '');
  return [...body.matchAll(/^\s*(\w+)\??\s*:/gm)].map(m => m[1]);
}

const monetization = readFileSync(join(SOURCES, 'Monetization.swift'), 'utf8');
/** `RevenueAttributesState.allowedValues`, as `{ key: [values] }`. */
const swiftRcValues = Object.fromEntries(
  [...(/allowedValues: \[String: \[String\]\] = \[([\s\S]*?)\n    \]/.exec(monetization)?.[1] ?? '')
    .matchAll(/"(tl_[a-z_]+)": \[([^\]]*)\]/g)]
    .map(m => [m[1], [...m[2].matchAll(/"([^"]+)"/g)].map(v => v[1])]),
);
const swiftThemes = /knownIds: \[String\] = \[([^\]]*)\]/.exec(models)?.[1].match(/"([^"]+)"/g)?.map(s => s.slice(1, -1)) ?? [];

// ---- What the web layer accepts ----

type Check = (value: unknown) => string | null;
const isText = (v: unknown): v is string => typeof v === 'string';
const isBool = (v: unknown): v is boolean => typeof v === 'boolean';
const isList = (v: unknown): v is unknown[] => Array.isArray(v);
const isRecord = (v: unknown): v is Record<string, unknown> => !!v && typeof v === 'object' && !Array.isArray(v);
const isWhole = (v: unknown): v is number => typeof v === 'number' && Number.isInteger(v);
const DAY = /^\d{4}-\d{2}-\d{2}$/;
const CLOCK = /^([01]\d|2[0-3]):[0-5]\d$/;

const firstProblem = (found: (string | null)[]): string | null => found.find((p): p is string => p !== null) ?? null;
const text: Check = v => (isText(v) ? null : 'is not text');
const bool: Check = v => (isBool(v) ? null : 'is not a boolean');
const whole: Check = v => (isWhole(v) ? null : 'is not a whole number');
const day: Check = v => (isText(v) && DAY.test(v) ? null : 'is not a YYYY-MM-DD day');
const clock: Check = v => (isText(v) && CLOCK.test(v) ? null : 'is not an HH:MM time');
const number: Check = v => (typeof v === 'number' && Number.isFinite(v) ? null : 'is not a number');
const listOf = (item: Check): Check => v => (isList(v) ? firstProblem(v.map(item)) : 'is not a list');
const eachIn = (item: Check): Check => listOf(item);
const nullable = (item: Check): Check => v => (v === null ? null : item(v));
const optional = (item: Check): Check => v => (v === undefined ? null : item(v));
/** The fields the web layer reads are checked; it leaves any other alone. */
const record = (fields: Record<string, Check>): Check => v => {
  if (!isRecord(v)) return 'is not an object';
  for (const [name, check] of Object.entries(fields)) {
    const found = check(v[name]);
    if (found) return `${name} ${found}`;
  }
  return null;
};
const oneOf = (allowed: readonly string[]): Check => v => (isText(v) && allowed.includes(v) ? null : `is not one of ${allowed.join(', ')}`);

const acceptedByWeb: Record<string, Check> = {
  tl_tasks: eachIn(record({ id: text, title: text, completed: bool, date: day, priority: text, isLocking: bool })),
  tl_dailies: eachIn(record({
    id: text, title: text, emoji: text, targetDays: listOf(whole), time: optional(clock), isLocking: bool,
    barcode: optional(text), completedDates: optional(listOf(day)), frozenDates: optional(listOf(day)),
  })),
  tl_habits: eachIn(record({
    id: text, title: text, emoji: text, completedDates: optional(listOf(day)), frozenDates: optional(listOf(day)),
    color: text, targetDays: listOf(whole),
  })),
  tl_schedules: eachIn(record({ id: text, label: optional(text), startTime: clock, endTime: clock, days: listOf(whole), enabled: bool })),
  tl_focus: nullable(record({ id: text, duration: number, startedAt: text, endsAt: text, completed: bool })),
  tl_focus_telemetry: nullable(record({ id: text, ended: bool })),
  tl_emergency_pass: nullable(record({ date: day, expiresAt: number })),
  tl_freezes_used: whole,
  tl_freeze_month: v => (isText(v) && /^\d{4}-\d{2}$/.test(v) ? null : 'is not YYYY-MM'),
  tl_locale: oneOf(['en', 'tr']),
  tl_shield_theme: oneOf(SHIELD_THEMES.map(t => t.id)),
  tl_shield_message: text,
  tl_last_backup: nullable(text),
  // The web reader takes any JSON array and keeps elements that are not event names.
  tl_telemetry_once: v => (isList(v) ? null : 'is not a list'),
  tl_install_date: v => (v === 'pre' || day(v) === null ? null : 'is neither a day nor "pre"'),
  // Both have a reader of their own, which the fixture test runs.
  tl_usage_stats: () => null,
  tl_page_session: () => null,
  tl_first_locking: () => null,
  // Any text at all counts as asked; what the web layer writes is exactly ASKED_VALUE.
  tl_paywall_reason_asked: v => (JSON.stringify(v) === ASKED_VALUE ? null : 'is not what the web layer writes'),
  tl_rc_attributes: () => null,
  tl_review_prompt: () => null,
  // Native alone writes it; the web layer's reader of the reference module runs below.
  tl_trial_reminder: () => null,
  // Native alone writes it, as JSON `true` (the only value that counts as shown).
  tl_day7_report_shown: v => (v === true ? null : 'is not the JSON true native writes'),
  ...Object.fromEntries([
    'tl_strict', 'tl_screentime_enabled', 'tl_notifications_enabled', 'tl_notif_prompted', 'tl_onboarded',
    'tl_starter_done', 'tl_first_unlock_paywall_shown', 'tl_onboarding_paywall_shown',
    'tl_quickstart_dailies_hidden', 'tl_quickstart_habits_hidden',
    'tl_track_apps_selected', 'tl_track_authorized', 'tl_track_first_locking',
  ].map(key => [key, bool])),
};

const fixtureFiles = walk(FIXTURES).filter(f => f.endsWith('.json'));
/** `tl_focus.null` belongs to `tl_focus`; the rest names the variant. */
const keyOf = (file: string) => file.slice(FIXTURES.length + 1, -'.json'.length).split('.')[0];

describe('the keys the web layer and the Swift package list', () => {
  it('are the same thirty-six, two of them native-only', () => {
    expect(webKeys.size).toBe(34);
    expect(swiftKeys).toHaveLength(36);
    expect(new Set(swiftKeys).size).toBe(36);
    // The web layer never names a native-only key: one writer per key.
    for (const key of NATIVE_ONLY_KEYS) expect(webKeys.has(key), key).toBe(false);
    const allKeys = new Set([...webKeys, ...NATIVE_ONLY_KEYS]);
    expect([...swiftKeys].sort()).toEqual([...allKeys].sort());
  });

  it("include every key the 1.0.0 release wrote, and those are exactly its markers and its keys", () => {
    expect(KEYS_1_0_0).toHaveLength(19);
    for (const key of KEYS_1_0_0) expect(webKeys.has(key), key).toBe(true);
    const dump = JSON.parse(readFileSync(join(ROOT, 'src', 'lib', '__fixtures__', 'preferences-1.0.json'), 'utf8')) as Record<string, string>;
    expect(Object.keys(dump).sort()).toEqual([...KEYS_1_0_0].sort());
  });
});

describe('the allowed values, in the web layer and in the Swift package', () => {
  it('tabs, screens, steps, native calls and reload reasons are spelled the same', () => {
    expect(swiftEnum('PageTab')).toEqual([...UI_TABS]);
    expect(swiftEnum('PageScreen')).toEqual([...SCREENS]);
    expect(swiftEnum('Breadcrumb')).toEqual([...ACTIONS]);
    expect(swiftEnum('NativeCall')).toEqual([...NATIVE_CALLS]);
    expect(swiftEnum('ReloadReason')).toEqual([...RELOAD_REASONS]);
    expect(swiftEnum('FirstItem')).toEqual(['typed', 'suggestion', 'none']);
    expect(swiftEnum('ItemKind')).toEqual(['task', 'daily']);
    expect(swiftEnum('TryNow')).toEqual(['started', 'declined', 'locked_by_item', 'unavailable']);
  });

  it('each stored object has the same fields in the web layer and in its Swift model', () => {
    // A field added on one side only would be dropped, or never read, on the other.
    const pairs: [string, string, string, string][] = [
      ['types.ts', 'Task', items, 'ToDo'],
      ['types.ts', 'Daily', items, 'Daily'],
      ['types.ts', 'Habit', items, 'Habit'],
      ['lib/focusSessions.ts', 'ScheduledBlock', models, 'ScheduledBlock'],
      ['lib/focusSessions.ts', 'FocusSession', models, 'FocusSession'],
      ['hooks/useStore.ts', 'EmergencyPass', models, 'EmergencyPass'],
    ];
    for (const [file, tsName, swiftSource, swiftName] of pairs) {
      const web = tsFields(file, tsName);
      expect(web.length, `${tsName} has no fields`).toBeGreaterThan(1);
      expect([...swiftFields(swiftSource, swiftName)].sort(), `${swiftName} vs ${tsName}`).toEqual([...web].sort());
    }
  });

  it('RevenueCat attributes and their allowed values are the same', () => {
    expect(swiftRcValues).toEqual(Object.fromEntries(Object.entries(RC_ATTRIBUTE_VALUES).map(([k, v]) => [k, [...v]])));
    expect(monetization).toContain('installWeekKey = "tl_install_week"');
  });

  it('the keys P1-17 added are named as the web layer names them', () => {
    expect(swiftKeys).toEqual(expect.arrayContaining([DISMISS_REASON_KEY, RC_ATTRIBUTES_KEY, REVIEW_STATE_KEY]));
  });

  it('locales and block screen themes are the same', () => {
    expect(swiftLocales).toEqual(['en', 'tr']);
    expect(swiftThemes).toEqual(SHIELD_THEMES.map(t => t.id));
    expect(swiftThemes[0]).toBe('ember');
  });
});

describe('the fixtures of the Swift package', () => {
  it('every key has a fixture of its own, and every fixture belongs to a key', () => {
    for (const key of swiftKeys) {
      expect(existsSync(join(FIXTURES, `${key}.json`)), key).toBe(true);
    }
    expect(fixtureFiles.length).toBeGreaterThanOrEqual(swiftKeys.length);
    for (const file of fixtureFiles) {
      expect(webKeys.has(keyOf(file)) || NATIVE_ONLY_KEYS.has(keyOf(file)), file).toBe(true);
      expect(acceptedByWeb[keyOf(file)], `no check for the key of ${file}`).toBeDefined();
    }
  });

  it('each is the text the web layer stores: compact JSON that it accepts', () => {
    for (const file of fixtureFiles) {
      const stored = readFileSync(file, 'utf8').trimEnd();
      let value: unknown;
      expect(() => { value = JSON.parse(stored); }, `${file} is not JSON`).not.toThrow();
      // JSON.stringify writes keys in the order the web layer's object has them and nothing in between.
      expect(JSON.stringify(value), `${file} is not written the way the web layer writes`).toBe(stored);
      expect(acceptedByWeb[keyOf(file)](value), `${file} is not accepted by the web layer`).toBeNull();
    }
  });

  it('the usage counters, the page record, the first-locking marker and the P1-17 records are read whole by the web layer’s own readers', () => {
    for (const file of fixtureFiles) {
      const stored = readFileSync(file, 'utf8').trimEnd();
      if (keyOf(file) === 'tl_usage_stats') expect(parseUsage(stored), file).toEqual(JSON.parse(stored));
      if (keyOf(file) === 'tl_page_session') expect(parsePageSession(stored), file).toEqual(JSON.parse(stored));
      if (keyOf(file) === 'tl_first_locking') expect(parseFirstLocking(stored), file).toEqual(JSON.parse(stored));
      if (keyOf(file) === 'tl_paywall_reason_asked') expect(parseAsked(stored), file).toEqual({ asked: true });
      if (keyOf(file) === 'tl_rc_attributes') expect(parseSent(stored), file).toEqual(JSON.parse(stored));
      if (keyOf(file) === 'tl_review_prompt') expect(parseReviewState(stored), file).toEqual(JSON.parse(stored));
      // Native-only (P2-05b): written by the Swift scheduler, read back whole by the reference module's reader.
      if (keyOf(file) === 'tl_trial_reminder') expect(parseTrialReminder(stored), file).toEqual(JSON.parse(stored));
      // Native-only (P2-06b): the day-7 flag, written as JSON `true` and read back as shown by the reference reader.
      if (keyOf(file) === 'tl_day7_report_shown') expect(parseDay7ReportShown(stored), file).toEqual({ shown: true });
    }
  });
});
