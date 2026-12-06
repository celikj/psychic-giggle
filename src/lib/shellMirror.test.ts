/**
 * The web layer's mirror of the native shell (P3-01b): which tab is on
 * screen, the paywalls the native Tasks tab opens, and when the web layer
 * has a sheet the native Tasks screen would hide, as pure rules.
 */
import { describe, it, expect } from 'vitest';
import {
  NATIVE_PAYWALL_START,
  SHELL_TAB_START,
  nativePaywallAfter,
  shellTabAfterInfo,
  shellTabAfterSwitch,
  shellTabUnanswered,
  parseRelayRequest,
  relayIsSheet,
  switchGoesToShell,
  webHasSheet,
} from './shellMirror';
import type { ShellTabMirror, WebSheets } from './shellMirror';

const started: ShellTabMirror = { ...SHELL_TAB_START, known: true, embedded: true };

describe('the tab mirror', () => {
  it('knows nothing until the shell answered, so nothing shows on a device before that', () => {
    expect(SHELL_TAB_START.known).toBe(false);
    expect(switchGoesToShell(SHELL_TAB_START)).toBe(false);
  });

  it('takes the shell tab as the tab on screen, which a reload kept', () => {
    const { mirror, needsNavigate } = shellTabAfterInfo(SHELL_TAB_START, { embedded: true, tab: 'dailies' });
    expect(mirror).toEqual({ known: true, embedded: true, tab: 'dailies', touched: false });
    expect(needsNavigate).toBe(false);
  });

  it('keeps a tab chosen before the answer, and has the shell switched to it', () => {
    const touched = shellTabAfterSwitch(SHELL_TAB_START, 'blocker');
    const { mirror, needsNavigate } = shellTabAfterInfo(touched, { embedded: true, tab: 'dailies' });
    expect(mirror).toEqual({ known: true, embedded: true, tab: 'blocker', touched: true });
    expect(needsNavigate).toBe(true);
    // The shell is already there: nothing to ask.
    expect(shellTabAfterInfo(touched, { embedded: true, tab: 'blocker' }).needsNavigate).toBe(false);
  });

  it('is the whole app when the shell says so, or cannot answer', () => {
    expect(shellTabAfterInfo(SHELL_TAB_START, { embedded: false, tab: 'settings' })).toEqual({
      mirror: { known: true, embedded: false, tab: 'tasks', touched: false },
      needsNavigate: false,
    });
    expect(shellTabUnanswered(SHELL_TAB_START)).toEqual({ known: true, embedded: false, tab: 'tasks', touched: false });
    expect(switchGoesToShell(shellTabUnanswered(SHELL_TAB_START))).toBe(false);
  });

  it('ignores a tab that is not one of the five', () => {
    const { mirror } = shellTabAfterInfo(SHELL_TAB_START, { embedded: true, tab: 'nope' as never });
    expect(mirror.tab).toBe('tasks');
  });

  it('a switch marks the tab as chosen, and a repeat changes nothing', () => {
    const once = shellTabAfterSwitch(started, 'habits');
    expect(once).toEqual({ ...started, tab: 'habits', touched: true });
    expect(shellTabAfterSwitch(once, 'habits')).toBe(once);
  });

  it('a tab asked for from the web goes to the shell only once it is around', () => {
    expect(switchGoesToShell(started)).toBe(true);
    expect(switchGoesToShell({ ...started, embedded: false })).toBe(false);
  });
});

describe('the mirror of the paywalls the native Tasks tab opens', () => {
  const opened = nativePaywallAfter(NATIVE_PAYWALL_START, { phase: 'open', source: 'locking', trigger: 'limit' }).mirror;

  it('is open from the event, with the request the dismiss-reason question needs', () => {
    expect(opened).toEqual({
      open: true,
      request: { source: 'locking', trigger: 'limit', throttled: 0, sessionViews: 0 },
    });
  });

  it('a close without buying decides the question, as the web paywall close does', () => {
    const step = nativePaywallAfter(opened, { phase: 'close', outcome: 'dismissed', via: 'without_locking' });
    expect(step.mirror).toEqual(NATIVE_PAYWALL_START);
    expect(step.dismissed).toEqual({
      request: opened.request,
      info: { via: 'without_locking', purchaseInFlight: false, purchasePending: false },
    });
    const closed = nativePaywallAfter(opened, { phase: 'close', outcome: 'dismissed', via: 'close', purchasePending: true });
    expect(closed.dismissed?.info).toEqual({ via: 'close', purchaseInFlight: false, purchasePending: true });
  });

  it('a purchase is no dismiss, and a cover that never appeared is no close', () => {
    expect(nativePaywallAfter(opened, { phase: 'close', outcome: 'converted' })).toEqual({ mirror: NATIVE_PAYWALL_START, dismissed: null });
    expect(nativePaywallAfter(opened, { phase: 'close', outcome: 'failed' })).toEqual({ mirror: NATIVE_PAYWALL_START, dismissed: null });
    // A close nothing opened: nothing is asked.
    expect(nativePaywallAfter(NATIVE_PAYWALL_START, { phase: 'close', outcome: 'dismissed', via: 'close' }).dismissed).toBeNull();
  });
});

