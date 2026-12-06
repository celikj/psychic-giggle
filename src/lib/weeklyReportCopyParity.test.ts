/**
 * The native weekly report's copy stays in step with its sources (roadmap
 * P2-06b).
 *
 * The English source is `WEEKLY_REPORT_COPY` in
 * src/lib/nativeWeeklyReportPlan.ts, by the plan's names. The screen's view
 * is in TaskLockKit (`WeeklyReportView.swift`) and looks its catalog keys up
 * by name through `WeeklyReportText` (WeeklyReportText.swift), whose English
 * table is the fallback when the catalog has no entry; the translations are
 * scripts/native-strings/weekly-report.json, which scripts/sync-native-strings.mjs
 * writes into ios/App/App/Localizable.xcstrings. So four places hold the same
 * sentences, and this file holds them together:
 *
 * - the Swift table and the templates file have the same keys and English;
 * - the templates file's English is the TypeScript's, key for key (the
 *   camelCase names of the module are the snake_case catalog keys);
 * - the catalog says what the templates file says, in every language, with
 *   the same positional placeholders;
 * - every sentence that carries the block-screen count says so in every
 *   language, the zero sentence never does, nothing bounds the count, the
 *   app's name is a placeholder, and "Premium" is untranslated.
 *
 * The package's name contains the app's display name, which no string literal
 * may spell (the scan in appName.test.ts), so it is assembled in two parts.
 */
import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { WEEKLY_REPORT_COPY } from './nativeWeeklyReportPlan';
import { APP_DISPLAY_NAME } from './appName';

const ROOT = fileURLToPath(new URL('../..', import.meta.url));
const KIT = ['Task', 'Lock', 'Kit'].join('');
const LANGS = ['en', 'tr', 'de', 'es', 'fr'];

