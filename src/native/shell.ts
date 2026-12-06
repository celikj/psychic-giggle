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
 * - `getInfo()` and `navigate({ tab })` (P3-01b): on a device the web view is
 *   one tab of the native shell, which owns the tab on screen. The web layer
 *   asks once at page load, hides its own `BottomNav` and keeps a mirror of
 *   the tab for the content it renders.
 * - The events `navigate` (the tab changed on the native bar) and `paywall`
 *   (a paywall the native Tasks tab asked for opened or ended).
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
 * `paywall`: a paywall the native Tasks tab asked for (the free limit on
 * locking to-dos) is opening, or ended. A close carries the resolution of
 * `present` as it is; `failed` means no cover appeared.
 */
export type ShellPaywallEvent =
  | { phase: 'open'; source: PaywallSource; trigger: PaywallTrigger }
  | ({ phase: 'close' } & PaywallResolution);

export interface ShellApi {
  /**
   * Shows a native screen full screen over the web view and resolves when it is gone.
   * `failed` means the cover never appeared (another one was up): nothing was shown.
   */
  present(options: { screen: 'paywall'; payload: PaywallPayload }): Promise<PaywallResolution>;
  /** The shell's state, asked once per page load. */
  getInfo(): Promise<ShellInfo>;
  /** Switches tabs. The tab already on screen is no change. */
  navigate(options: { tab: ShellTab }): Promise<void>;
  addListener(eventName: 'navigate', listenerFunc: (event: ShellNavigateEvent) => void): Promise<PluginListenerHandle> & PluginListenerHandle;
  addListener(eventName: 'paywall', listenerFunc: (event: ShellPaywallEvent) => void): Promise<PluginListenerHandle> & PluginListenerHandle;
}

export const Shell = registerPlugin<ShellApi>('Shell');
