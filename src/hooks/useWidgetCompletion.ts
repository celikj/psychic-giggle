import { useCallback, useEffect, useRef } from 'react';
import { App as CapApp } from '@capacitor/app';
import ScreenTime, { isNativeIOS } from '../native/screenTime';
import type { Store } from './useStore';
import { telemetry } from '../lib/telemetry';
import {
  appliesAnything,
  newestPerItem,
  parseWidgetCompletions,
  planWidgetCompletion,
  widgetCompletionEventProps,
  type WidgetCompletion,
} from '../lib/widgetCompletion';

/**
 * Applies the "mark done" taps made on a widget (roadmap P1-05).
 *
 * The widget's button queues the tap in the App Group and opens the app
 * (ios/App/Shared/WidgetMarkDone.swift); it can't complete the item itself.
 * This hook takes the queued taps and runs each through the store, as a tap
 * in the app would, so the completion is recorded, the reminders are
 * rescheduled and the shield is lifted by the usual sync. It uses the store's
 * completeTask/completeDaily, which only ever set done: a tap applied twice
 * can't reopen the item the way a toggle would.
 *
 * The queue is read whenever the app could have just come back:
 * - once the stored items have loaded (the app was closed and is launched by the tap);
 * - when the native side says a tap arrived (the app was alive in the background);
 * - on resume, and when the page becomes visible.
 * Reading clears the queue, so a tap read twice is applied once.
 */

export interface WidgetCompletionChange {
  /** The list the completed item is on, so the user sees it checked off. */
  tab: 'tasks' | 'dailies';
  /** Set when the scanner should open for a daily that needs a barcode. */
  scanDailyId?: string;
}

export interface WidgetCompletionDeps {
  store: Store;
  /**
   * The stored items have loaded. Nothing is applied before that: judged on
   * the empty defaults, every tap would be dropped as an unknown item.
   */
  ready: boolean;
  /** Called once per read that changed something. */
  onApplied: (change: WidgetCompletionChange) => void;
}

/** Attempts to read the queue when the native call fails, and the pause before each retry. */
const MAX_ATTEMPTS = 3;
const RETRY_MS = 600;

type MockQueue = { items: unknown };

/**
 * The browser stand-in for the native queue: an e2e test sets
 * `window.__tlMockWidgetCompletion = { items: [...] }` before the app loads
 * (Playwright's addInitScript), and this empties it where a device would
 * empty the App Group queue. Never set on a device.
 */
function mockQueue(): MockQueue | undefined {
  if (typeof window === 'undefined') return undefined;
  return (window as { __tlMockWidgetCompletion?: MockQueue }).__tlMockWidgetCompletion;
}

function delay(ms: number): Promise<void> {
  return new Promise(resolve => setTimeout(resolve, ms));
}

export async function takeQueuedWidgetCompletions(): Promise<WidgetCompletion[]> {
  const mock = mockQueue();
  if (mock) {
    const items = parseWidgetCompletions({ items: mock.items });
    mock.items = [];
    return items;
  }
  if (!isNativeIOS) return [];
  return parseWidgetCompletions(await ScreenTime.takePendingCompletions());
}

export function useWidgetCompletion({ store, ready, onApplied }: WidgetCompletionDeps) {
  // The state a tap is judged on: the latest rendered store.
  const latest = useRef({ store, ready, onApplied });
  latest.current = { store, ready, onApplied };

  const drain = useCallback(async (): Promise<void> => {
    const { store, ready, onApplied } = latest.current;
    if (!ready) return;

    let completions: WidgetCompletion[];
    for (let attempt = 1; ; attempt++) {
      try {
        completions = await takeQueuedWidgetCompletions();
        break;
      } catch {
        if (attempt >= MAX_ATTEMPTS) return;
        await delay(RETRY_MS * attempt);
      }
    }

    const { tasks, dailies, today } = latest.current.store;
    const now = Date.now();
    let tab: 'tasks' | 'dailies' | null = null;
    let scanDailyId: string | undefined;
    for (const completion of newestPerItem(completions)) {
      const plan = planWidgetCompletion(completion, { tasks, dailies, today }, now);
      telemetry.track('widget_mark_done', widgetCompletionEventProps(plan));
      if (!appliesAnything(plan)) continue;
      if (plan.action === 'complete_task') {
        store.completeTask(plan.itemId);
        tab = 'tasks';
      } else if (plan.action === 'complete_daily') {
        store.completeDaily(plan.itemId);
        tab = 'dailies';
      } else {
        tab = 'dailies';
        scanDailyId = plan.itemId;
      }
    }
    if (tab) onApplied({ tab, scanDailyId });
  }, []);

  // The first time the stored items are there: a page that loaded because of
  // a tap reads the queue now. Later taps arrive through the listeners below.
  const drainedOnLoad = useRef(false);
  useEffect(() => {
    if (!ready || drainedOnLoad.current) return;
    drainedOnLoad.current = true;
    void drain();
  }, [ready, drain]);

  useEffect(() => {
    const drainIfVisible = () => {
      if (document.visibilityState === 'visible') void drain();
    };
    document.addEventListener('visibilitychange', drainIfVisible);

    // The App plugin's `resume` (the system brought the app back) and the
    // ScreenTime plugin's own event for a tap queued while the page was
    // loaded. The page becoming visible covers the same moment in a browser.
    const handles: Array<Promise<{ remove: () => Promise<void> } | null>> = [];
    if (isNativeIOS) {
      handles.push(CapApp.addListener('resume', () => { void drain(); }).catch(() => null));
      handles.push(ScreenTime.addListener('widgetCompletion', () => { void drain(); }).catch(() => null));
    }
    return () => {
      document.removeEventListener('visibilitychange', drainIfVisible);
      for (const handle of handles) handle.then(h => h?.remove()).catch(() => { /* already gone */ });
    };
  }, [drain]);
}
