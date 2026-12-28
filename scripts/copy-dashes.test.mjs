import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const ROOT = fileURLToPath(new URL('..', import.meta.url));

const CATALOGS = [
  'ios/App/App/Localizable.xcstrings',
  'ios/App/ShieldConfig/Localizable.xcstrings',
  'ios/App/TaskLockWidget/Localizable.xcstrings',
  'ios/App/ScreenTimeReport/Localizable.xcstrings',
];

const ALLOWED = new Set([]);

function values(node, out = []) {
  if (node && typeof node === 'object') {
    if (typeof node.stringUnit?.value === 'string') out.push(node.stringUnit.value);
    for (const child of Object.values(node)) values(child, out);
  }
  return out;
}

function hasDash(text) {
  return text.includes('\u2014') || text.replace(/(?<=\d)\u2013(?=\d)/g, '').includes('\u2013');
}

describe('dashes in the app text', () => {
  it('tells a numeric range from a dash (sanity)', () => {
    expect(hasDash('Done — next')).toBe(true);
    expect(hasDash('Done – next')).toBe(true);
    expect(hasDash('4–7 days')).toBe(false);
    expect(hasDash('Done: next')).toBe(false);
  });

  for (const path of CATALOGS) {
    it(`${path} has no em or en dash outside a numeric range`, () => {
      const catalog = JSON.parse(readFileSync(ROOT + path, 'utf8'));
      const found = [];
      for (const [key, entry] of Object.entries(catalog.strings)) {
        if (ALLOWED.has(`${path}#${key}`)) continue;
        for (const [lang, localization] of Object.entries(entry.localizations ?? {})) {
          for (const text of values(localization)) if (hasDash(text)) found.push(`${key} [${lang}]: ${text}`);
        }
      }
      expect(found).toEqual([]);
    });
  }
});
