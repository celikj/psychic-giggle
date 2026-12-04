import { useEffect, useLayoutEffect, useRef, useState, type Dispatch, type SetStateAction } from 'react';
import { bootPageSession, getUiSlot, recordAction, setScreen, setUiSlot } from '../lib/pageSession';
import type { Screen, UiTab } from '../lib/webviewReload';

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

/**
 * The first-run intro's step, kept across a web view reload. A reload during
 * the Screen Time permission or app picker used to restart the intro from
 * its first slide. Replays from Settings start at the beginning and aren't
 * kept. Returns [step, setStep, resumed].
 */
export function useOnboardingStep(replay: boolean, lastStep: number): [number, Dispatch<SetStateAction<number>>, boolean] {
  const clamp = (n: number) => Math.min(Math.max(0, n), lastStep);
  const [resumedStep] = useState(() => (replay ? undefined : getUiSlot('onboardingStep')));
  const [step, setStep] = useState(() => clamp(resumedStep ?? 0));
  const touched = useRef(false);
  const seen = useRef(step);

  // The previous page's record may still be loading when the intro mounts.
  useEffect(() => {
    if (replay || resumedStep !== undefined) return;
    let cancelled = false;
    void bootPageSession().then(({ restore }) => {
      if (cancelled || touched.current || restore?.onboardingStep === undefined) return;
      const restored = clamp(restore.onboardingStep);
      seen.current = restored; // already stored: not a user change
      setStep(restored);
    });
    return () => { cancelled = true; };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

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

  return [step, setStep, resumedStep !== undefined];
}
