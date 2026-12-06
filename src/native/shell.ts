import { registerPlugin } from '@capacitor/core';
import type { PaywallResolution } from '../lib/paywallActions';
import type { PaywallSource, PaywallTrigger } from '../lib/paywallTiming';
import type { WithoutLocking } from '../hooks/usePaywall';

/**
 * Native screens the web layer can show (ADR 0001, section 4), reached through
 * `ios/App/App/ShellPlugin.swift`. The first is the paywall (P2-05b): on a
 * device `usePaywall.show` asks for the native cover instead of rendering
 * `PaywallView`, which stays the browser build's paywall.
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

export interface ShellApi {
  /**
   * Shows a native screen full screen over the web view and resolves when it is gone.
   * `failed` means the cover never appeared (another one was up): nothing was shown.
   */
  present(options: { screen: 'paywall'; payload: PaywallPayload }): Promise<PaywallResolution>;
}

export const Shell = registerPlugin<ShellApi>('Shell');
