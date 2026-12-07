import { settlePaywall } from './paywallActions';
import { UI_TABS } from './webviewReload';
import type { OpenPaywall } from '../hooks/usePaywall';
import type { DismissInfo } from '../hooks/useDismissReason';
import type { ShellInfo, ShellPaywallEvent, ShellRelayRequest, ShellTab, ShellWeeklyReportEvent } from '../native/shell';

/**
 * The web layer's mirror of the native shell (roadmap P3-01b; plan section 1
 * of docs/research/native-tasks-plan.md): which tab is on screen, the
 * paywalls native code opens, the weekly report cover the app shows (P2-06b),
 * and when the web layer has a sheet up that the native Tasks screen would
 * hide. Pure, so the rules are unit tested; `useShellTab`, `useNativePaywall`,
 * `useNativeWeeklyReport` and `useWebFront` wire them to the bridge and React.
 */

// ---- The tab ----

export interface ShellTabMirror {
  /** The shell answered (or cannot: the browser build). Until then nothing is shown on a device, so the web's own bar never flashes. */
  known: boolean;
  embedded: boolean;
  tab: ShellTab;
  /** A tab was chosen since this page began loading, here or in the shell: the answer of `getInfo` then does not put an older tab back. */
  touched: boolean;
}

export const SHELL_TAB_START: ShellTabMirror = { known: false, embedded: false, tab: 'tasks', touched: false };

/** `getInfo` said no (the browser build, or a build without the plugin): the web view is the whole app. */
export function shellTabUnanswered(mirror: ShellTabMirror): ShellTabMirror {
  return { ...mirror, known: true, embedded: false };
}

/** What `getInfo` said, when it lands. In the shell, the shell's tab is the tab on screen unless a tab was chosen since this page began loading (a reload's restore, a landing tab): that one must be brought to the shell, which `needsNavigate` says. Without the shell the tab stays the web's own. */
export function shellTabAfterInfo(mirror: ShellTabMirror, info: ShellInfo): { mirror: ShellTabMirror; needsNavigate: boolean } {
  const embedded = info.embedded === true;
  const shellTab = UI_TABS.includes(info.tab) ? info.tab : mirror.tab;
  const keepOwn = !embedded || mirror.touched;
  return {
    mirror: { known: true, embedded, tab: keepOwn ? mirror.tab : shellTab, touched: mirror.touched },
    needsNavigate: embedded && mirror.touched && shellTab !== mirror.tab,
  };
}

/** A tab was switched, on the native bar or from here. */
export function shellTabAfterSwitch(mirror: ShellTabMirror, tab: ShellTab): ShellTabMirror {
  if (mirror.tab === tab && mirror.touched) return mirror;
  return { ...mirror, tab, touched: true };
}

/** Whether a tab asked for from the web layer goes to the shell: only once the shell said it is around. */
export function switchGoesToShell(mirror: ShellTabMirror): boolean {
  return mirror.known && mirror.embedded;
}

// ---- The paywalls the native Tasks tab opens ----

export interface NativePaywallMirror {
  open: boolean;
  /** The paywall that is open, as the dismiss-reason question needs it. */
  request: OpenPaywall | null;
}

export const NATIVE_PAYWALL_START: NativePaywallMirror = { open: false, request: null };

export interface NativePaywallStep {
  mirror: NativePaywallMirror;
  /** The paywall was closed without buying, and it had appeared: the dismiss-reason question is decided on this (P1-17), as `usePaywall`'s `settle` does for the web's own. */
  dismissed: { request: OpenPaywall; info: DismissInfo } | null;
}

export function nativePaywallAfter(mirror: NativePaywallMirror, event: ShellPaywallEvent): NativePaywallStep {
  if (event.phase === 'open') {
    return {
      mirror: {
        open: true,
        request: {
          source: event.source, trigger: event.trigger, throttled: 0, sessionViews: 0,
          // The item stats' upsell (P3-03): the dismiss-reason answer carries the item's type, as from the web's own sheet.
          ...(event.itemType === 'daily' || event.itemType === 'habit' ? { itemType: event.itemType } : {}),
        },
      },
      dismissed: null,
    };
  }
  const settled = settlePaywall(event);
  const closed = { open: false, request: null };
  // The cover never appeared: not a close. Nothing is asked.
  if (!settled.shown || !mirror.request) return { mirror: closed, dismissed: null };
  if (settled.outcome !== 'dismissed') return { mirror: closed, dismissed: null };
  return {
    mirror: closed,
    dismissed: {
      request: mirror.request,
      info: { via: settled.via ?? 'close', purchaseInFlight: settled.purchaseInFlight, purchasePending: settled.purchasePending },
    },
  };
}

