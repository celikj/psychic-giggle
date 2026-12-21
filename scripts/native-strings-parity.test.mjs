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
  // P3-22: the first run's screens are in the kit; the App target hosts them.
  [`ios/App/${KIT}/Sources/${KIT}/OnboardingScreens.swift`, 120],
  ['ios/App/App/TasksScreen.swift', 51],
  ['ios/App/App/ShellView.swift', 8],
  [`ios/App/${KIT}/Sources/${KIT}/DailiesScreen.swift`, 103],
  [`ios/App/${KIT}/Sources/${KIT}/StatsScreens.swift`, 23],
  [`ios/App/${KIT}/Sources/${KIT}/BlockerScreen.swift`, 75],
  [`ios/App/${KIT}/Sources/${KIT}/BarcodeScannerScreen.swift`, 7],
  [`ios/App/${KIT}/Sources/${KIT}/Reminders.swift`, 6],
  [`ios/App/${KIT}/Sources/${KIT}/SettingsScreen.swift`, 73],
  [`ios/App/${KIT}/Sources/${KIT}/DismissReasonScreen.swift`, 7],
  [`ios/App/${KIT}/Sources/${KIT}/CloudSyncSettings.swift`, 10],
  [`ios/App/${KIT}/Sources/${KIT}/ShellTabs.swift`, 5],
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

  it('has the Screen Time messages the kit names by key, with the English the kit gives them', () => {
    // ScreenTimeAuthClassifier pairs each code with a catalog key (failureMessageKey) and with an English text (failureMessage); the onboarding's literals (NativeOnboarding.swift) put those keys in the catalog. A key whose catalog English were not the classifier's would show, on the Blocker tab, another sentence than the rule chose.
    const kit = readFileSync(join(ROOT, ...`ios/App/${KIT}/Sources/${KIT}/ScreenTimeAuthClassifier.swift`.split('/')), 'utf8');
    const catalog = JSON.parse(readFileSync(join(ROOT, 'ios', 'App', 'App', 'Localizable.xcstrings'), 'utf8'));
    const body = (name) => {
      const start = kit.indexOf(`static func ${name}(`);
      expect(start, name).toBeGreaterThan(-1);
      return kit.slice(start, kit.indexOf('\n    }', start));
    };
    /** The function's `case <pattern>: return "<text>"` pairs, its `default` included, by pattern as written. */
    const pairs = (name) => {
      const found = {};
      for (const match of body(name).matchAll(/case ([^:\n]+):\s*return "((?:[^"\\]|\\.)*)"/g)) found[match[1]] = match[2];
      const fallback = /default:\s*return "((?:[^"\\]|\\.)*)"/.exec(body(name));
      if (fallback) found.default = fallback[1];
      return found;
    };
    /** The classifier's English as the catalog spells it: `\(appName)` is these texts' one placeholder, `%1$@`. */
    const english = (text) => text.replace(/\\\(appName\)/g, '%1$@').replace(/\\"/g, '"');
    const held = (key, text) => {
      const locs = catalog.strings[key]?.localizations;
      expect(locs, key).toBeTruthy();
      expect(locs.en.stringUnit.value, key).toBe(text);
      for (const lang of ['tr', 'de', 'es', 'fr']) expect(locs[lang]?.stringUnit?.value, `${key} ${lang}`).toBeTruthy();
    };
    const keys = pairs('failureMessageKey');
    const texts = pairs('failureMessage');
    expect(Object.keys(keys).sort()).toEqual(Object.keys(texts).sort());
    expect(Object.keys(keys).length).toBe(8);
    for (const code of Object.keys(keys)) held(keys[code], english(texts[code]));
    const denied = /static func deniedMessage\(appName: String\) -> String \{\s*"((?:[^"\\]|\\.)*)"/.exec(kit);
    expect(denied, 'deniedMessage').toBeTruthy();
    held(kit.match(/deniedMessageKey = "([^"]+)"/)[1], english(denied[1]));
  });
});
