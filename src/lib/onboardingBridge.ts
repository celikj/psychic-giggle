import { planFirstItem, type FirstItemPlan, type TryNowOutcome, type TryNowState } from './firstSession';

/**
 * The web half of the native onboarding bridge (roadmap P2-04b2, plan
 * "One writer per key"). The SwiftUI onboarding never writes a persisted key
 * itself: it sends these messages, and the web layer carries them out with
 * the code React's onboarding uses, so every key keeps one writer and every
 * event keeps its props.
 *
 * Delivery (native: `OnboardingChannel` in TaskLockKit): each message has a
 * sequence number, and native keeps it until the web layer replies. A page
 * load asks for everything unanswered, so a message whose reply a web view
 * reload cut off arrives again. Within one page load a number is handled
 * once; across a reload the effects are idempotent instead: the first item
 * carries its id, a running focus lock counts as started, and the
 * milestones of a finish are first-value-wins.
 *
 * From P3-02b the onboarding's end is carried out natively
 * (`FirstRunCompletion`: `onboarding_completed`, `tl_onboarded`, the landing
 * tab or the routine builder). `finish` only asks this layer for what it
 * still writes: the RevenueCat milestones in `tl_rc_attributes`, whose one
 * writer is `revenueAttributes`.
 */
export type OnboardingMessage = { seq: number } & (
  | { type: 'visibility'; visible: boolean }
  | { type: 'skipped'; replay: boolean }
  | { type: 'create_first_item'; id: string; title: string; when: 'today' | 'daily'; time: string; origin: 'typed' | 'suggestion' }
  | { type: 'start_focus'; minutes: 30 | 45 | 60 }
  | { type: 'end_focus' }
  /** P1-14's live Try Now eligibility, read after the first item step. */
  | { type: 'try_now_state' }
  /** The native picker closed: `count` selected now, `hadSelection` before it opened. */
  | { type: 'apps_chosen'; count: number; hadSelection: boolean }
  | {
    type: 'finish';
    replay: boolean;
    firstItem: 'typed' | 'suggestion' | 'none';
    firstItemKind?: 'task' | 'daily';
    tryNow: TryNowOutcome;
  }
);

export type OnboardingReply =
  | { ok: true; started?: boolean; state?: TryNowState; endsAt?: number }
  | { ok: false; error: 'invalid' | 'failed' };

/** What the bridge needs from the app: `App.tsx` builds it from the store, Screen Time and `finishIntro`. */
export interface OnboardingBridgeDeps {
  setVisible(visible: boolean): void;
  /** P1-17: `tl_onboarding: skipped`, first value wins. */
  recordSkip(): void | Promise<void>;
  itemExists(id: string): boolean;
  /** `addTask` / `addDaily` with `source` chip or form and `userSet: true`, as React's first-item step. */
  createItem(item: FirstItemPlan & { id: string; origin: 'typed' | 'suggestion' }): void | Promise<void>;
  focusActive(): boolean;
  /** React's Try Now start: the store's session, then the native shield; false if native refused (the session is cancelled as `start_failed`). */
  startFocus(minutes: 30 | 45 | 60): Promise<boolean>;
  endFocus(): Promise<void>;
  /** `tryNowState` from fresh Screen Time status and the store, as React's intro reads it. */
  tryNowState(): Promise<TryNowState>;
  /** When the running focus lock ends (ms since 1970), if one is running. */
  focusEndsAt(): number | undefined;
  /**
   * React's `chooseApps` rule (useScreenTime.ts): the first selection for tasks
   * turns blocking on (`blocking_enabled`, source `auto`); a deliberate off is
   * never overridden. Also reads the Screen Time status again.
   */
  appsChosen(count: number, hadSelection: boolean): Promise<void>;
  /**
   * A first run's RevenueCat milestones (P1-17), `revenueAttributes.setOnce`: the first value per key wins,
   * so a finish redelivered after a reload changes nothing. Resolves once they are recorded: the reply lets
   * native drop the message. Everything else about the end is native's (P3-02b).
   */
  recordMilestones(result: { firstItem: 'typed' | 'suggestion' | 'none'; firstItemKind?: 'task' | 'daily'; tryNow: TryNowOutcome }): void | Promise<void>;
}

const TRY_NOW: readonly string[] = ['started', 'declined', 'locked_by_item', 'unavailable'];
const FIRST_ITEM: readonly string[] = ['typed', 'suggestion', 'none'];
const MINUTES: readonly number[] = [30, 45, 60];

const isRecord = (value: unknown): value is Record<string, unknown> =>
  typeof value === 'object' && value !== null && !Array.isArray(value);

/** The sequence number of anything that has one, so even a malformed message gets a reply. */
export function messageSeq(raw: unknown): number | null {
  if (!isRecord(raw)) return null;
  const { seq } = raw;
  return typeof seq === 'number' && Number.isSafeInteger(seq) && seq > 0 ? seq : null;
}

