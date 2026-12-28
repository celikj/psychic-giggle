import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = fileURLToPath(new URL('..', import.meta.url));

const KIT = ['Task', 'Lock', 'Kit'].join('');

function dictionary(path) {
  const entries = [];
  for (const line of readFileSync(join(ROOT, ...path.split('/')), 'utf8').split('\n')) {
    const match = /^\s*"([^"]+)":\s*"((?:[^"\\]|\\.)*)",?\s*$/.exec(line);
    if (match) entries.push([match[1], match[2].replace(/\\"/g, '"')]);
  }
  return entries;
}

function specifiers(text, english) {
  const order = [...english.matchAll(/\{(\w+)\}/g)].map(m => m[1]);
  return text.replace(/\{(\w+)\}/g, (_, name) => `%${order.indexOf(name) + 1}$@`);
}

const TABLES = [
  ['ios/App/App/PaywallText.swift', 70],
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
