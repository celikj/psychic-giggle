import { describe, it, expect } from 'vitest';
import { readFileSync, readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { parsePropertyList } from './property-list.mjs';
import { swiftImports } from './swift-imports.mjs';
import { ADVERTISING_PURPOSE, TRACKED_TYPES, TRACKING_DOMAINS, withKey, withTracking } from './enable-ad-measurement.mjs';
import { plistWithoutTrackingText, stringsWithoutTrackingText } from './remove-tracking-text.mjs';

const ROOT = fileURLToPath(new URL('..', import.meta.url));
const read = (path) => readFileSync(ROOT + path, 'utf8');

const KIT = 'ios/App/TaskLockKit/Sources/TaskLockKit/AdMeasurement.swift';
const APP = 'ios/App/App/AdAttribution.swift';
const EVENTS = ['install', 'setup_finished', 'trial_started', 'purchase'];
const FIELDS = [
  'api_key', 'analytics_installation_id', 'advertising_id', 'developer_device_id',
  'bundle_id', 'platform', 'os_version', 'sdk_version', 'event', 'tracking_status',
  'product_id', 'price', 'currency', 'quantity',
];
const AD_FRAMEWORKS = ['AdSupport', 'AppTrackingTransparency', 'AdAttributionKit', 'TenjinSDK', 'FBSDKCoreKit', 'FacebookCore', 'TikTokBusinessSDK', 'Singular', 'AppsFlyerLib'];

const swiftFiles = (folder) =>
  readdirSync(ROOT + folder, { recursive: true })
    .filter((name) => name.endsWith('.swift'))
    .map((name) => `${folder}/${name}`);
const shipped = ['App', 'Shared', 'ShieldConfig', 'ShieldActions', 'TaskMonitor', 'TaskLockWidget', 'ScreenTimeReport', 'TaskLockKit/Sources'].flatMap((folder) => swiftFiles(`ios/App/${folder}`));

describe('what ad measurement may send', () => {
  it('is four events and no other', () => {
    const cases = /public enum AdConversion[^{]*\{([\s\S]*?)public enum Coarse/.exec(read(KIT))[1];
    const names = [...cases.matchAll(/case (\w+)(?: = "(\w+)")?/g)].map((m) => m[2] ?? m[1]);
    expect(names).toEqual(EVENTS);
  });

  it('is fourteen fields and no other', () => {
    const list = /allowedFields: Set<String> = \[([^\]]*)\]/.exec(read(KIT))[1];
    expect([...list.matchAll(/"(\w+)"/g)].map((m) => m[1])).toEqual(FIELDS);
    const built = /func fields\([\s\S]*?\n    \}\n/.exec(read(KIT))[0];
    const set = [...built.matchAll(/"(\w+)":|fields\["(\w+)"\]/g)].map((m) => m[1] ?? m[2]);
    expect([...set].sort()).toEqual([...FIELDS].sort());
  });

  it('is written down in docs/ad-measurement.md', () => {
    const doc = read('docs/ad-measurement.md');
    for (const name of [...EVENTS, ...FIELDS]) expect(doc, name).toContain(`\`${name}\``);
  });

  it('is never read from Screen Time, the blocks, the items or the setup answers', () => {
    const banned = /FamilyControls|ManagedSettings|DeviceActivity|FamilyActivity|ShieldSnapshot|TaskLockShared|BlockedAttempts|ScreenTime|\bToDo\b|\bDaily\b|\bHabit\b|\.tasks\b|\.dailies\b|\.schedules\b|OnboardingAnswers/;
    for (const file of [KIT, APP]) expect(banned.exec(read(file))?.[0], file).toBeUndefined();
  });

  it('is told of an event only at its own moment', () => {
    const calls = shipped.flatMap((file) =>
      [...read(file).matchAll(/AdAttribution\.shared\.(reached\(\.\w+(?:, buying: PurchaseService\.adPurchase)?|trialBecamePaid\()/g)].map((m) => `${file.split('/').pop()}: ${m[1]}`),
    );
    expect(calls.sort()).toEqual([
      'NativeOnboarding.swift: reached(.setupFinished',
      'PurchaseService.swift: reached(.purchase, buying: PurchaseService.adPurchase',
      'PurchaseService.swift: reached(.trialStarted, buying: PurchaseService.adPurchase',
      'PurchaseService.swift: trialBecamePaid(',
    ]);
  });

  it('asks for permission from one place, which the setup calls after one question and when it closes', () => {
    const calls = (name) => shipped.flatMap((file) => [...read(file).matchAll(new RegExp(`\\b${name}\\(\\)`, 'g'))].map(() => file.split('/').pop())).sort();
    expect(calls('requestTrackingAuthorization')).toEqual(['AdAttribution.swift']);
    expect(calls('AdAttribution\\.shared\\.askInSetup')).toEqual(['NativeOnboarding.swift']);
    expect(calls('AdAttribution\\.shared\\.setupClosed')).toEqual(['NativeOnboarding.swift']);
    expect(calls('services\\.askToTrack')).toEqual(['OnboardingModel.swift']);
  });
});

describe('where ad measurement lives', () => {
  it('is one file of the App target: no extension and no other file imports an ad framework', () => {
    const importers = shipped.filter((file) => {
      const imports = swiftImports(read(file));
      return AD_FRAMEWORKS.some((name) => imports.has(name));
    });
    expect(importers).toEqual([APP]);
    const users = shipped.filter((file) => /ASIdentifierManager|ATTrackingManager|SKAdNetwork|tenjin\.com/.test(read(file)));
    expect(users.sort()).toEqual([APP, KIT].sort());
  });

  it('brings no ad package: RevenueCat stays the only remote one', () => {
    const project = read('ios/App/App.xcodeproj/project.pbxproj');
    expect([...project.matchAll(/repositoryURL = "([^"]+)"/g)].map((m) => m[1])).toEqual(['https://github.com/RevenueCat/purchases-ios-spm.git']);
  });
});

describe('turning ad measurement on for a build', () => {
  const key = 'ABCDEFGH12345678ABCDEFGH12345678';
  const info = read('ios/App/App/Info.plist');
  const manifest = read('ios/App/App/PrivacyInfo.xcprivacy');

  it('is off in the repository', () => {
    expect(parsePropertyList(info).TenjinSDKKey).toBe('');
    expect(parsePropertyList(manifest).NSPrivacyTracking).toBe(false);
  });

  it('writes the key and nothing else into the Info.plist', () => {
    expect(parsePropertyList(withKey(info, key))).toEqual({ ...parsePropertyList(info), TenjinSDKKey: key });
    expect(() => withKey(info, '')).toThrow();
    expect(() => withKey(info, 'not a key</string>')).toThrow();
    expect(() => withKey(withKey(info, key), key)).toThrow();
  });

  it('declares tracking, its domain and the three data types it is about', () => {
    const before = parsePropertyList(manifest);
    const after = parsePropertyList(withTracking(manifest));
    expect(after).toEqual({
      ...before,
      NSPrivacyTracking: true,
      NSPrivacyTrackingDomains: TRACKING_DOMAINS,
      NSPrivacyCollectedDataTypes: before.NSPrivacyCollectedDataTypes.map((data) =>
        TRACKED_TYPES.includes(data.NSPrivacyCollectedDataType)
          ? {
              ...data,
              NSPrivacyCollectedDataTypeTracking: true,
              NSPrivacyCollectedDataTypePurposes: [...data.NSPrivacyCollectedDataTypePurposes, ADVERTISING_PURPOSE],
            }
          : data,
      ),
    });
    const hosts = [...read(KIT).matchAll(/URL\(string: "([^"]+)"/g)].map((m) => new URL(m[1]).hostname);
    expect(hosts).toEqual([TRACKING_DOMAINS[0], TRACKING_DOMAINS[0]]);
    expect(() => withTracking(withTracking(manifest))).toThrow();
  });

  it('happens in the TestFlight workflow, after the other keys and only when the secret is set', () => {
    const workflow = read('.github/workflows/ios-testflight.yml');
    const step = workflow.indexOf('node scripts/enable-ad-measurement.mjs');
    expect(step).toBeGreaterThan(workflow.indexOf('Set :AptabaseAppKey'));
    expect(step).toBeLessThan(workflow.indexOf('- name: Archive'));
    expect(workflow).toContain('TENJIN_SDK_KEY: ${{ secrets.TENJIN_SDK_KEY }}');
    expect(workflow.slice(step - 200, step)).toContain('if [ -n "$TENJIN_SDK_KEY" ]; then');
  });
});

describe('a build with ad measurement off', () => {
  const KEY = 'NSUserTrackingUsageDescription';

  it('carries no tracking permission text, and loses nothing else', () => {
    const info = read('ios/App/App/Info.plist');
    const { [KEY]: text, ...rest } = parsePropertyList(info);
    expect(text).toBeTruthy();
    expect(parsePropertyList(plistWithoutTrackingText(info))).toEqual(rest);
    expect(() => plistWithoutTrackingText(plistWithoutTrackingText(info))).toThrow();
    for (const locale of ['tr', 'de', 'es', 'fr']) {
      const strings = read(`ios/App/App/${locale}.lproj/InfoPlist.strings`);
      const line = strings.split('\n').find((candidate) => candidate.startsWith(`"${KEY}"`));
      expect(stringsWithoutTrackingText(strings).split('\n'), locale).toEqual(strings.split('\n').filter((candidate) => candidate !== line));
    }
  });

  it('is what the TestFlight workflow makes when the secret is not set', () => {
    const workflow = read('.github/workflows/ios-testflight.yml');
    const [, off] = /if \[ -n "\$TENJIN_SDK_KEY" \]; then\n[\s\S]*?\n\s*else\n([\s\S]*?)\n\s*fi\n/.exec(workflow);
    expect(off).toContain('node scripts/remove-tracking-text.mjs');
  });
});
