import { registerPlugin, type PluginListenerHandle } from '@capacitor/core';
import type { PurchasesPackage } from '@revenuecat/purchases-capacitor';
import type { IntroEligibilityMap } from '../lib/introEligibility';
import type { PurchaseOutcome, RestoreOutcome } from '../lib/purchases';

/**
 * The native store of the paywall (roadmap P2-05b), reached through
 * `ios/App/App/MonetizationPlugin.swift` over `PurchaseService`. From P2-05b on
 * the web layer never calls RevenueCat on a device: it hands the key over once
 * per page load (`configure`), reads the state (`getState`), follows its
 * changes (`monetizationChanged`) and writes RevenueCat's subscriber
 * attributes through `setAttributes`. The paywall itself is a native cover
 * (`src/native/shell.ts`). In a browser this plugin does not exist and the
 * web layer runs as before.
 *
 * The contract is docs/research/native-paywall-plan.md, section 7.3.
 */

/** What `getState()` and `monetizationChanged` carry: the web layer's monetization state without its functions. */
export interface NativeMonetizationState {
  /** A usable RevenueCat key was configured. False leaves purchases off and the app on the free tier. */
  configured: boolean;
  /** RevenueCat has answered since the configure. */
  answered: boolean;
  isPremium: boolean;
  tier: 'free' | 'premium';
  plan: 'free' | 'trial' | 'premium';
  /** In the shape the web layer reads, which is the Capacitor plugin's `PurchasesPackage`. */
  packages: PurchasesPackage[];
  offeringsFailed: boolean;
  offeringsLoading: boolean;
  /** Per store product identifier: `eligible`, `ineligible` or `unknown`. A product missing here is not checked yet. */
  introEligibility: IntroEligibilityMap;
  /** The store's own sentence for the last failed plan; absent when there is none. */
  offeringsError?: string;
}

/** A purchase or a restore as native answers it: the web layer's result without the functions. */
export interface NativePurchaseAnswer {
  outcome: PurchaseOutcome;
  code?: string;
  message?: string;
}

export interface NativeRestoreAnswer {
  outcome: RestoreOutcome;
  code?: string;
  message?: string;
}

export interface MonetizationApi {
  /** Configures RevenueCat once per process with no app user ID. A second call is a no-op. */
  configure(options: { apiKey: string }): Promise<{ configured: boolean }>;
  getState(): Promise<NativeMonetizationState>;
  /** Sent on every customer info update and offerings change. */
  addListener(eventName: 'monetizationChanged', listener: (state: NativeMonetizationState) => void): Promise<PluginListenerHandle>;
  fetchOfferings(): Promise<NativeMonetizationState>;
  refreshIntroEligibility(): Promise<NativeMonetizationState>;
  /** A passthrough so `MonetizationState` keeps its shape; the cover buys natively, so nothing calls it. */
  purchase(options: { identifier: string }): Promise<NativePurchaseAnswer>;
  restore(): Promise<NativeRestoreAnswer>;
  /** For `revenueAttributes.connect`. Rejected when purchases are off or RevenueCat refused, so the value stays unconfirmed. */
  setAttributes(options: { attributes: Record<string, string> }): Promise<void>;
}

export const Monetization = registerPlugin<MonetizationApi>('Monetization');
