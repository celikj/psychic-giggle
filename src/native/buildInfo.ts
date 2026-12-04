import { registerPlugin, Capacitor } from '@capacitor/core';
import { App as CapApp } from '@capacitor/app';

/**
 * Native impl: plugins/build-info (a local Capacitor plugin package, added to
 * CapApp-SPM and registered by `npx cap sync ios`).
 */
export interface BuildInfoPlugin {
  getInfo(): Promise<{ build: string; osMajor: number; distribution: string }>;
}

const BuildInfo = registerPlugin<BuildInfoPlugin>('BuildInfo');

export type Distribution = 'appstore' | 'testflight' | 'sandbox' | 'web' | 'unknown';

/** Properties every analytics event carries (roadmap P1-11). */
export interface BuildContext {
  /** CFBundleVersion, e.g. "42"; `unknown` when it can't be read. */
  build: string;
  /** iOS major version as a string ("17", "26"), so dashboards group by it; `unknown` off-device. */
  ios_major: string;
  distribution: Distribution;
}

const DISTRIBUTIONS: readonly Distribution[] = ['appstore', 'testflight', 'sandbox'];

/**
 * Turns whatever could be read into the event properties. Never guesses:
 * a missing or malformed value becomes `unknown`. The user agent is
 * deliberately not used for the OS version, because WKWebView reports a
 * frozen 18.x on iOS 26.
 */
export function toBuildContext(
  platform: string,
  native: { build?: unknown; osMajor?: unknown; distribution?: unknown } | null,
  appInfoBuild?: unknown,
): BuildContext {
  if (platform !== 'ios') return { build: 'web', ios_major: 'unknown', distribution: 'web' };
  const build = typeof native?.build === 'string' && native.build !== ''
    ? native.build
    : typeof appInfoBuild === 'string' && appInfoBuild !== '' ? appInfoBuild : 'unknown';
  const major = native?.osMajor;
  const ios_major = typeof major === 'number' && Number.isInteger(major) && major > 0 ? String(major) : 'unknown';
  const d = native?.distribution;
  const distribution = DISTRIBUTIONS.includes(d as Distribution) ? (d as Distribution) : 'unknown';
  return { build: build.slice(0, 20), ios_major, distribution };
}

/**
 * Reads the build context once. If the native plugin is missing (a binary
 * built without `npx cap sync ios`), falls back to the App plugin's build
 * number and reports the rest as `unknown`.
 */
export async function loadBuildContext(): Promise<BuildContext> {
  const platform = Capacitor.getPlatform();
  if (platform !== 'ios') return toBuildContext(platform, null);
  try {
    return toBuildContext(platform, await BuildInfo.getInfo());
  } catch {
    try {
      const info = await CapApp.getInfo();
      return toBuildContext(platform, null, info.build);
    } catch {
      return toBuildContext(platform, null);
    }
  }
}
