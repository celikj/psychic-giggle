import { registerPlugin } from '@capacitor/core';
import type { PluginListenerHandle } from '@capacitor/core';
import type { PaywallResolution } from '../lib/paywallActions';
import type { PaywallSource, PaywallTrigger } from '../lib/paywallTiming';
import type { WithoutLocking } from '../hooks/usePaywall';
import type { UiTab } from '../lib/webviewReload';

/**
 * The native shell around the web layer (ADR 0001, sections 1 and 4), reached
 * through `ios/App/App/ShellPlugin.swift`.
 *
 * - `present('paywall', payload)`: on a device `usePaywall.show` asks for the
 *   native cover (P2-05b) instead of rendering `PaywallView`, which stays the
 *   browser build's paywall.
 * - `present('weeklyReport', { trigger: 'user' })` (P2-06b): the native
 *   weekly report, opened from the Settings "This Week" card
 *   (`src/lib/weeklyReportEntry.ts`). The day-7 report is the app's own and
 *   is presented without the web layer asking.
 * - `getInfo()` and `navigate({ tab })` (P3-01b): on a device the web view is
 *   one tab of the native shell, which owns the tab on screen. The web layer
 *   asks once at page load, hides its own `BottomNav` and keeps a mirror of
 *   the tab for the content it renders.
 * - `setWebFront({ front })` (P3-01b): says whether the web layer has a sheet
 *   up that is not a tab's content, which the native Tasks screen covers.
 * - The events `navigate` (the tab changed on the native bar), `paywall`
 *   (a paywall native code asked for opened or ended: a native tab's limit,
 *   or the weekly report's offer) and `weeklyReport` (the weekly report
 *   cover opened or closed).
 * - The event `relay` and `relayDone({ id, code? })` (P3-02): a native tab
 *   asks for what the web layer still owns (the barcode scanner, turning the
 *   reminders on), and the web layer answers when it is closed. An item's
 *   stats are native from P3-03 on.
 */

/** The request without its function, as the cover needs it (plan section 4.7). The limit's own action stays on the web layer and runs when the resolution arrives. */
export interface PaywallPayload {
  source: PaywallSource;
  trigger: PaywallTrigger;
  /** For `stats`: which kind of item's stats the upsell was on. */
  itemType?: 'daily' | 'habit';
  /** Requests of this source held back by the throttle since its last view. */
  throttled: number;
  /** Paywall views earlier in this session, any source. */
  sessionViews: number;
  /** At a limit: the label of the limit's way out. It may quote the item's title, which stays on the device. */
  withoutLocking?: Pick<WithoutLocking, 'label'>;
}

/**
 * `relay`: a native tab (P3-02) asks the web layer for something it still
 * owns. `scan` is a sheet shown in front of the native tab, answered with
 * `relayDone({ id, code? })`. `reminders` turns the reminders on as the
 * Dailies tab's prompt did (`notif.setEnabled(true, 'prompt')`). The `stats`
 * sheet of P3-02 is native from P3-03 on; a `stats` request from an older
 * native build is answered as closed, as any request this build cannot read.
 */
export type ShellRelayRequest =
  | { id: number; kind: 'scan'; mode: 'register' }
  | { id: number; kind: 'scan'; mode: 'verify'; title: string; expectedCode: string }
  | { id: number; kind: 'reminders' };

/** The shell's tabs: the five of BottomNav.tsx, by name. */
export type ShellTab = UiTab;

/** What the shell is when the web layer asks (P3-01b). */
export interface ShellInfo {
  /** The web view is one tab of the native shell: no `BottomNav` of its own, and the tab on screen is the shell's. False in the browser build, and in a build whose root is still the web view. */
  embedded: boolean;
  /** The tab the shell shows now. After a web view reload it is the one it kept. */
  tab: ShellTab;
}

/** `navigate`: the tab changed on the native bar. */
export interface ShellNavigateEvent {
  tab: ShellTab;
}

/**
 * `paywall`: a paywall native code asked for (the Tasks tab's free limit on
 * locking to-dos, or the weekly report's offer, P2-06b) is opening, or
 * ended. A close carries the resolution of `present` as it is; `failed`
 * means no cover appeared.
 */
export type ShellPaywallEvent =
  | { phase: 'open'; source: PaywallSource; trigger: PaywallTrigger; itemType?: 'daily' | 'habit' }
  | ({ phase: 'close' } & PaywallResolution);

/** What the weekly report cover is asked with: how it was opened. Only `user` comes from here; the day-7 report is presented by the app itself. */
export interface WeeklyReportPayload {
  trigger: 'user';
}

/** How `present('weeklyReport')` ended: `dismissed` when the cover closed, `failed` when it never appeared (another cover was up). */
export type WeeklyReportResolution = { outcome: 'dismissed' | 'failed' };

/**
 * `weeklyReport` (P2-06b): the native weekly report cover is on screen, or
 * is gone. `open` comes once the cover is there, never for one that failed
 * to appear; a close carries how it ended, in the shape of `present`'s
 * resolution. The web layer's review prompt keeps its distance from it, as
 * from a paywall (P1-17).
 */
export type ShellWeeklyReportEvent =
  | { phase: 'open' }
  | ({ phase: 'close' } & WeeklyReportResolution);

export interface ShellApi {
  /**
   * Shows a native screen full screen over the web view and resolves when it is gone.
   * `failed` means the cover never appeared (another one was up): nothing was shown.
   */
  present(options: { screen: 'paywall'; payload: PaywallPayload }): Promise<PaywallResolution>;
  /**
   * Shows the native weekly report (P2-06b), for a user who opened it, and
   * resolves when it is gone. `failed` means the cover never appeared
   * (another one was up): nothing was shown, and no flag was written.
   */
  present(options: { screen: 'weeklyReport'; payload: WeeklyReportPayload }): Promise<WeeklyReportResolution>;
  /** The shell's state, asked once per page load. */
  getInfo(): Promise<ShellInfo>;
  /**
   * Switches tabs. The tab already on screen is no change. The shell does not
   * send a `navigate` event for it: the mirror here made the change itself.
   */
  navigate(options: { tab: ShellTab }): Promise<void>;
  /**
   * Says whether the web layer has a sheet or full-screen flow on screen that
   * is not a tab's content (the React intro, the starter questions, the
   * dismiss-reason question; `webHasSheet` in src/lib/shellMirror.ts). While
   * one is up the shell shows the web view instead of the native Tasks
   * screen, which covers it; the tab does not change. Each page sends its
   * first value once when it starts, so after a web view reload the shell
   * does not keep a sheet the last page had.
   */
  setWebFront(options: { front: boolean }): Promise<void>;
  /** Answers a `relay` request once it is closed: `code` is the barcode read, absent when the scanner was closed without one. */
  relayDone(options: { id: number; code?: string }): Promise<void>;
  /** The page listens for `relay` now: what a native tab asked for while it was loading is sent. */
  relayReady(): Promise<void>;
  addListener(eventName: 'navigate', listenerFunc: (event: ShellNavigateEvent) => void): Promise<PluginListenerHandle> & PluginListenerHandle;
  addListener(eventName: 'paywall', listenerFunc: (event: ShellPaywallEvent) => void): Promise<PluginListenerHandle> & PluginListenerHandle;
  addListener(eventName: 'weeklyReport', listenerFunc: (event: ShellWeeklyReportEvent) => void): Promise<PluginListenerHandle> & PluginListenerHandle;
  addListener(eventName: 'relay', listenerFunc: (event: unknown) => void): Promise<PluginListenerHandle> & PluginListenerHandle;
}

export const Shell = registerPlugin<ShellApi>('Shell');