// ---- The weekly report cover (P2-06b) ----

/** Whether the native weekly report is on screen: the day-7 report the app showed, or the one the user opened from Settings. */
export interface NativeReportMirror {
  open: boolean;
}

export const NATIVE_REPORT_START: NativeReportMirror = { open: false };

/**
 * Steps the mirror by a `weeklyReport` event. The review prompt (P1-17)
 * treats the report as it treats a paywall: none while it is on screen, and
 * none for its quiet window after it closes (`useReviewPrompt` sees `open`
 * through `paywallOpen`). A close for which no open came is already closed.
 */
export function nativeReportAfter(mirror: NativeReportMirror, event: ShellWeeklyReportEvent): NativeReportMirror {
  if (event.phase === 'open') return { open: true };
  // A close for which no open came changes nothing: it was closed already.
  return mirror.open ? { open: false } : mirror;
}

// ---- The sheets the web layer shows over its content ----

/** What the web layer has on screen that is not a tab's content, as App.tsx renders it at its own level. */
export interface WebSheets {
  /** The React intro: the browser build's, or on a device the fallback for when the native onboarding cannot present. */
  intro: boolean;
  /** The first-run starter questions (`StarterSetup`). */
  starter: boolean;
  /** The paywall dismiss-reason question is being asked (P1-17), after a paywall of either side. */
  dismissReason: boolean;
  /** The web layer's own paywall view (`PaywallView`), the browser build's: on a device the cover is native and covers the shell itself. */
  paywall: boolean;
  /** The barcode scanner or an item's stats, which a native Dailies or Habits tab asked for (P3-02, `relay`). */
  relay: boolean;
}

/**
 * Whether the web layer has a sheet or full-screen flow on screen that is not
 * a tab's content. The native Tasks screen is opaque and covers the web view,
 * and Tasks is the tab the app launches on, so one of these would be neither
 * seen nor touched there: the shell is told (`Shell.setWebFront`) and shows
 * the web view instead until the last one is gone (review 6211070890).
 *
 * More than one can be up at once, as far as this rule knows: one answer
 * covers them all, and the Tasks screen returns only when the last is gone.
 *
 * Not among them: the unlock celebration, which the shell shows itself while
 * a native screen is in front; and toasts (`UndoToast`, the browser build's
 * `StreakSavedToast`; on a device the shell shows the streak note itself),
 * which bringing the web view in front would hide the native screen for.
 * What a web tab renders over its own content (a tab's modals) is the tab's:
 * the web view is on screen whenever that tab is. The crash screen
 * (`ErrorBoundary`) tells the shell itself.
 */
export function webHasSheet(sheets: WebSheets): boolean {
  return sheets.intro || sheets.starter || sheets.dismissReason || sheets.paywall || sheets.relay;
}

// ---- What the native tabs ask the web layer for ----

/** A `relay` event as the shell sent it, or null when it is not one this build knows (it is then answered at once, as closed). */
export function parseRelayRequest(event: unknown): ShellRelayRequest | null {
  if (typeof event !== 'object' || event === null) return null;
  const e = event as Record<string, unknown>;
  if (typeof e.id !== 'number' || !Number.isFinite(e.id)) return null;
  const id = e.id;
  switch (e.kind) {
    case 'scan':
      if (e.mode === 'register') return { id, kind: 'scan', mode: 'register' };
      if (e.mode === 'verify' && typeof e.title === 'string' && typeof e.expectedCode === 'string' && e.expectedCode !== '') {
        return { id, kind: 'scan', mode: 'verify', title: e.title, expectedCode: e.expectedCode };
      }
      return null;
    case 'reminders':
      return { id, kind: 'reminders' };
    default:
      return null;
  }
}

/** Whether a request still waiting is a sheet the web layer shows in front of the native tab. */
export function relayIsSheet(request: ShellRelayRequest | null): boolean {
  return request !== null && request.kind === 'scan';
}
