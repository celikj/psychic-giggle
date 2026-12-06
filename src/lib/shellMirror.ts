import { settlePaywall } from './paywallActions';
import { UI_TABS } from './webviewReload';
import type { OpenPaywall } from '../hooks/usePaywall';
import type { DismissInfo } from '../hooks/useDismissReason';
import type { ShellInfo, ShellPaywallEvent, ShellTab } from '../native/shell';

/**
 * The web layer's mirror of the native shell (roadmap P3-01b; plan section 1
 * of docs/research/native-tasks-plan.md): which tab is on screen, and the
 * paywalls the native Tasks tab opens. Pure, so the rules are unit tested;
 * `useShellTab` and `useNativePaywall` wire them to the bridge and React.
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
      mirror: { open: true, request: { source: event.source, trigger: event.trigger, throttled: 0, sessionViews: 0 } },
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
