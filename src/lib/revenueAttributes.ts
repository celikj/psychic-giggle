/**
 * RevenueCat subscriber attributes for a few funnel milestones (P1-17), so a
 * customer's revenue in RevenueCat can be joined to how their first days
 * went, on RevenueCat's own anonymous app user ID. No new identifier, and
 * nothing goes to Aptabase from here; since P1-18 the same values (without
 * `tl_`) become PostHog person properties, on the same id.
 *
 * Every value is a fixed enum or the coarse install week: no personal data,
 * no typed text, no app names, no dates. `attributeUpdate` drops anything
 * that isn't on the list below, so a caller can't send something else.
 *
 * Writes never block the UI and never throw: they wait until RevenueCat is
 * configured (`connect`), and a failed write is simply tried again with the
 * next update or launch. Each value is written once, and again only when it
 * changes: `tl_rc_attributes` (Capacitor Preferences, JSON
 * `{ "v": 1, "sent": { "<key>": "<value>" }, "pending": { … } }`) remembers
 * what RevenueCat has confirmed, and what was asked for but not confirmed
 * yet (so a value set while offline survives the app being closed). The key
 * is new and optional; a missing or unreadable value means "nothing
 * confirmed yet" and the values are written again, which is harmless
 * (RevenueCat keeps the latest).
 *
 * Off-device (web, e2e) nothing ever connects, so nothing is written: the
 * calls are a no-op there.
 */

import { Preferences } from '@capacitor/preferences';
import type { KeyValueStore } from './telemetryUsage';
import { telemetry } from './telemetry';

export const RC_ATTRIBUTES_KEY = 'tl_rc_attributes';

/** The attributes and their allowed values. Install week: ISO week or `pre`. */
export const RC_ATTRIBUTE_VALUES = {
  tl_onboarding: ['completed', 'skipped'],
  tl_first_item: ['typed', 'suggestion', 'none'],
  tl_try_now: ['started', 'declined', 'locked_by_item', 'unavailable'],
  tl_first_shield: ['tasks', 'schedule', 'focus'],
  tl_paywall_dismiss: ['too_expensive', 'maybe_later', 'not_needed', 'other', 'skipped'],
} as const;

type EnumKey = keyof typeof RC_ATTRIBUTE_VALUES;
export type RcAttributeKey = EnumKey | 'tl_install_week';
export type RcAttributes = Partial<{ [K in EnumKey]: typeof RC_ATTRIBUTE_VALUES[K][number] } & { tl_install_week: string }>;

const ISO_WEEK = /^\d{4}-W\d{2}$/;

/** Keeps only known keys with allowed values (`unknown` install weeks are left out). */
export function sanitizeAttributes(input: Record<string, unknown>): Record<string, string> {
  const out: Record<string, string> = {};
  for (const [key, value] of Object.entries(input)) {
    if (typeof value !== 'string') continue;
    if (key === 'tl_install_week') {
      if (value === 'pre' || ISO_WEEK.test(value)) out[key] = value;
      continue;
    }
    const allowed = (RC_ATTRIBUTE_VALUES as Record<string, readonly string[]>)[key];
    if (allowed?.includes(value)) out[key] = value;
  }
  return out;
}

export interface SentState {
  v: 1;
  /** Confirmed by RevenueCat. */
  sent: Record<string, string>;
  /** Asked for, not confirmed yet. */
  pending: Record<string, string>;
}

const EMPTY_SENT = (): SentState => ({ v: 1, sent: {}, pending: {} });

/** Reads `tl_rc_attributes`; anything missing or unreadable is "nothing confirmed yet". */
export function parseSent(raw: string | null): SentState {
  if (!raw) return EMPTY_SENT();
  try {
    const p = JSON.parse(raw);
    if (!p || p.v !== 1 || typeof p.sent !== 'object' || p.sent === null) return EMPTY_SENT();
    return {
      v: 1,
      sent: sanitizeAttributes(p.sent),
      pending: p.pending && typeof p.pending === 'object' ? sanitizeAttributes(p.pending) : {},
    };
  } catch {
    return EMPTY_SENT();
  }
}

