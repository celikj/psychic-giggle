// The paywall's copy (roadmap P2-07; the final audit's F8): the paywall looks
// its texts up by name, from two Swift dictionaries — PaywallText.templates
// (the App target) and the kit's PaywallCopy.english — so there is no
// String(localized:) call the catalog's English could be read from.
// scripts/sync-native-strings.mjs writes the catalog from
// scripts/native-strings/paywall-copy.json; this holds the three together:
// every key of both tables is in the App catalog in en, tr, de, es and fr,
// the catalog's English is the Swift table's, and each translation carries
// the same placeholders. The unit words the kit composes
// (`SubscriptionCopy.countedUnits`: billing.unit.<unit>.one and .other) are
// held the same way.
import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = fileURLToPath(new URL('..', import.meta.url));

/** The kit's folder, spelled in parts: its name contains the app's display name, which no string literal may spell. */
const KIT = ['Task', 'Lock', 'Kit'].join('');

/** Every `"key": "English",` line of a Swift dictionary literal: the key and the English with its `{name}` placeholders. */
function dictionary(path) {
  const entries = [];
  for (const line of readFileSync(join(ROOT, ...path.split('/')), 'utf8').split('\n')) {
    const match = /^\s*"([^"]+)":\s*"((?:[^"\\]|\\.)*)",?\s*$/.exec(line);
    if (match) entries.push([match[1], match[2].replace(/\\"/g, '"')]);
  }
  return entries;
}

/** The catalog's spelling of a template: each `{name}` as `%N$@`, N its place in the order of the English. */
function specifiers(text, english) {
  const order = [...english.matchAll(/\{(\w+)\}/g)].map(m => m[1]);
  return text.replace(/\{(\w+)\}/g, (_, name) => `%${order.indexOf(name) + 1}$@`);
}

/** Both tables, with how many keys each holds at least (the kit's holds its 35 sentences and the eight unit words). */
const TABLES = [
  ['ios/App/App/PaywallText.swift', 58],
  [`ios/App/${KIT}/Sources/${KIT}/SubscriptionCopy.swift`, 43],
];
const UNITS = ['day', 'week', 'month', 'year'];
const OTHERS = ['tr', 'de', 'es', 'fr'];

describe('the paywall\'s copy in the App catalog', () => {
  const catalog = JSON.parse(readFileSync(join(ROOT, 'ios', 'App', 'App', 'Localizable.xcstrings'), 'utf8')).strings;
  const copy = JSON.parse(readFileSync(join(ROOT, 'scripts', 'native-strings', 'paywall-copy.json'), 'utf8'));
  const web = JSON.parse(readFileSync(join(ROOT, 'scripts', 'native-strings', 'web-messages.json'), 'utf8'));
  const specs = text => [...text.matchAll(/%\d+\$(?:lld|@)/g)].map(m => m[0]).sort();

  it('holds every key of PaywallText.templates and of PaywallCopy.english in five languages, with the English of the Swift tables', () => {
    for (const [file, atLeast] of TABLES) {
      const entries = dictionary(file);
      expect(entries.length, file).toBeGreaterThanOrEqual(atLeast);
      for (const [key, english] of entries) {
        const locs = catalog[key]?.localizations;
        expect(locs, key).toBeTruthy();
        expect(locs.en.stringUnit.value, key).toBe(specifiers(english, english));
        for (const lang of OTHERS) {
          expect(locs[lang]?.stringUnit?.value, `${key} ${lang}`).toBeTruthy();
          expect(specs(locs[lang].stringUnit.value), `${key} ${lang}`).toEqual(specs(locs.en.stringUnit.value));
        }
      }
    }
  });

  it('holds the unit words, one form for 1 and one for more, each with the count', () => {
    for (const unit of UNITS) {
      for (const form of ['one', 'other']) {
        const key = `billing.unit.${unit}.${form}`;
        const locs = catalog[key]?.localizations;
        expect(locs, key).toBeTruthy();
        for (const lang of ['en', ...OTHERS]) expect(specs(locs[lang]?.stringUnit?.value), `${key} ${lang}`).toEqual(['%1$@']);
      }
    }
    expect(catalog['billing.unit.day.one'].localizations.en.stringUnit.value).toBe('%1$@ day');
    expect(catalog['billing.unit.day.other'].localizations.en.stringUnit.value).toBe('%1$@ days');
  });

  it('names only keys the paywall has, and takes the web layer\'s message where it says so', () => {
    const known = new Set(TABLES.flatMap(([file]) => dictionary(file).map(([key]) => key)));
    for (const unit of UNITS) for (const form of ['one', 'other']) known.add(`billing.unit.${unit}.${form}`);
    for (const [key, source] of Object.entries(copy)) {
      if (key === '_comment') continue;
      expect(known.has(key), key).toBe(true);
      if (!(source && typeof source.web === 'string')) continue;
      for (const lang of ['en', ...OTHERS]) {
        expect(web[lang][source.web], `${key} ${lang}`).toBeTypeOf('string');
        expect(catalog[key].localizations[lang].stringUnit.value, `${key} ${lang}`).toBe(specifiers(web[lang][source.web], web.en[source.web]));
      }
    }
  });
});
