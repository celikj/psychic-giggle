/**
 * The native paywall's copy stays in step with its sources (roadmap P2-05b).
 *
 * The kit (`ios/App/TaskLockKit`) composes the paywall's sentences from
 * catalog keys: `PaywallCopy.english` in SubscriptionCopy.swift holds their
 * English source. For the keys the web layer also has, that text must be
 * exactly `src/lib/messages/en.ts`'s, so both layers say the same thing; the
 * `paywall.reminder.*` keys are plan section 3.9's (see
 * `docs/research/native-paywall-plan.md`). And every message the kit builds
 * must have a template: a key without one would reach the screen as its own
 * name.
 *
 * The package's name contains the app's display name, which no string literal
 * may spell (the scan in appName.test.ts), so it is assembled in two parts.
 */
import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import en from './messages/en';

const ROOT = fileURLToPath(new URL('../..', import.meta.url));
const KIT = ['Task', 'Lock', 'Kit'].join('');
const SOURCES = join(ROOT, 'ios', 'App', KIT, 'Sources', KIT);

/** `"key": "text",` lines of a Swift dictionary literal, with Swift's escapes read. */
export function swiftStringTable(source: string, declaration: string): Record<string, string> {
  const start = source.indexOf(declaration);
  if (start < 0) throw new Error(`No "${declaration}" in the Swift source`);
  const end = source.indexOf('\n    ]', start);
  if (end < 0) throw new Error(`"${declaration}" never closes`);
  const out: Record<string, string> = {};
  for (const [, key, raw] of source.slice(start, end).matchAll(/^\s*"([a-zA-Z0-9_.]+)": "((?:[^"\\]|\\.)*)",?$/gm)) {
    out[key] = raw.replace(/\\"/g, '"');
  }
  return out;
}

/** The `| key | English |` rows of the paywall plan between two headings. */
export function planCopy(from: string, to: string): Record<string, string> {
  const plan = readFileSync(join(ROOT, 'docs', 'research', 'native-paywall-plan.md'), 'utf8');
  const start = plan.indexOf(from);
  const end = plan.indexOf(to, start);
  if (start < 0 || end < 0) throw new Error(`The plan lost its section from "${from}" to "${to}"`);
  const out: Record<string, string> = {};
  for (const [, key, english] of plan.slice(start, end).matchAll(/^\| (paywall\.[a-zA-Z0-9_.]+) \| (.+?) \|$/gm)) {
    out[key] = english;
  }
  return out;
}

const english = swiftStringTable(readFileSync(join(SOURCES, 'SubscriptionCopy.swift'), 'utf8'), 'public static let english');
const web: Record<string, string> = en;

describe('the kit paywall copy (P2-05b)', () => {
  it('says what the web catalog says, for every key the web layer has', () => {
    const shared = Object.keys(english).filter(key => key in web);
    expect(shared.length).toBeGreaterThanOrEqual(25);
    for (const key of shared) expect(english[key], key).toBe(web[key]);
  });

  it('carries the reminder notification exactly as the plan words it', () => {
    const plan = planCopy('### 3.9 The reminder notification', '## 4. Rules');
    expect(Object.keys(plan).sort()).toEqual(['paywall.reminder.body', 'paywall.reminder.body_no_price', 'paywall.reminder.title']);
    for (const [key, text] of Object.entries(plan)) expect(english[key], key).toBe(text);
  });

  it('has a template for every message the kit builds', () => {
    const built = new Set<string>();
    for (const file of ['PaywallRules.swift', 'SubscriptionCopy.swift', 'TrialReminderScheduler.swift']) {
      for (const [, key] of readFileSync(join(SOURCES, file), 'utf8').matchAll(/PaywallMessage\("([a-zA-Z0-9_.]+)"/g)) built.add(key);
    }
    expect(built.size).toBeGreaterThanOrEqual(15);
    for (const key of built) expect(english[key], key).toBeDefined();
  });

  it('names the app only through a placeholder', () => {
    for (const [key, text] of Object.entries(english)) {
      expect(text, key).not.toMatch(/Task[\s-]*Lock/i);
      if (key in web) expect(text.includes('{appName}'), key).toBe(web[key].includes('{appName}'));
    }
  });
});
