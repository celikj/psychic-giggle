// What ios/App/App/Info.plist must keep saying (the final audit's F13 and
// F16). The four provider keys are literal entries that ship as empty strings
// and are filled when a build is made: a build setting would not be read by
// the code, and a placeholder would switch a provider on with nothing behind
// it. Until P3-10 the app was dark-only through `UIUserInterfaceStyle` =
// `Dark`; since P3-10 it has a light theme and an Appearance setting (System,
// Light, Dark; System by default), applied to the window by the app itself,
// so the key must be absent: with it, the system would force dark whatever
// the setting says. The extensions do not set it either.
import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { parsePropertyList } from './property-list.mjs';

const ROOT = fileURLToPath(new URL('..', import.meta.url));
const app = parsePropertyList(readFileSync(ROOT + 'ios/App/App/Info.plist', 'utf8'));
const extensions = ['ShieldConfig', 'TaskMonitor', 'TaskLockWidget', 'ScreenTimeReport'].map((target) => [
  target,
  parsePropertyList(readFileSync(ROOT + `ios/App/${target}/Info.plist`, 'utf8')),
]);

describe('the App Info.plist', () => {
  it('does not force an appearance: the Appearance setting decides (P3-10)', () => {
    expect(app.UIUserInterfaceStyle).toBeUndefined();
  });

  it('leaves the extensions to the system', () => {
    for (const [target, plist] of extensions) {
      expect(plist.UIUserInterfaceStyle, target).toBeUndefined();
    }
  });

  it('names the display name through the one build setting', () => {
    expect(app.CFBundleDisplayName).toBe('$(APP_DISPLAY_NAME)');
  });

  // The permission prompts' texts in every language the app ships (P3-10b).
  // English is the Info.plist's own value, which names the app through
  // $(APP_DISPLAY_NAME); a strings file is not expanded, so the other four
  // leave the name out (the system's prompt names the app in its title) and
  // must never spell it, in either the current or the old name.
  describe('the permission texts', () => {
    const locales = ['tr', 'de', 'es', 'fr'];
    const usageKeys = [app, ...extensions.map(([, plist]) => plist)]
      .flatMap((plist) => Object.keys(plist))
      .filter((key) => /^NS\w+UsageDescription$/.test(key));
    const pbxproj = readFileSync(ROOT + 'ios/App/App.xcodeproj/project.pbxproj', 'utf8');
    const swiftName = /static let displayName = "([^"]+)"/.exec(
      readFileSync(ROOT + 'ios/App/Shared/TaskLockShared.swift', 'utf8'),
    )[1];

    /** `"key" = "value";` pairs of a strings file, comments left out. */
    function strings(locale) {
      const text = readFileSync(ROOT + `ios/App/App/${locale}.lproj/InfoPlist.strings`, 'utf8')
        .replace(/\/\*[\s\S]*?\*\//g, '');
      return Object.fromEntries([...text.matchAll(/^"(\w+)"\s*=\s*"((?:[^"\\]|\\.)*)";\s*$/gm)].map((m) => [m[1], m[2]]));
    }

    it('are the App\'s alone, and the English one names the app through the build setting', () => {
      // The calendar lock (P3-14) reads event times; the barcode check uses the camera.
      expect([...usageKeys].sort()).toEqual(['NSCalendarsFullAccessUsageDescription', 'NSCameraUsageDescription']);
      for (const key of usageKeys) expect(app[key].startsWith('$(APP_DISPLAY_NAME) ')).toBe(true);
    });

    it('exist in tr, de, es and fr, and no more keys than the Info.plist has', () => {
      for (const locale of locales) {
        const table = strings(locale);
        expect(Object.keys(table).sort(), locale).toEqual([...usageKeys].sort());
        for (const key of usageKeys) {
          expect(table[key].trim().length, `${locale} ${key}`).toBeGreaterThan(20);
          expect(table[key], `${locale} ${key}`).not.toBe(app[key]);
        }
      }
    });

    it('never write the name, nor a build setting a strings file would show as is', () => {
      for (const locale of locales) {
        for (const [key, value] of Object.entries(strings(locale))) {
          for (const word of [swiftName, 'TaskLock', '$(']) {
            expect(value.includes(word), `${locale} ${key} has ${word}`).toBe(false);
          }
        }
      }
    });

    it('are in the App target: a variant group in its Resources, every language a known region', () => {
      const group = /(\w{24}) \/\* InfoPlist\.strings \*\/ = \{\s*isa = PBXVariantGroup;\s*children = \(([^)]*)\);/.exec(pbxproj);
      expect(group).not.toBeNull();
      for (const locale of locales) {
        expect(pbxproj).toContain(`name = ${locale}; path = ${locale}.lproj/InfoPlist.strings;`);
        expect(group[2]).toContain(`/* ${locale} */`);
      }
      const buildFile = new RegExp(`(\\w{24}) /\\* InfoPlist\\.strings in Resources \\*/ = \\{isa = PBXBuildFile; fileRef = ${group[1]} `).exec(pbxproj);
      expect(buildFile).not.toBeNull();
      // The App target's Resources phase is the one that carries the launch screen.
      const phase = /\/\* Resources \*\/ = \{\s*isa = PBXResourcesBuildPhase;[^}]*?LaunchScreen\.storyboard in Resources[^}]*\}/.exec(pbxproj);
      expect(phase?.[0]).toContain(`${buildFile[1]} /* InfoPlist.strings in Resources */`);
      const regions = /knownRegions = \(([^)]*)\);/.exec(pbxproj)[1];
      for (const locale of locales) expect(regions).toMatch(new RegExp(`\\b${locale}\\b`));
    });
  });

  it('ships the four provider keys as literal entries that are empty until a build is made', () => {
    for (const key of ['AptabaseAppKey', 'PostHogKey', 'PostHogHost', 'RevenueCatAPIKey']) {
      expect(app[key], key).toBe('');
    }
  });
});
