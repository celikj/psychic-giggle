import { registerPlugin, Capacitor, type PluginListenerHandle } from '@capacitor/core';
import { withCallBreadcrumbs } from '../lib/webviewReload';
import { nativeCallStarted, nativeCallEnded } from '../lib/pageSession';
import type { WidgetCompletion } from '../lib/widgetCompletion';

export type AuthorizationState = 'approved' | 'denied' | 'notDetermined' | 'unavailable';

export interface ScreenTimeStatus {
  supported: boolean;
  authorization: AuthorizationState;
  selectionCount: number;
  /** The main selection is shielded (by the task lock or a scheduled block). */
  blocking: boolean;
  /**
   * Each feature has its own native shield store (ShieldContext in
   * ios/App/Shared/TaskLockShield.swift), so ending one can't lift another.
   */
  tasksBlocking: boolean;
  scheduleBlocking: boolean;
  focusBlocking: boolean;
}

export interface ScreenTimePlugin {
  isSupported(): Promise<{ supported: boolean }>;
  getStatus(): Promise<ScreenTimeStatus>;
  requestAuthorization(): Promise<{ authorization: string }>;
  selectApps(options?: { type?: string }): Promise<{ count: number }>;
  /**
   * Set each shield store: `tasks` and `schedule` shield the main selection,
   * `focus` the focus selection (left as it is when omitted). See
   * src/lib/shieldSync.ts.
   *
   * Browser build only (P3-04b, step 5): on iOS the native
   * `ShieldCoordinator` plans the three stores itself, the plugin no longer
   * lists this method, and App.tsx's sync effect returns early there.
   */
  setShields(options: { tasks: boolean; schedule: boolean; focus?: boolean }): Promise<{ blocking: boolean }>;
  /**
   * Lift the task lock and scheduled-block shields ("Lock until tasks done"
   * off).
   *
   * Browser build only (P3-04b, step 5): on iOS the coordinator releases
   * them when the native Blocker tab turns the switch off, and the plugin no
   * longer lists this method.
   */
  stopBlocking(): Promise<{ blocking: boolean }>;
  /**
   * Sync the native re-arm schedules.
   * - `dates`: local YYYY-MM-DD dates that still have an incomplete locking
   *   to-do or all-day locking daily. Re-applies the shield at midnight.
   * - `timedDates`: for timed locking dailies, a map from "HH:MM" to the
   *   dates still pending at that time. Re-applies the shield at that time
   *   of day, one native schedule per distinct time.
   * Both work without the app being opened.
   *
   * Browser build only (P3-04b, step 4): on iOS the native
   * `ShieldCoordinator` computes the pending dates and registers the
   * schedules itself, the plugin no longer lists this method, and App.tsx's
   * effect returns early there.
   */
  updateSchedule(options: {
    dates: string[];
    timedDates: Record<string, string[]>;
    enabled: boolean;
  }): Promise<{ monitoring: boolean }>;
  /**
   * Push today's lock-state snapshot to the App Group for the home screen
   * widget, and ask WidgetKit to redraw.
   *
   * Browser build only (P3-04b, step 3): on iOS the native
   * `ShieldCoordinator` writes the snapshot from the store, the plugin no
   * longer lists this method, and App.tsx's effect returns early there.
   */
  updateWidgetState(options: {
    date: string;
    lockingLeft: number;
    allLockingDone: boolean;
    hasLockingToday: boolean;
  }): Promise<void>;