/** What still has to be written: values that differ from what RevenueCat confirmed. Pure. */
export function attributeUpdate(wanted: Record<string, string>, sent: Record<string, string>): Record<string, string> | null {
  const out: Record<string, string> = {};
  for (const [k, v] of Object.entries(wanted)) if (sent[k] !== v) out[k] = v;
  return Object.keys(out).length > 0 ? out : null;
}

export type SetAttributes = (attributes: Record<string, string>) => Promise<void>;

/**
 * The same values as PostHog person properties (P1-18), without the `tl_`
 * prefix: `tl_first_item` → `first_item`. Called with what was asked for,
 * on every platform; telemetry decides whether a provider takes it.
 */
export type MirrorAttributes = (props: Record<string, string>, once: boolean) => void;

export function personPropertiesFromAttributes(attributes: Record<string, string>): Record<string, string> {
  const out: Record<string, string> = {};
  for (const [k, v] of Object.entries(attributes)) if (k.startsWith('tl_')) out[k.slice(3)] = v;
  return out;
}

export function createRevenueAttributes(storage: Pick<KeyValueStore, 'get' | 'set'>, mirror?: MirrorAttributes) {
  let writer: SetAttributes | null = null;
  let statePromise: Promise<SentState> | null = null;
  let chain: Promise<void> = Promise.resolve();

  const load = () => {
    if (!statePromise) {
      statePromise = storage.get({ key: RC_ATTRIBUTES_KEY }).then(r => parseSent(r.value)).catch(() => EMPTY_SENT());
    }
    return statePromise;
  };

  const save = async (next: SentState) => {
    statePromise = Promise.resolve(next);
    await storage.set({ key: RC_ATTRIBUTES_KEY, value: JSON.stringify(next) }).catch(() => { /* best effort */ });
  };

  /** Records what was asked for, then writes what changed; one step at a time, never rejects. */
  const run = (asked: Record<string, string>, once = false): Promise<void> => {
    chain = chain.then(async () => {
      let state = await load();
      const known = { ...state.sent, ...state.pending };
      const fresh = attributeUpdate(
        once ? Object.fromEntries(Object.entries(asked).filter(([k]) => !(k in known))) : asked,
        known,
      );
      if (fresh) {
        state = { ...state, pending: { ...state.pending, ...fresh } };
        await save(state);
      }
      const write = writer;
      if (!write) return;
      const update = attributeUpdate(state.pending, state.sent);
      if (!update) {
        if (Object.keys(state.pending).length > 0) await save({ ...state, pending: {} });
        return;
      }
      try {
        await write(update);
      } catch {
        return; // not confirmed: tried again with the next update or launch
      }
      await save({ v: 1, sent: { ...state.sent, ...update }, pending: {} });
    }).catch(() => { /* never surfaces */ });
    return chain;
  };

  const mirrorSafely = (clean: Record<string, string>, once: boolean) => {
    if (!mirror) return;
    try {
      mirror(personPropertiesFromAttributes(clean), once);
    } catch {
      /* never surfaces */
    }
  };

  return {
    /** Ask for these values; written once RevenueCat is configured. Never throws, never waits. */
    set(attributes: RcAttributes): Promise<void> {
      const clean = sanitizeAttributes(attributes);
      mirrorSafely(clean, false);
      return run(clean);
    },
    /**
     * A milestone: the first value asked for wins, so e.g. skipping the
     * intro's slides isn't overwritten by finishing the intro afterwards.
     */
    setOnce(attributes: RcAttributes): Promise<void> {
      const clean = sanitizeAttributes(attributes);
      mirrorSafely(clean, true);
      return run(clean, true);
    },
    /** RevenueCat is configured (native only): start writing, and write what was asked for so far. */
    connect(write: SetAttributes): Promise<void> {
      writer = write;
      return run({});
    },
  };
}

/**
 * The app's one instance, on Capacitor Preferences. useMonetization connects
 * it once RevenueCat is configured on a device; elsewhere it only records.
 * Every value asked for is also handed to telemetry as a PostHog person
 * property (P1-18), so both per-customer layers carry the same labels.
 */
export const revenueAttributes = createRevenueAttributes(Preferences, (props, once) => {
  telemetry.setPersonProperties(props, { once });
});
