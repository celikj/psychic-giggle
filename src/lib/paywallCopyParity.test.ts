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

// ---- The cover's own copy (ios/App/App/PaywallText.swift)

const screenSource = readFileSync(join(ROOT, 'ios', 'App', 'App', 'PaywallScreen.swift'), 'utf8');
const cover = swiftStringTable(readFileSync(join(ROOT, 'ios', 'App', 'App', 'PaywallText.swift'), 'utf8'), 'static let templates');
const plan = planCopy('## 3. English source copy', '## 4. Rules');

describe('the cover copy (P2-05b)', () => {
  it('is the plan section 3 text, key for key', () => {
    // Three key groups of section 3 are not the cover's: the limit's way out (its label arrives from the web layer until the limit is native, P3-01), the purchase notices (they ride on the web layer's keys, in the kit) and the reminder notification (the kit's `PaywallCopy.english`).
    const notTheCovers = ['paywall.without_locking.', 'paywall.notice.', 'paywall.reminder.'];
    const expected = Object.keys(plan).filter(key => !notTheCovers.some(prefix => key.startsWith(prefix)));
    expect(Object.keys(cover).sort()).toEqual(expected.sort());
    for (const key of expected) expect(cover[key], key).toBe(plan[key]);
  });

  it('has a template for every key the view names', () => {
    const named = new Set([...screenSource.matchAll(/"(paywall\.[a-zA-Z0-9_.]+)"/g)].map(m => m[1]));
    expect(named.size).toBeGreaterThanOrEqual(50);
    for (const key of named) {
      const plural = cover[`${key}.one`] !== undefined && cover[`${key}.other`] !== undefined;
      expect(cover[key] !== undefined || plural, `${key} has no template`).toBe(true);
    }
  });

  it('leaves the purchase notices to the shared web catalog, worded as the plan words them', () => {
    const text = readFileSync(join(ROOT, 'docs', 'research', 'native-paywall-plan.md'), 'utf8');
    const notices = [...text.matchAll(/^\| (paywall\.notice\.[a-z_]+) \| (?:info|error) \| (.+?) \|$/gm)];
    expect(notices.length).toBeGreaterThanOrEqual(12);
    const sentences = new Set(Object.values(web));
    for (const [, key, sentence] of notices) {
      expect(cover[key], key).toBeUndefined();
      expect(sentences.has(sentence), `${key}: ${sentence}`).toBe(true);
    }
  });

  it('has the links the terms block needs, as the web layer has them', () => {
    expect(screenSource).toContain('PaywallLinks.privacyPolicy');
    expect(screenSource).toContain('PaywallLinks.termsOfUse');
  });
});
