import { msg } from './i18n';
import { APP_DISPLAY_NAME } from './appName';
import type { PaywallSource, PaywallTrigger } from './paywallTiming';
import type { KeyValueStore } from './telemetryUsage';

/**
 * The paywall dismiss reason (roadmap P1-17): after the paywall is closed
 * without buying, one optional tap on a fixed list says why. Enums only,
 * never free text. Pure rules here; src/components/DismissReasonSheet.tsx
 * shows it and App.tsx wires it.
 */

/** `reason` of `paywall_dismiss_reason`. `skipped`: the sheet was closed without an answer. */
export const DISMISS_REASONS = ['too_expensive', 'maybe_later', 'not_needed', 'other'] as const;
export type DismissReason = typeof DISMISS_REASONS[number];
export type DismissAnswer = DismissReason | 'skipped';

/**
 * English base copy, the one place these strings live (listed in
 * docs/i18n/inventory.md for P1-08b). Neutral and original: it asks once,
 * names no price, and every choice, skipping included, is equally easy.
 */
export const DISMISS_REASON_COPY = {
  title: msg('paywall.survey.title'),
  body: msg('paywall.survey.body', { appName: APP_DISPLAY_NAME }),
  choices: {
    too_expensive: msg('paywall.survey.expensive'),
    maybe_later: msg('paywall.survey.later'),
    not_needed: msg('paywall.survey.unneeded'),
    other: msg('paywall.survey.other'),
  } satisfies Record<DismissReason, string>,
  skip: msg('skip'),
} as const;

/**
 * Stored once the question has been shown (answered or skipped), so it is
 * asked at most once per install. New in P1-17 and additive: absent in every
 * earlier build's data, which means "not asked yet".
 */
export const DISMISS_REASON_KEY = 'tl_paywall_reason_asked';

export interface AskedState {
  asked: boolean;
}

/**
 * Reads the stored flag. Absent: not asked. Anything present counts as
 * asked, an unreadable value included: asking twice is worse than not
 * asking at all.
 */
export function parseAsked(raw: string | null): AskedState {
  return { asked: raw !== null };
}

/** The value stored when the question is shown: JSON `{ "v": 1 }`. */
export const ASKED_VALUE = JSON.stringify({ v: 1 });

export async function loadAsked(storage: Pick<KeyValueStore, 'get'>): Promise<AskedState> {
  try {
    return parseAsked((await storage.get({ key: DISMISS_REASON_KEY })).value);
  } catch {
    // Unreadable storage: don't ask (it couldn't be stored either).
    return { asked: true };
  }
}

export interface AskInputs {
  /** How the paywall closed: `close` (the close button) or `without_locking`. */
  via: 'close' | 'without_locking';
  source: PaywallSource;
  /** How it opened, as `paywall_viewed` carries it. */
  trigger: PaywallTrigger;
  /** Bought or restored while it was open. */
  converted: boolean;
  /** The question was already shown on this install (or its flag can't be read yet). */
  asked: boolean;
  /** Premium by now (e.g. an Ask to Buy approval that landed as it closed). */
  isPremium: boolean;
  /**
   * A purchase or restore was still running when it closed (StoreKit's
   * sheet can be gone while RevenueCat is still confirming), so it may yet
   * turn into Premium.
   */
  purchaseInFlight: boolean;
  /** A purchase on this paywall ended pending (Ask to Buy): the user did try to buy. */
  purchasePending: boolean;
}

/**
 * Whether to ask, right after the paywall closed:
 * - only after the close button: "Add without locking" is already an answer
 *   to the limit, and the user is on their way to their item;
 * - never after a `proactive` paywall, one the app opened unasked: the D11
 *   first-unlock offer, and the day-7 weekly report's (P2-06b). A question
 *   after one would be the second interruption in a row. That close doesn't
 *   use up the one question, so a later paywall the user hit or opened can
 *   ask it. A `user`-triggered paywall keeps the question, also the one
 *   behind "See Premium" of a report the user opened from Settings;
 * - never once bought, restored or Premium, never while a purchase or
 *   restore is still running, and never after a purchase ended pending
 *   (Ask to Buy): the user tried to buy, and may turn out to have;
 * - at most once per install.
 */
export function shouldAskDismissReason(i: AskInputs): boolean {
  if (i.asked || i.converted || i.isPremium) return false;
  if (i.purchaseInFlight || i.purchasePending) return false;
  if (i.via !== 'close') return false;
  if (i.trigger === 'proactive') return false;
  return true;
}

/**
 * What to send for an answer, or null to send nothing: no question open, or
 * the user became Premium while it was (an Ask to Buy approval, a purchase
 * that finished late). Then the question just goes away, unanswered and
 * unreported; it still counts as asked.
 */
export function answerToSend<R extends { source: PaywallSource; trigger: string; itemType?: string }>(
  asking: R | null,
  reason: DismissAnswer,
  isPremium: boolean,
): { reason: DismissAnswer; source: PaywallSource; trigger: string; item_type?: string } | null {
  if (!asking || isPremium) return null;
  return { reason, source: asking.source, trigger: asking.trigger, item_type: asking.itemType };
}
