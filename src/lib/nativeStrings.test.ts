/**
 * The native strings are in the app's String Catalog in all five languages
 * (roadmap P2-07; the Tasks tab and the shell in P3-01b):
 * `scripts/sync-native-strings.mjs --check` fails when a
 * `String(localized:)` key in a native Swift file has no entry, a
 * translation is missing, the English of a key mapped to a web message is not
 * that message, or the catalog differs from what the script writes.
 */
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, it, expect } from 'vitest';

const root = join(__dirname, '..', '..');

/** Every Swift file the sync script reads, and how many keys it holds at least. */
const SOURCES: [file: string, atLeast: number][] = [
  ['NativeOnboarding.swift', 80],
  ['TasksScreen.swift', 50],
  ['ShellView.swift', 5],
];

describe('the native String Catalog', () => {
  it('is what scripts/sync-native-strings.mjs writes', () => {
    expect(() => execFileSync(process.execPath, [join(root, 'scripts', 'sync-native-strings.mjs'), '--check'], { cwd: root, stdio: 'pipe' })).not.toThrow();
  }, 30000);

  it('has every native key in en, tr, de, es and fr, with the same placeholders', () => {
    const catalog = JSON.parse(readFileSync(join(root, 'ios', 'App', 'App', 'Localizable.xcstrings'), 'utf8'));
    const specs = (text: string) => [...text.matchAll(/%\d+\$(?:lld|@)/g)].map(m => m[0]).sort();
    for (const [file, atLeast] of SOURCES) {
      const swift = readFileSync(join(root, 'ios', 'App', 'App', file), 'utf8');
      const keys = [...swift.matchAll(/String\(localized: "([^"]+)"/g)].map(m => m[1]);
      expect(keys.length, file).toBeGreaterThanOrEqual(atLeast);
      for (const key of keys) {
        const locs = catalog.strings[key]?.localizations;
        expect(locs, key).toBeTruthy();
        const english = specs(locs.en.stringUnit.value);
        for (const lang of ['tr', 'de', 'es', 'fr']) {
          expect(locs[lang]?.stringUnit?.value, `${key} ${lang}`).toBeTruthy();
          expect(specs(locs[lang].stringUnit.value), `${key} ${lang}`).toEqual(english);
        }
      }
    }
  });
});
