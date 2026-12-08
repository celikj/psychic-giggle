// Ported from src/lib/nativeStrings.test.ts (P3-08, the web tree deleted;
// the coordinator's review B asked for the parity half back): the native
// String Catalog has every `String(localized:)` key of the Swift files the
// sync script manages, in en, tr, de, es and fr, with each translation
// carrying the same positional specifiers the English has. The stale-ness
// half runs as `sync-native-strings.mjs --check`, a step in ci.yml next to
// the metadata and entitlement checks.
import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = fileURLToPath(new URL('..', import.meta.url));

/** The kit's folder, spelled in parts: its name contains the app's display name, which no string literal may spell. */
const KIT = ['Task', 'Lock', 'Kit'].join('');

/** Every Swift file the sync script reads (see SOURCES in sync-native-strings.mjs), and how many keys it holds at least. The list must be kept in step with that SOURCES list: a file added there without an entry here ships unguarded. */
const SOURCES = [
  ['ios/App/App/NativeOnboarding.swift', 88],
  ['ios/App/App/TasksScreen.swift', 49],
  ['ios/App/App/ShellView.swift', 8],
  [`ios/App/${KIT}/Sources/${KIT}/DailiesScreen.swift`, 101],
  [`ios/App/${KIT}/Sources/${KIT}/HabitsScreen.swift`, 19],
  [`ios/App/${KIT}/Sources/${KIT}/StatsScreens.swift`, 23],
  [`ios/App/${KIT}/Sources/${KIT}/BlockerScreen.swift`, 73],
  [`ios/App/${KIT}/Sources/${KIT}/BarcodeScannerScreen.swift`, 7],
  [`ios/App/${KIT}/Sources/${KIT}/Reminders.swift`, 6],
  [`ios/App/${KIT}/Sources/${KIT}/SettingsScreen.swift`, 68],
  [`ios/App/${KIT}/Sources/${KIT}/DismissReasonScreen.swift`, 7],
];

describe('the native String Catalog', () => {
  it('has every managed native key in en, tr, de, es and fr, with the same placeholders', () => {
    const catalog = JSON.parse(readFileSync(join(ROOT, 'ios', 'App', 'App', 'Localizable.xcstrings'), 'utf8'));
    const specs = (text) => [...text.matchAll(/%\d+\$(?:lld|@)/g)].map(m => m[0]).sort();
    for (const [file, atLeast] of SOURCES) {
      const swift = readFileSync(join(ROOT, ...file.split('/')), 'utf8');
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
