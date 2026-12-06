/**
 * The native onboarding's strings are in the app's String Catalog in all five
 * languages (roadmap P2-07): `scripts/sync-native-strings.mjs --check` fails
 * when a `String(localized:)` key in NativeOnboarding.swift has no entry, a
 * translation is missing, or the catalog differs from what the script writes.
 */
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { describe, it, expect } from 'vitest';

const root = join(__dirname, '..', '..');

describe('the native String Catalog', () => {
  it('is what scripts/sync-native-strings.mjs writes', () => {
    expect(() => execFileSync(process.execPath, [join(root, 'scripts', 'sync-native-strings.mjs'), '--check'], { cwd: root, stdio: 'pipe' })).not.toThrow();
  }, 30000);

  it('has every onboarding key in en, tr, de, es and fr, with the same placeholders', () => {
    const swift = readFileSync(join(root, 'ios', 'App', 'App', 'NativeOnboarding.swift'), 'utf8');
    const catalog = JSON.parse(readFileSync(join(root, 'ios', 'App', 'App', 'Localizable.xcstrings'), 'utf8'));
    const keys = [...swift.matchAll(/String\(localized: "([^"]+)"/g)].map(m => m[1]);
    expect(keys.length).toBeGreaterThan(80);
    for (const key of keys) {
      const locs = catalog.strings[key]?.localizations;
      expect(locs, key).toBeTruthy();
      const specs = (text: string) => [...text.matchAll(/%\d+\$(?:lld|@)/g)].map(m => m[0]).sort();
      const english = specs(locs.en.stringUnit.value);
      for (const lang of ['tr', 'de', 'es', 'fr']) {
        expect(locs[lang]?.stringUnit?.value, `${key} ${lang}`).toBeTruthy();
        expect(specs(locs[lang].stringUnit.value), `${key} ${lang}`).toEqual(english);
      }
    }
  });
});