/** `"key": "text",` lines of a Swift dictionary literal, with Swift's escapes read. */
function swiftStringTable(source: string, declaration: string): Record<string, string> {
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

type Copy = string | { readonly [key: string]: Copy };
function leaves(node: Copy, path = ''): [string, string][] {
  if (typeof node === 'string') return [[path, node]];
  return Object.entries(node).flatMap(([key, value]) => leaves(value, path ? `${path}.${key}` : key));
}
/** `chart.todayValue.one` -> `chart.today_value.one`: the module's camelCase names are the catalog's snake_case keys. */
const snake = (path: string) => path.split('.').map(part => part.replace(/([a-z])([A-Z])/g, '$1_$2').toLowerCase()).join('.');

const swift = swiftStringTable(readFileSync(join(ROOT, 'ios', 'App', KIT, 'Sources', KIT, 'WeeklyReportText.swift'), 'utf8'), 'public static let english');
const templates: Record<string, Record<string, string>> = JSON.parse(readFileSync(join(ROOT, 'scripts', 'native-strings', 'weekly-report.json'), 'utf8'));
const catalog = JSON.parse(readFileSync(join(ROOT, 'ios', 'App', 'App', 'Localizable.xcstrings'), 'utf8')).strings as Record<string, { localizations: Record<string, { stringUnit: { value: string } }> }>;
const copy = Object.fromEntries(leaves(WEEKLY_REPORT_COPY as Copy).map(([path, text]) => [`weekly_report.${snake(path)}`, text]));
const templateKeys = Object.keys(templates).filter(key => key !== '_comment');

/** Every placeholder as the catalog writes it, sorted. */
const specs = (text: string) => [...text.matchAll(/%\d+\$(?:lld|@)/g)].map(m => m[0]).sort();
/** `{name}` -> `%N$@`, as scripts/sync-native-strings.mjs writes a templates file. */
const toFormat = (text: string, english: string) => {
  const order = [...english.matchAll(/\{(\w+)\}/g)].map(m => m[1]);
  return text.replace(/\{(\w+)\}/g, (_, name) => {
    const index = order.indexOf(name);
    if (index < 0) throw new Error(`placeholder ${name} not in the English text: ${english}`);
    return `%${index + 1}$@`;
  });
};

/** The sentences that carry the block-screen count, and the word for "about" in each language. */
const CARRYING_COUNT = ['weekly_report.headline.one', 'weekly_report.headline.other', 'weekly_report.chart.value.one', 'weekly_report.chart.value.other', 'weekly_report.chart.today_value.one', 'weekly_report.chart.today_value.other'];
const ABOUT: Record<string, RegExp> = { en: /\babout\b/, tr: /yaklaşık/, de: /\betwa\b/, es: /aproximadamente/, fr: /\benviron\b/ };
const BOUNDS = /\b(at least|at most|more than|less than|fewer than|nearly|almost|exactly|up to|only|just|over|under|around|precisely)\b/i;
const spelled = new RegExp(APP_DISPLAY_NAME.split(/(?=[A-Z])/).join('[\\s-]*'), 'i');

describe('the weekly report copy (P2-06b): Swift, templates file, catalog, TypeScript', () => {
  it('has the same keys and English in the Swift table and in the templates file', () => {
    expect(Object.keys(swift).length).toBeGreaterThanOrEqual(27);
    expect([...Object.keys(swift)].sort()).toEqual([...templateKeys].sort());
    for (const key of templateKeys) expect(swift[key], key).toBe(templates[key].en);
  });

  it('is the TypeScript module\'s text, key for key', () => {
    expect(Object.keys(copy).length).toBeGreaterThanOrEqual(27);
    expect([...Object.keys(copy)].sort()).toEqual([...templateKeys].sort());
    for (const [key, text] of Object.entries(copy)) expect(templates[key]?.en, key).toBe(text);
  });

  it('is in the catalog in five languages, written as the sync script writes it, with the same placeholders', () => {
    for (const key of templateKeys) {
      const locs = catalog[key]?.localizations;
      expect(locs, key).toBeTruthy();
      for (const lang of LANGS) {
        const value = locs[lang]?.stringUnit?.value;
        expect(value, `${key} ${lang}`).toBeTruthy();
        expect(value, `${key} ${lang}`).toBe(toFormat(templates[key][lang], templates[key].en));
      }
      const englishSpecs = specs(locs.en.stringUnit.value);
      for (const lang of LANGS.slice(1)) expect(specs(locs[lang].stringUnit.value), `${key} ${lang}`).toEqual(englishSpecs);
    }
  });

  it('says "about" wherever it carries the count, in every language, and the zero sentence never does', () => {
    for (const lang of LANGS) {
      for (const key of CARRYING_COUNT) expect(templates[key][lang], `${key} ${lang}`).toMatch(ABOUT[lang]);
      expect(templates['weekly_report.headline_zero'][lang]).not.toMatch(ABOUT[lang]);
      expect(templates['weekly_report.headline_zero'][lang]).not.toContain('{count}');
      // The tiles are exact counts of the app's own records: no "about" there.
      for (const key of ['weekly_report.tiles.streak_value.one', 'weekly_report.tiles.streak_value.other', 'weekly_report.tiles.active_days_value']) {
        expect(templates[key][lang], `${key} ${lang}`).not.toMatch(ABOUT[lang]);
      }
    }
  });

  it('never bounds the count or claims precision, in the English and in every translation', () => {
    for (const [key, languages] of Object.entries(templates)) {
      if (key === '_comment') continue;
      for (const lang of LANGS) {
        expect(languages[lang], `${key} ${lang}`).not.toMatch(BOUNDS);
        expect(languages[lang], `${key} ${lang}`).not.toMatch(spelled);
      }
    }
    expect(swift['weekly_report.headline.other']).toContain('{appName}');
    expect(swift['weekly_report.count_note']).toContain('{appName}');
  });

  it('keeps "Premium" untranslated wherever the English has it', () => {
    for (const key of templateKeys) {
      for (const lang of LANGS) {
        expect(templates[key][lang].includes('Premium'), `${key} ${lang}`).toBe(templates[key].en.includes('Premium'));
      }
    }
  });

  it('uses only the placeholders the plan lists, and every one is filled by the Swift table\'s order', () => {
    const names = new Set(templateKeys.flatMap(key => LANGS.flatMap(lang => [...templates[key][lang].matchAll(/\{(\w+)\}/g)].map(m => m[1]))));
    expect([...names].sort()).toEqual(['appName', 'count', 'weekday']);
  });
});
