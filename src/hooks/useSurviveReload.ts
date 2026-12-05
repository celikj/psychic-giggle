import { useCallback, useEffect, useLayoutEffect, useRef, useState, type Dispatch, type SetStateAction } from 'react';
import { bootPageSession, getUiSlot, recordAction, setScreen, setUiSlot } from '../lib/pageSession';
import type { FirstRunRecord, Screen, UiTab } from '../lib/webviewReload';

interface AppUi {
  /** The app has loaded its stored state and shows real content. */
  ready: boolean;
  activeTab: UiTab;
  setActiveTab: (tab: UiTab) => void;
  showIntro: boolean;
  showStarter: boolean;
  setShowStarter: (open: boolean) => void;
  starterDone: boolean;
  lockingLeft: number;
  allLockingDone: boolean;
}

/**
 * Keeps the app's place across a web view reload (roadmap P1-13): puts the
 * tab and the first-run starter questions back when the previous page went
 * away moments ago, and leaves breadcrumbs (enums only) for the reload
 * report. The intro's step is kept by useOnboardingStep below.
 */
export function useSurviveReload(app: AppUi) {
  const latest = useRef(app);
  latest.current = app;
  const tabTouched = useRef(false);

  useEffect(() => {
    let cancelled = false;
    void bootPageSession().then(({ restore }) => {
      if (cancelled || !restore) return;
      const a = latest.current;
      if (restore.tab && !tabTouched.current) a.setActiveTab(restore.tab);
      if (restore.starterOpen && !a.starterDone && !a.showStarter) a.setShowStarter(true);
    });
    return () => { cancelled = true; };
  }, []);

  const seenTab = useRef(app.activeTab);
  useEffect(() => {
    if (seenTab.current === app.activeTab) return;
    seenTab.current = app.activeTab;
    // A restored tab is already the stored value, so it isn't a change.
    if (setUiSlot('tab', app.activeTab)) {
      tabTouched.current = true;
      recordAction('tab_change');
    }
  }, [app.activeTab]);

  const seenStarter = useRef(app.showStarter);
  useEffect(() => {
    if (seenStarter.current === app.showStarter) return;
    seenStarter.current = app.showStarter;
    if (setUiSlot('starterOpen', app.showStarter)) recordAction(app.showStarter ? 'starter_open' : 'starter_closed');
  }, [app.showStarter]);

  const screen: Screen = app.showIntro ? 'onboarding' : app.showStarter ? 'starter' : app.activeTab;
  useEffect(() => {
    if (app.ready) setScreen(screen);
  }, [app.ready, screen]);

  // A layout effect, so the breadcrumb is written before the passive effects
  // of the same render send the shield, schedule and widget updates to native.
  const seenLeft = useRef<number | null>(null);
  useLayoutEffect(() => {
    if (!app.ready) return;
    const prev = seenLeft.current;
    seenLeft.current = app.lockingLeft;
    if (prev === null || prev === app.lockingLeft) return;
    if (app.lockingLeft > prev) recordAction('locking_added');
    else recordAction(app.allLockingDone ? 'unlock' : 'locking_tick');
  }, [app.ready, app.lockingLeft, app.allLockingDone]);
}

/** The intro is held back at most this long for the restore decision (see useOnboardingStep). */
const SETTLE_TIMEOUT_MS = 500;

/**
 * The first-run intro's step, kept across a web view reload. A reload during
 * the Screen Time permission or app picker used to restart the intro from
 * its first slide. Replays from Settings start at the beginning and aren't
 * kept. Returns [step, setStep, resumed, settled]: `resumed` is true when
 * this intro continues the previous page's, and `settled` is true once that
 * is known. The record can still be loading when the intro mounts (on device
 * the reads that show the intro are answered before the ones bootPageSession
 * makes), so the intro's first events wait for `settled`.
 */
export function useOnboardingStep(
  replay: boolean,
  lastStep: number,
): [number, Dispatch<SetStateAction<number>>, boolean, boolean] {
  const clamp = (n: number) => Math.min(Math.max(0, n), lastStep);
  const [resumedStep] = useState(() => (replay ? undefined : getUiSlot('onboardingStep')));
  const [step, setStep] = useState(() => clamp(resumedStep ?? 0));
  const [resumed, setResumed] = useState(resumedStep !== undefined);
  const [settled, setSettled] = useState(replay || resumedStep !== undefined);
  const touched = useRef(false);
  const seen = useRef(step);

  useEffect(() => {
    if (replay || settled) return;
    let cancelled = false;
    void bootPageSession().then(({ restore }) => {
      if (cancelled) return;
      const restored = restore?.onboardingStep;
      if (restored !== undefined) {
        setResumed(true);
        // Already stored, so not a user change, unless the user moved on first.
        if (!touched.current) {
          seen.current = clamp(restored);
          setStep(clamp(restored));
        }
      }
      setSettled(true);
    });
    return () => { cancelled = true; };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  // The intro is shown whatever happens: if the record can't be read in time
  // (a failing bridge), it starts from the first slide as before.
  useEffect(() => {
    if (settled) return;
    const timer = setTimeout(() => setSettled(true), SETTLE_TIMEOUT_MS);
    return () => clearTimeout(timer);
  }, [settled]);

  useEffect(() => {
    if (replay || seen.current === step) return;
    seen.current = step;
    touched.current = true;
    if (setUiSlot('onboardingStep', step)) recordAction('onboarding_step');
  }, [step, replay]);

  // Once the intro closes there is nothing to resume.
  useEffect(() => () => {
    if (!replay) setUiSlot('onboardingStep', undefined);
  }, [replay]);

  return [step, setStep, resumed, settled];
}

/**
 * What the first-run intro produced so far (P1-14), kept across a web view
 * reload like its step (useOnboardingStep): a reload on the try-now step,
 * right after the first item set a shield, used to forget the item, so the
 * intro reported no first item and opened the routine builder. Not kept for
 * a replay. Returns [record, update, settled, read]: `read` gives the record
 * with every update so far, for a handler that updates and finishes at once.
 */
export function useFirstRunRecord(
  replay: boolean,
): [FirstRunRecord, (patch: Partial<FirstRunRecord>) => void, boolean, () => FirstRunRecord] {
  const [initial] = useState(() => (replay ? undefined : getUiSlot('firstRun')));
  const [record, setRecord] = useState<FirstRunRecord>(initial ?? { firstItem: 'none' });
  const [settled, setSettled] = useState(replay || initial !== undefined);
  const latest = useRef(record);
  latest.current = record;
  const touched = useRef(false);

  useEffect(() => {
    if (replay || settled) return;
    let cancelled = false;
    void bootPageSession().then(({ restore }) => {
      if (cancelled) return;
      const restored = restore?.firstRun;
      if (restored && !touched.current) {
        latest.current = restored;
        setRecord(restored);
      }
      setSettled(true);
    });
    return () => { cancelled = true; };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  useEffect(() => {
    if (settled) return;
    const timer = setTimeout(() => setSettled(true), SETTLE_TIMEOUT_MS);
    return () => clearTimeout(timer);
  }, [settled]);

  const update = useCallback((patch: Partial<FirstRunRecord>) => {
    const next = { ...latest.current, ...patch };
    if (next.firstItem === 'none') delete next.firstItemKind;
    latest.current = next;
    touched.current = true;
    setRecord(next);
    if (!replay) setUiSlot('firstRun', next);
  }, [replay]);

  useEffect(() => () => {
    if (!replay) setUiSlot('firstRun', undefined);
  }, [replay]);

  const read = useCallback(() => latest.current, []);

  return [record, update, settled, read];
}
