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
const extensions = ['ShieldConfig', 'TaskMonitor', 'TaskLockWidget'].map((target) => [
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

  it('ships the four provider keys as literal entries that are empty until a build is made', () => {
    for (const key of ['AptabaseAppKey', 'PostHogKey', 'PostHogHost', 'RevenueCatAPIKey']) {
      expect(app[key], key).toBe('');
    }
  });
});
