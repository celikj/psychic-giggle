/**
 * useWebFront over a stand-in bridge (P3-01b). The unit suite has no DOM
 * renderer, so React is a stand-in, as in useShellTab.test.ts: it keeps state
 * per hook slot across renders and hands the effects to the test to run. An
 * effect is handed over only when its dependencies changed, as React runs it.
 */
import { describe, it, expect, vi, beforeEach } from 'vitest';
import { webHasSheet } from '../lib/shellMirror';
import type { WebSheets } from '../lib/shellMirror';
import type { WebFrontDeps } from './useWebFront';

const h = vi.hoisted(() => ({
  cursor: 0,
  refs: [] as unknown[],
  effects: [] as Array<() => unknown>,
  deps: [] as Array<unknown[] | undefined>,
}));

vi.mock('react', () => ({
  useRef: (init: unknown) => {
    const i = h.cursor++;
    if (!(i in h.refs)) h.refs[i] = { current: init };
    return h.refs[i];
  },
  useEffect: (effect: () => unknown, deps: unknown[]) => {
    const i = h.cursor++;
    const before = h.deps[i];
    h.deps[i] = deps;
    // The first render, then only when a dependency changed.
    const changed = before === undefined || before.length !== deps.length
      || deps.some((value, index) => !Object.is(value, before[index]));
    if (changed) h.effects.push(effect);
  },
}));

vi.mock('@capacitor/core', () => ({
  Capacitor: { getPlatform: () => 'web' },
  registerPlugin: () => ({}),
}));

const { useWebFront } = await import('./useWebFront');

const none: WebSheets = { intro: false, starter: false, dismissReason: false, paywall: false, relay: false };

/** A page begins: the hook's slots are new, as on a fresh React root. */
function newPage() {
  h.cursor = 0;
  h.refs = [];
  h.effects = [];
  h.deps = [];
}

beforeEach(newPage);

/** One render of App.tsx's call, with the sheets the web layer has up. */
function render(deps: WebFrontDeps, sheets: WebSheets) {
  h.cursor = 0;
  useWebFront(webHasSheet(sheets), deps);
}

/** Runs the effects the render registered; returns what unmounts them. */
function mount(): () => void {
  const cleanups = h.effects.map(effect => effect());
  h.effects = [];
  return () => { for (const cleanup of cleanups) if (typeof cleanup === 'function') cleanup(); };
}

/** The shell as the hook reaches it: it records what it is told. */
function bridge() {
  const setWebFront = vi.fn(async (_front: boolean) => {});
  const deps: WebFrontDeps = { isNative: () => true, setWebFront };
  return { deps, setWebFront };
}

/** What the shell was told, in order. */
function said(b: ReturnType<typeof bridge>): boolean[] {
  return b.setWebFront.mock.calls.map(([front]) => front);
}

describe('useWebFront', () => {
  it('says nothing in the browser build: there is no shell', () => {
    const setWebFront = vi.fn(async (_front: boolean) => {});
    render({ isNative: () => false, setWebFront }, { ...none, intro: true });
    mount();
    expect(setWebFront).not.toHaveBeenCalled();
  });

  it('says at page start that no sheet is up, and once only', () => {
    const b = bridge();
    render(b.deps, none);
    mount();
    expect(said(b)).toEqual([false]);

    // A render that changes nothing says nothing more, on a tab switch too:
    // the hook knows no tab, and the tab does not change the answer.
    render(b.deps, none);
    mount();
    expect(said(b)).toEqual([false]);
  });

  it('says when a sheet comes up, and again when it is gone', () => {
    const b = bridge();
    render(b.deps, none);
    mount();
    render(b.deps, { ...none, dismissReason: true });
    mount();
    render(b.deps, none);
    mount();
    expect(said(b)).toEqual([false, true, false]);
  });

  it('does not let the Tasks screen back between two overlapping sheets', () => {
    const b = bridge();
    render(b.deps, none);
    mount();
    render(b.deps, { ...none, intro: true });
    mount();
    render(b.deps, { ...none, intro: true, starter: true });
    mount();
    // One gone, the other still up: the Tasks screen must not flash.
    render(b.deps, { ...none, starter: true });
    mount();
    render(b.deps, none);
    mount();
    expect(said(b)).toEqual([false, true, false]);
  });

  it('a reloaded page starts with no sheet up, whatever the last page had', () => {
    const b = bridge();
    render(b.deps, { ...none, dismissReason: true });
    mount();
    expect(said(b)).toEqual([true]);

    // The web view reloaded: a new page, whose first value goes out, so the
    // shell does not keep the sheet the last page had.
    newPage();
    render(b.deps, none);
    mount();
    expect(said(b)).toEqual([true, false]);
  });

  it('a sheet the new page brings back follows its first value', () => {
    const b = bridge();
    render(b.deps, { ...none, starter: true });
    mount();
    // The starter questions are put back after a reload (useSurviveReload).
    newPage();
    render(b.deps, none);
    mount();
    render(b.deps, { ...none, starter: true });
    mount();
    expect(said(b)).toEqual([true, false, true]);
  });

  it('takes the failure of a shell that could not take a value, and asks again on the next change', () => {
    const b = bridge();
    // A build without the method: the bridge hands back a rejected promise. The hook must
    // take that failure itself (a spy's own rejected promise would settle unnoticed).
    const refused = Promise.reject(new Error('not implemented'));
    const taken = vi.spyOn(refused, 'catch');
    b.setWebFront.mockImplementationOnce(() => refused);
    render(b.deps, { ...none, intro: true });
    mount();
    expect(taken).toHaveBeenCalledTimes(1);
    render(b.deps, none);
    mount();
    expect(said(b)).toEqual([true, false]);
  });
});