/** A message from native, checked field by field. Null for anything this build doesn't understand. */
export function parseOnboardingMessage(raw: unknown): OnboardingMessage | null {
  const seq = messageSeq(raw);
  if (seq === null || !isRecord(raw)) return null;
  switch (raw.type) {
    case 'visibility':
      return typeof raw.visible === 'boolean' ? { seq, type: 'visibility', visible: raw.visible } : null;
    case 'skipped':
      return typeof raw.replay === 'boolean' ? { seq, type: 'skipped', replay: raw.replay } : null;
    case 'create_first_item': {
      const { id, title, when, time, origin } = raw;
      if (typeof id !== 'string' || !id || typeof title !== 'string') return null;
      if (when !== 'today' && when !== 'daily') return null;
      if (origin !== 'typed' && origin !== 'suggestion') return null;
      return { seq, type: 'create_first_item', id, title, when, time: typeof time === 'string' ? time : '', origin };
    }
    case 'start_focus':
      return typeof raw.minutes === 'number' && MINUTES.includes(raw.minutes)
        ? { seq, type: 'start_focus', minutes: raw.minutes as 30 | 45 | 60 }
        : null;
    case 'end_focus':
      return { seq, type: 'end_focus' };
    case 'try_now_state':
      return { seq, type: 'try_now_state' };
    case 'apps_chosen': {
      const { count, hadSelection } = raw;
      if (typeof count !== 'number' || !Number.isSafeInteger(count) || count < 0) return null;
      if (typeof hadSelection !== 'boolean') return null;
      return { seq, type: 'apps_chosen', count, hadSelection };
    }
    case 'finish': {
      const { replay, firstItem, firstItemKind, tryNow } = raw;
      if (typeof replay !== 'boolean') return null;
      if (typeof firstItem !== 'string' || !FIRST_ITEM.includes(firstItem)) return null;
      if (typeof tryNow !== 'string' || !TRY_NOW.includes(tryNow)) return null;
      if (firstItemKind !== undefined && firstItemKind !== 'task' && firstItemKind !== 'daily') return null;
      return {
        seq, type: 'finish', replay,
        firstItem: firstItem as 'typed' | 'suggestion' | 'none',
        tryNow: tryNow as TryNowOutcome,
        ...(firstItemKind && firstItem !== 'none' ? { firstItemKind } : {}),
      };
    }
    default:
      return null;
  }
}

async function carryOut(message: OnboardingMessage, deps: OnboardingBridgeDeps): Promise<OnboardingReply> {
  switch (message.type) {
    case 'visibility':
      deps.setVisible(message.visible);
      return { ok: true };
    case 'skipped':
      // A replay never touches the milestones, as in React.
      if (!message.replay) await deps.recordSkip();
      return { ok: true };
    case 'create_first_item': {
      if (deps.itemExists(message.id)) return { ok: true };
      // The web layer's own rules decide again: trimmed, capped, a valid time.
      const plan = planFirstItem({ title: message.title, when: message.when, time: message.time, fromSuggestion: message.origin === 'suggestion' });
      if (!plan) return { ok: false, error: 'invalid' };
      await deps.createItem({ ...plan, id: message.id, origin: message.origin });
      return { ok: true };
    }
    case 'start_focus':
      if (deps.focusActive()) return { ok: true, started: true };
      return { ok: true, started: await deps.startFocus(message.minutes) };
    case 'end_focus':
      await deps.endFocus();
      return { ok: true };
    case 'try_now_state': {
      const state = await deps.tryNowState();
      const endsAt = state === 'running' ? deps.focusEndsAt() : undefined;
      return { ok: true, state, ...(endsAt !== undefined ? { endsAt } : {}) };
    }
    case 'apps_chosen':
      await deps.appsChosen(message.count, message.hadSelection);
      return { ok: true };
    case 'finish':
      // A replay records no milestone. A redelivered finish records the same values again, which first-value-wins keeps as they were.
      if (!message.replay) {
        await deps.recordMilestones({ firstItem: message.firstItem, firstItemKind: message.firstItemKind, tryNow: message.tryNow });
      }
      return { ok: true };
  }
}

export interface OnboardingBridge {
  /** One message from native. Resolves with the reply to send, or null for a number already handled on this page. Never rejects. */
  handle(raw: unknown): Promise<{ seq: number; reply: OnboardingReply } | null>;
}

/** Handles messages one at a time, in arrival order, each number once per page load. */
export function createOnboardingBridge(deps: () => OnboardingBridgeDeps): OnboardingBridge {
  const handled = new Set<number>();
  let queue: Promise<unknown> = Promise.resolve();
  return {
    handle(raw) {
      const run = async (): Promise<{ seq: number; reply: OnboardingReply } | null> => {
        const seq = messageSeq(raw);
        if (seq === null || handled.has(seq)) return null;
        handled.add(seq);
        const message = parseOnboardingMessage(raw);
        if (!message) return { seq, reply: { ok: false, error: 'invalid' } };
        try {
          return { seq, reply: await carryOut(message, deps()) };
        } catch {
          return { seq, reply: { ok: false, error: 'failed' } };
        }
      };
      const result = queue.then(run, run);
      queue = result.catch(() => undefined);
      return result;
    },
  };
}