  /**
   * `seedFromMain` (P1-14, the first run's "try it now" lock): with no focus
   * apps chosen yet, use the main selection as the focus selection.
   *
   * Browser build only (P3-04b, step 5): on iOS the native Blocker screen
   * and the `Blocker` bridge start a session through the coordinator, the
   * plugin no longer lists this method, and the callers that remain on a
   * device go through `src/native/blocker.ts`.
   */
  startFocus(options: { id: string; endsAt: string; seedFromMain?: boolean }): Promise<{ success: boolean }>;
  /**
   * Browser build only (P3-04b, step 5): on iOS a session's end is the
   * coordinator's (the screen's cancel, the bridge's, the clock's runout),
   * and the plugin no longer lists this method.
   */
  cancelFocus(options: { id: string }): Promise<{ success: boolean }>;
  /**
   * Register the scheduled blocks' weekly windows, whatever the switch says
   * (the monitor holds a block back while `tasklock.blockingEnabled` is
   * false).
   *
   * Browser build only (P3-04b, step 4): on iOS the native
   * `ShieldCoordinator` registers the stored blocks itself, the plugin no
   * longer lists this method, and App.tsx's effect returns early there.
   */
  updateScheduledBlocks(options: {
    enabled: boolean;
    blocks: Array<{
      id: string;
      startTime: string;
      endTime: string;
      days: number[];
      enabled: boolean;
    }>;
  }): Promise<{ success: boolean }>;
  /**
   * Natively enforce an emergency pass: after `durationMinutes`, the
   * DeviceActivity monitor re-applies the shield even if the app was killed
   * mid-pass.
   *
   * Browser build only (P3-04b, step 5): on iOS the native Blocker screen's
   * confirm arms it through the coordinator, and the plugin no longer lists
   * this method.
   */
  startEmergencyPass(options: { durationMinutes: number }): Promise<{ success: boolean }>;
  /**
   * Store the block screen's snapshot (src/lib/shieldSnapshot.ts) in the App
   * Group for the ShieldConfig extension. The native side checks that `json`
   * decodes, then stores it as-is; it rejects (and keeps the previous
   * snapshot) otherwise.
   *
   * Browser build only (P3-04b, step 3): on iOS the native
   * `ShieldCoordinator` builds and stores the snapshot (the same rules, in
   * `ShieldSnapshotBuilder`), the plugin no longer lists this method, and
   * `useShieldSnapshotSync` returns early there.
   */
  updateShieldState(options: { json: string }): Promise<void>;
  /**
   * Approximate count of block screens shown (P1-04): per local day, for
   * about the last two weeks, oldest first. `days` merges configuration
   * requests that arrived within a few seconds of each other; `rawDays`
   * counts every request. Approximate in both directions (iOS may also reuse
   * a configuration without asking), so show it as "about N". Call it through
   * readBlockedAttempts() in src/lib/blockedAttempts.ts, which guards the web
   * build and screenshot mode; the sums are there too.
   */
  getBlockedAttempts(): Promise<{ days: BlockedAttemptDay[]; rawDays: BlockedAttemptDay[] }>;
  /**
   * The "mark done" taps queued by the widgets (P1-05), oldest first, and
   * clears the queue, so each tap is handed over once. A `widgetCompletion`
   * listener event (no data) says one arrived while the page was loaded.
   * src/lib/widgetCompletion.ts decides what a tap means.
   */
  takePendingCompletions(): Promise<{ items: WidgetCompletion[] }>;
  /**
   * Hands iOS a request for the App Store review prompt (P1-17). iOS decides
   * whether to show it and never says; `requested` is false only when there
   * was no active window scene to show it in. Call it through
   * requestStoreReview() in src/native/review.ts, which holds the web stub;
   * the rules for when are in src/lib/reviewPrompt.ts.
   */
  requestReview(): Promise<{ requested: boolean }>;
  /**
   * Fired when a widget's "mark done" tap was queued while the page was
   * loaded (the app was alive in the background). No data: the page calls
   * `takePendingCompletions` when it arrives.
   */
  addListener(eventName: 'widgetCompletion', listener: () => void): Promise<PluginListenerHandle>;
}

export interface BlockedAttemptDay {
  /** Local `YYYY-MM-DD`. */
  date: string;
  count: number;
}

/**
 * Web/CI only: an e2e test can set `window.__tlMockScreenTime` to a stand-in
 * plugin before the app loads (Playwright's `addInitScript`), so the native
 * Screen Time paths (permission, picker, shields, focus) run in the browser
 * against a scripted device. Ignored unless the platform is plain web, so it
 * can never replace the real plugin on a device.
 */
const webMock: ScreenTimePlugin | undefined = Capacitor.getPlatform() === 'web' && typeof window !== 'undefined'
  ? (window as { __tlMockScreenTime?: ScreenTimePlugin }).__tlMockScreenTime
  : undefined;

// Native impl lives in ios/App/App/ScreenTimePlugin.swift (Family Controls).
// Calls that change something leave a breadcrumb (P1-13), so a web view
// reload can be traced to the native call that was running when it happened.
const ScreenTime = withCallBreadcrumbs(webMock ?? registerPlugin<ScreenTimePlugin>('ScreenTime'), {
  requestAuthorization: 'screen_time_auth',
  selectApps: 'app_picker',
  setShields: 'set_shields',
  stopBlocking: 'stop_blocking',
  updateSchedule: 'update_schedule',
  updateWidgetState: 'update_widget',
  updateShieldState: 'update_shield_state',
  startFocus: 'focus_start',
  cancelFocus: 'focus_cancel',
  updateScheduledBlocks: 'scheduled_blocks',
  startEmergencyPass: 'emergency_pass',
}, { start: nativeCallStarted, end: nativeCallEnded });

// VITE_SCREENSHOT_MODE forces the native-iOS UI path in a plain browser —
// used only by scripts/capture-screenshots.mjs to render App Store
// screenshots with Playwright, since the real Screen Time plugin only exists
// on-device. Never set for a real TestFlight/App Store build.
export const isNativeIOS = import.meta.env.VITE_SCREENSHOT_MODE === 'true' || Capacitor.getPlatform() === 'ios' || webMock !== undefined;

export default ScreenTime;