describe('the sheets the web layer shows over its content', () => {
  const none: WebSheets = { intro: false, starter: false, dismissReason: false, paywall: false, relay: false };

  it('is none while nothing but the tabs is on screen: a toast or the celebration is not one', () => {
    // Those have no input here on purpose: the Tasks screen stays in front of them.
    expect(webHasSheet(none)).toBe(false);
  });

  it('is one for each of the sheets App.tsx renders at its own level', () => {
    // The intro, when the native onboarding cannot present.
    expect(webHasSheet({ ...none, intro: true })).toBe(true);
    // The starter questions, after an onboarding that ended without a first item.
    expect(webHasSheet({ ...none, starter: true })).toBe(true);
    // The dismiss-reason question, after a paywall the native Tasks tab opened.
    expect(webHasSheet({ ...none, dismissReason: true })).toBe(true);
    // The browser build's paywall.
    expect(webHasSheet({ ...none, paywall: true })).toBe(true);
    // The scanner or the stats a native Dailies or Habits tab asked for (P3-02).
    expect(webHasSheet({ ...none, relay: true })).toBe(true);
  });

  it('stays up until the last of two overlapping sheets is gone', () => {
    const both = { ...none, intro: true, dismissReason: true };
    expect(webHasSheet(both)).toBe(true);
    // One answered, one closed: still up, so the Tasks screen does not come back between two.
    expect(webHasSheet({ ...both, dismissReason: false })).toBe(true);
    expect(webHasSheet({ ...both, intro: false })).toBe(true);
    expect(webHasSheet(none)).toBe(false);
  });
});

describe('what the native tabs ask the web layer for', () => {
  it('reads the scanner requests, to register a code or to check a daily off with its code', () => {
    expect(parseRelayRequest({ id: 1, kind: 'scan', mode: 'register' })).toEqual({ id: 1, kind: 'scan', mode: 'register' });
    expect(parseRelayRequest({ id: 2, kind: 'scan', mode: 'verify', title: 'Brush', expectedCode: '123' }))
      .toEqual({ id: 2, kind: 'scan', mode: 'verify', title: 'Brush', expectedCode: '123' });
    // A check-off needs the code it checks against.
    expect(parseRelayRequest({ id: 3, kind: 'scan', mode: 'verify', title: 'Brush', expectedCode: '' })).toBeNull();
    expect(parseRelayRequest({ id: 3, kind: 'scan', mode: 'verify', title: 'Brush' })).toBeNull();
    expect(parseRelayRequest({ id: 3, kind: 'scan' })).toBeNull();
  });

  it('reads the stats and reminders requests', () => {
    expect(parseRelayRequest({ id: 4, kind: 'stats', itemId: 'd1', itemType: 'daily' })).toEqual({ id: 4, kind: 'stats', itemId: 'd1', itemType: 'daily' });
    expect(parseRelayRequest({ id: 5, kind: 'stats', itemId: 'h1', itemType: 'habit' })).toEqual({ id: 5, kind: 'stats', itemId: 'h1', itemType: 'habit' });
    expect(parseRelayRequest({ id: 6, kind: 'stats', itemId: 'x', itemType: 'task' })).toBeNull();
    expect(parseRelayRequest({ id: 7, kind: 'reminders' })).toEqual({ id: 7, kind: 'reminders' });
  });

  it('refuses what it does not know, and a request without an id', () => {
    expect(parseRelayRequest(null)).toBeNull();
    expect(parseRelayRequest('scan')).toBeNull();
    expect(parseRelayRequest({ kind: 'reminders' })).toBeNull();
    expect(parseRelayRequest({ id: 8, kind: 'camera' })).toBeNull();
  });

  it('brings the web view in front for the scanner and the stats, not for the reminders', () => {
    expect(relayIsSheet(null)).toBe(false);
    expect(relayIsSheet({ id: 1, kind: 'scan', mode: 'register' })).toBe(true);
    expect(relayIsSheet({ id: 4, kind: 'stats', itemId: 'd1', itemType: 'daily' })).toBe(true);
    expect(relayIsSheet({ id: 7, kind: 'reminders' })).toBe(false);
  });
});
