/**
 * The app's user-facing name: the one place the web layer spells it out
 * (roadmap P1-07). The app is being renamed (decision D6), so every name the
 * user can see — UI copy, alerts, purchase messages, index.html, the
 * Capacitor config — reads it from here.
 *
 * The native layer has its own single sources, which must stay equal to this:
 * - `AppBrand.displayName` in ios/App/Shared/TaskLockShared.swift (shield,
 *   widget and any other Swift UI text);
 * - the `APP_DISPLAY_NAME` build setting in ios/App/App.xcodeproj, which every
 *   Info.plist uses for CFBundleDisplayName and permission prompts.
 * appName.test.ts fails if they drift apart, or if any other user-facing
 * string spells the name out.
 *
 * Internal identifiers keep "tasklock" and must NOT follow a rename: bundle
 * IDs, the App Group, storage keys and file names, telemetry event names,
 * RevenueCat IDs, the widget kind, type names.
 */
export const APP_DISPLAY_NAME = 'TaskLock';

/** The paid tier as it is named on the paywall, in Settings and in purchase messages. */
export const PREMIUM_DISPLAY_NAME = `${APP_DISPLAY_NAME} Premium`;
