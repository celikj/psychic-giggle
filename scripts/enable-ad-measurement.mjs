#!/usr/bin/env node
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const ROOT = fileURLToPath(new URL('..', import.meta.url));
const INFO_PLIST = ROOT + 'ios/App/App/Info.plist';
const PRIVACY_MANIFEST = ROOT + 'ios/App/App/PrivacyInfo.xcprivacy';

export const TRACKING_DOMAINS = ['track.tenjin.com'];
export const TRACKED_TYPES = [
  'NSPrivacyCollectedDataTypeDeviceID',
  'NSPrivacyCollectedDataTypeProductInteraction',
  'NSPrivacyCollectedDataTypePurchaseHistory',
];
export const ADVERTISING_PURPOSE = 'NSPrivacyCollectedDataTypePurposeDeveloperAdvertising';

export function isUsableKey(key) {
  return /^[A-Za-z0-9]{16,64}$/.test(key);
}

function replaceOnce(text, pattern, replacement, what) {
  if ([...text.matchAll(new RegExp(pattern, 'g'))].length !== 1) throw new Error(`${what} is not there exactly once`);
  return text.replace(new RegExp(pattern), replacement);
}

export function withKey(infoPlist, key) {
  if (!isUsableKey(key)) throw new Error('the SDK key is not 16 to 64 letters and digits');
  return replaceOnce(infoPlist, '(<key>TenjinSDKKey</key>\\s*)(?:<string></string>|<string/>)', `$1<string>${key}</string>`, 'an empty TenjinSDKKey');
}

export function withTracking(manifest) {
  let next = replaceOnce(manifest, '(<key>NSPrivacyTracking</key>\\s*)<false/>', '$1<true/>', 'NSPrivacyTracking false');
  const domains = TRACKING_DOMAINS.map((domain) => `\t\t<string>${domain}</string>\n`).join('');
  next = replaceOnce(next, '(<key>NSPrivacyTrackingDomains</key>\\s*)<array/>', `$1<array>\n${domains}\t</array>`, 'an empty NSPrivacyTrackingDomains');
  for (const type of TRACKED_TYPES) {
    next = replaceOnce(
      next,
      `(<string>${type}</string>(?:(?!</dict>)[\\s\\S])*?<key>NSPrivacyCollectedDataTypeTracking</key>\\s*)<false/>((?:(?!</dict>)[\\s\\S])*?)(\\n\\t*)</array>`,
      `$1<true/>$2$3\t<string>${ADVERTISING_PURPOSE}</string>$3</array>`,
      type,
    );
  }
  return next;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const infoPlist = withKey(readFileSync(INFO_PLIST, 'utf8'), process.env.TENJIN_SDK_KEY ?? '');
  const manifest = withTracking(readFileSync(PRIVACY_MANIFEST, 'utf8'));
  writeFileSync(INFO_PLIST, infoPlist);
  writeFileSync(PRIVACY_MANIFEST, manifest);
  console.log('Ad install counting is on in this build: the key is set and the privacy manifest declares tracking.');
}
