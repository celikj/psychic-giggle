import { msg } from './lib/i18n';
import { useState, useEffect, useMemo, useRef } from 'react';
import { useStore } from './hooks/useStore';
import { useScreenTime } from './hooks/useScreenTime';
import { useNotifications } from './hooks/useNotifications';
import { usePersisted, savePersisted } from './hooks/usePersisted';
import { useSurviveReload } from './hooks/useSurviveReload';
import { reloadApp } from './lib/pageSession';
import { useMonetization } from './hooks/useMonetization';
import { useShieldSettings } from './hooks/useShieldSettings';
import { useShieldSnapshotSync } from './hooks/useShieldSnapshot';
import { useWidgetCompletion } from './hooks/useWidgetCompletion';
import { useOnboardingBridge } from './hooks/useOnboardingBridge';
import { EVERY_DAY } from './lib/templates';
import TasksView from './components/TasksView';
import DailiesView from './components/DailiesView';
import HabitsView from './components/HabitsView';
import BlockerView from './components/BlockerView';
import SettingsView from './components/SettingsView';
import BottomNav from './components/BottomNav';
import Onboarding, { type IntroResult } from './components/Onboarding';
import { Capacitor } from '@capacitor/core';
import { NativeOnboarding } from './native/onboarding';
import { onboardingCompletedProps, tryNowState } from './lib/firstSession';
import StarterSetup from './components/StarterSetup';
import BarcodeScanner from './components/BarcodeScanner';
import { useShellRelay } from './hooks/useShellRelay';
import PaywallView from './components/PaywallView';
import DismissReasonSheet from './components/DismissReasonSheet';
import { useDismissReason } from './hooks/useDismissReason';
import { useReviewPrompt } from './hooks/useReviewPrompt';
import { usePaywall, type ShowLimitPaywall } from './hooks/usePaywall';
import { useShellTab } from './hooks/useShellTab';
import { useNativePaywall } from './hooks/useNativePaywall';
import { useNativeWeeklyReport } from './hooks/useNativeWeeklyReport';
import { useWebFront } from './hooks/useWebFront';
import { relayIsSheet, webHasSheet } from './lib/shellMirror';
import { canOpenWeeklyReport, openWeeklyReport } from './lib/weeklyReportEntry';
import { useFirstUnlockOffer } from './hooks/useFirstUnlockOffer';
import { UNLOCK_CELEBRATION_MS } from './lib/paywallTiming';
import UndoToast from './components/UndoToast';
import StreakSavedToast from './components/StreakSavedToast';
import { hapticSuccess } from './lib/haptics';
import { telemetry } from './lib/telemetry';
import { revenueAttributes } from './lib/revenueAttributes';
import { APP_DISPLAY_NAME } from './lib/appName';
import { checkForExistingBackup, restoreBackup } from './lib/backup';
import { isFocusActive, computeActiveSchedules } from './lib/focusSessions';
import { shouldSyncNativeSchedules } from './lib/shieldSync';
import { computeFreezeInventory, describeAutoFreezes, planAutoFreezes } from './lib/streakInsurance';
import { itemsWrittenNatively } from './lib/itemWriter';
import { blockerDrivenNatively, forwardBlocker } from './lib/blockerWriter';
import { firstRunWrittenNatively } from './lib/firstRunWriter';

type Tab = 'tasks' | 'dailies' | 'habits' | 'blocker' | 'settings';

export default function App() {
  // Which tab is on screen. From P3-01b on a device it is the native shell's
  // (docs/research/native-tasks-plan.md, section 1): this is the web layer's
  // mirror, and a tab asked for below goes to the shell. In the browser build
  // it is the web's own state, as before.
  const shell = useShellTab();
  const activeTab: Tab = shell.mirror.tab;
  const setActiveTab = shell.setActiveTab;
  const store = useStore();
  const st = useScreenTime();
  const notif = useNotifications();
  const monetization = useMonetization();
  const shieldSettings = useShieldSettings();

  // P1-17: one optional "why not?" after a paywall close, once per install.
  const dismissReason = useDismissReason(monetization.isPremium);
  // The open paywall and the session's per-trigger throttle (P1-12). On a device the paywall is a
  // native cover (P2-05b) and this hook settles its resolution, the question included; in a browser
  // it renders PaywallView below, whose onClose runs the same question.
  const paywall = usePaywall({ onDismissed: (closing, info) => dismissReason.afterDismiss(closing, info) });
  const showLimitPaywall = (source: 'locking' | 'daily'): ShowLimitPaywall =>
    o => paywall.show({ source, trigger: o.trigger, withoutLocking: o.withoutLocking });
  // The paywalls the native Tasks tab opens itself (P3-01b) are told as events: the review prompt
  // knows one is open or was just closed, and the dismiss-reason question is decided as for ours.
  const nativePaywall = useNativePaywall((request, info) => dismissReason.afterDismiss(request, info));
  // The weekly report cover (P2-06b): the app shows it on day 7, and the Settings card opens it. The
  // review prompt keeps away from it as from a paywall (P1-17); it asks no question itself.
  const nativeReport = useNativeWeeklyReport();

  // On iOS native writes it (P3-02b, `firstRunWriter.ts`): this layer only reads it, to decide on the intro.
  const [onboarded, setOnboarded, onboardedReady] = usePersisted('tl_onboarded', false, { readOnly: firstRunWrittenNatively });
  const [showIntro, setShowIntro] = useState(false);
  /** The intro was re-opened from Settings — not a first run. */
  const [introReplay, setIntroReplay] = useState(false);
  // The native onboarding is on screen (P2-04b2; after a reload, read from
  // isPresented, P2-04b4): it holds back the first-unlock offer and the
  // review prompt as the React intro does.
  const [nativeOnboardingVisible, setNativeOnboardingVisible] = useState(false);
  /**
   * On iOS the native onboarding replaces the React intro (P2-04b4). The
   * React intro stays for the browser build (development, e2e) until P3-08,
   * and is the fallback if native can't present.
   */
  const nativeIntro = Capacitor.getPlatform() === 'ios';
  const openIntro = (replay: boolean) => {
    const react = () => { setIntroReplay(replay); setShowIntro(true); };
    if (!nativeIntro) return react();
    NativeOnboarding.present({ mode: replay ? 'replay' : 'first_run' })
      .then(r => { if (!r.presented) react(); })
      .catch(react);
  };
  // Decide once, the moment the real value loads — never flash the intro
  // for a returning user, or skip it for a new one, based on the default.
  useEffect(() => {
    if (!onboardedReady) return;
    // After a web view reload the native onboarding may still be on screen:
    // it stays, so no backup offer and no second start (P2-04b4).
    const onScreen = nativeIntro
      ? NativeOnboarding.isPresented().then(r => r.presented, () => false)
      : Promise.resolve(false);
    void onScreen.then(presented => {
      if (presented) {
        setNativeOnboardingVisible(true);
        return;
      }
      if (!onboarded) {
        checkForExistingBackup().then(backup => {
          if (backup) {
            if (window.confirm(msg('found.an.existing.backup.in.icloud.would', { appName: APP_DISPLAY_NAME }))) {
              restoreBackup(backup).then(() => {
                // Saved before reloading, not through setOnboarded: that
                // writes from an effect the reload could cut off, and the
                // next load then offered the same backup again (P1-13).
                void savePersisted('tl_onboarded', true).then(() => reloadApp('backup_restore'));
              }).catch(() => {
                // A failed restore used to leave a brand-new user with no
                // intro at all (and an unhandled rejection).
                window.alert(msg('that.backup.couldn.t.be.restored.so', { appName: APP_DISPLAY_NAME }));
                openIntro(false);
              });
              return;
            }
          }
          openIntro(false);
        });
      } else {
        setShowIntro(false);
      }
    });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [onboardedReady]);

  // Splash while the persisted stores hydrate, so nobody sees an empty
  // "no tasks yet" state (or the wrong onboarding decision) for a frame.
  // The shell's answer too (P3-01b): until a device's web view knows whether it is a tab of the
  // native shell, nothing is shown, so the web's own bar never flashes under the native one.
  const ready = store.ready && onboardedReady && monetization.isReady && shell.mirror.known;

  // Keep the OS shields in step with the app from anywhere in it —
  // completing the last task on the Tasks tab must unlock immediately, not
  // only once the Blocker tab is opened. The task lock, scheduled blocks and
  // focus sessions each have their own native store, so they're synced side
  // by side: a block that's active keeps apps blocked once tasks are done,
  // and a focus session no longer stops the task lock from syncing. An
  // active emergency pass pauses the task lock and blocks; when it expires
  // (the store ticks it down) this re-locks.
  const focusActive = isFocusActive(store.focusSession);
  const scheduleActive = computeActiveSchedules(store.scheduledBlocks).length > 0;
  // The native emergency-pass re-lock is armed once, where the pass is
  // started (BlockerView). It used to be re-armed here on every run of this
  // effect, and each call restarts the 15-minute DeviceActivity window from
  // "now" — so completing a task mid-pass, or any other dependency change,
  // pushed the force-quit-proof re-lock further out.
  // Not before the stored tasks, focus session, blocks and emergency pass
  // have loaded: judged on the empty defaults, a sync at launch would lift
  // (or, mid-pass, apply) shields for a moment. useScreenTime waits for the
  // stored switch the same way.
  // On iOS the native coordinator is the only one (P3-04b, step 5): it plans
  // the three stores from the store on every change, at every foreground and
  // at its clock's tick. This effect is the browser build's.
  useEffect(() => {
    if (!store.ready || !store.emergencyReady || blockerDrivenNatively) return;
    st.sync({
      tasksPending: !store.allLockingDone,
      scheduleActive,
      focusActive,
      emergencyActive: store.emergencyActive,
    });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [store.ready, store.emergencyReady, store.allLockingDone, store.emergencyActive, focusActive, scheduleActive, st.enabled, st.enabledReady, st.status.authorization, st.status.selectionCount, st.status.tasksBlocking, st.status.scheduleBlocking, st.status.focusBlocking]);

  // A focus session that runs out while the app is open stops its native
  // schedule and lifts the focus shield (the sync above would lift it too),
  // mirroring what the monitor extension does when it ends with the app
  // closed. The task lock and scheduled blocks keep their own shields.
  // On iOS the coordinator settles the end (P3-04b, step 5). The browser
  // build's.
  const prevFocusActive = useRef(focusActive);
  useEffect(() => {
    if (blockerDrivenNatively) return;
    const session = store.focusSession;
    if (prevFocusActive.current && !focusActive && session && !session.completed) {
      st.cancelFocus(session.id);
    }
    prevFocusActive.current = focusActive;
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [focusActive]);

  // Keep native scheduled-block DeviceActivity schedules in step with the
  // user's blocks, so they engage during their window even if TaskLock is
  // never opened. Not before the stored blocks have loaded: the empty
  // default used to unregister every block for a moment at each launch, and
  // the monitor reads those registrations to tell whether a block is running.
  // On iOS the native coordinator is the only one (P3-04b, step 4): it
  // registers the blocks from the store, with the midnight and timed
  // re-locks (the effect below). This effect is the browser build's.
  useEffect(() => {
    if (!store.ready || blockerDrivenNatively) return;
    st.updateScheduledBlocks(true, store.scheduledBlocks);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [store.ready, JSON.stringify(store.scheduledBlocks), st.status.authorization, st.status.selectionCount]);

  // Streak Insurance: reset freezes on a new month, auto-apply on day tick.
  // The day's freezes are announced once, briefly: they land at the first
  // open of a day and were otherwise invisible (P1-15).
  const [streakSaved, setStreakSaved] = useState<{ title: string; body: string } | null>(null);
  useEffect(() => {
    // On iOS the native freeze driver is the only one (P3-02): it writes the
    // freezes and the ledger, and shows the note. This effect is the browser build's.
    if (!ready || itemsWrittenNatively) return;

    const currentMonth = store.today.substring(0, 7);
    if (store.freezeMonth !== currentMonth) {
      // The reset lands on the next render; this effect re-runs on the
      // freezeMonth change and plans with the fresh inventory then.
      store.resetFreezesForNewMonth(currentMonth);
      return;
    }

    const inventory = computeFreezeInventory(monetization.isPremium, store.freezesUsed).remaining;
    const plan = planAutoFreezes(store.habits, store.dailies, store.today, inventory);
    for (const f of plan) {
      store.applyFreeze(f.type, f.id, f.date);
      store.incrementFreezesUsed();
    }
    if (plan.length > 0) {
      // The count is this month's: the month is stored with it, in case it was only the default.
      store.rememberFreezeMonth(currentMonth);
      // freezesUsed hasn't re-rendered yet, so count this batch in by hand.
      const leftAfter = computeFreezeInventory(monetization.isPremium, store.freezesUsed + plan.length).remaining;
      setStreakSaved(describeAutoFreezes(plan.length, leftAfter));
    }
    // isPremium too: subscriber status can land after launch (RevenueCat no
    // longer blocks it), and a re-run is safe — already-frozen days are skipped.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [ready, store.today, store.freezeMonth, monetization.isPremium]);

  // Tell the native layer which days (today or later) still have incomplete
  // locking to-dos or all-day locking dailies, so the midnight DeviceActivity
  // schedule can re-lock apps for a new day even if TaskLock is never opened.
  // Timed locking dailies get their own per-time schedule alongside it, so
  // e.g. a 9 PM lock still engages on time even if the app is never opened.
  const pendingLockDates = useMemo(
    () => store.getPendingLockDates(),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [store.tasks, store.dailies, store.today],
  );
  const pendingTimedLockDates = useMemo(
    () => store.getPendingTimedLockDates(),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [store.dailies, store.today],
  );
  // Same wait here: judged on the defaults (no items, switch off), this
  // wrote "blocking off, nothing pending" to the App Group and stopped the
  // midnight schedule at each launch until the real values loaded. It also
  // waits for a definite Screen Time answer, since native unregisters the
  // schedules without access and access can read "notDetermined" for a
  // moment at launch (shouldSyncNativeSchedules).
  // On iOS the native coordinator is the only one (P3-04b, step 4): it
  // computes the pending dates and registers all three families, with the
  // same gate. This effect is the browser build's.
  useEffect(() => {
    if (blockerDrivenNatively) return;
    if (!shouldSyncNativeSchedules({
      storeReady: store.ready,
      enabledReady: st.enabledReady,
      enabled: st.enabled,
      authorization: st.status.authorization,
    })) return;
    st.updateSchedule(pendingLockDates, pendingTimedLockDates);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [store.ready, st.enabledReady, pendingLockDates.join(','), JSON.stringify(pendingTimedLockDates), st.enabled, st.status.authorization, st.status.selectionCount]);

  // "Mark done" taps from the widgets (P1-05). They go through the store,
  // so the completion is recorded and the shield lifts as for any other.
  // The widgets redraw when the shield snapshot below is saved (native
  // updateShieldState reloads them), which also covers a routine finished
  // before its start time: that changes none of the widget state's values.
  // On iOS the native drain is the only one (P3-02): it takes the App Group queue, sends one
  // `widget_mark_done` per tap and lands on the tab. This hook is the browser build's (the e2e mock).
  const [widgetScanDailyId, setWidgetScanDailyId] = useState<string | null>(null);
  useWidgetCompletion({
    store,
    ready: ready && !itemsWrittenNatively,
    onApplied: ({ tab, scanDailyId }) => {
      setActiveTab(tab);
      setWidgetScanDailyId(scanDailyId ?? null);
    },
  });

  // Keep the home screen and Lock Screen widgets' snapshot of today's lock
  // state fresh. On iOS the native coordinator is the only one (P3-04b,
  // step 3): it writes the snapshot from the store, with the block screen's.
  // This effect is the browser build's.
  useEffect(() => {
    if (blockerDrivenNatively) return;
    st.updateWidgetState({
      date: store.today,
      lockingLeft: store.lockingLeft,
      allLockingDone: store.allLockingDone,
      hasLockingToday: store.hasLockingToday,
    });
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [store.today, store.lockingLeft, store.allLockingDone, store.hasLockingToday]);

  // The block screen's App Group snapshot: why apps are locked, what's left,
  // the streak and the Premium look, for the ShieldConfig extension.
  useShieldSnapshotSync(store, monetization.isPremium, shieldSettings.prefs, ready && shieldSettings.ready);

  // Reminders: a heads-up before each timed locking daily starts gating, a
  // one-shot nudge tonight if something is still locking apps by evening, and
  // an "apps locked again" note when an emergency pass runs out.
  useEffect(() => {
    notif.resync(store.dailies, !store.allLockingDone, store.emergencyPassExpiresAt);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [store.dailies, store.allLockingDone, store.emergencyPassExpiresAt, notif.enabled, notif.permission]);

  // First-run routine builder: right after the intro closes, ask a few
  // questions and turn the answers into starter dailies. Shown once, and only
  // when there's nothing set up yet (a restored backup shouldn't see it).
  // On iOS the builder is native (P3-02b), and so is the writer of `tl_starter_done`: this is the browser build's.
  const [starterDone, setStarterDone] = usePersisted('tl_starter_done', false, { readOnly: firstRunWrittenNatively });
  const [showStarter, setShowStarter] = useState(false);

  // P1-17: the App Store review prompt, only at a positive moment (the day's
  // unlock) and never right after the paywall (the web's, a native one, or the
  // weekly report cover, P2-06b), onboarding,
  // an error or with a shield up. Rules in src/lib/reviewPrompt.ts.
  const review = useReviewPrompt({
    paywallOpen: paywall.current !== null || nativePaywall.open || nativeReport.open || dismissReason.asking !== null,
    paywallClosedAt: paywall.closedAt(),
    onboardingVisible: showIntro || showStarter || nativeOnboardingVisible,
    shieldOn: !store.allLockingDone || scheduleActive || focusActive
      || st.status.tasksBlocking || st.status.scheduleBlocking || st.status.focusBlocking,
    allLockingDone: store.allLockingDone,
    today: store.today,
  });

  // Unlock celebration, shown wherever the last locking item is completed.
  const [celebrated, setCelebrated] = useState(false);
  const prevDone = useRef(store.allLockingDone);
  const hadLocking = store.hasLockingToday;
  useEffect(() => {
    if (!prevDone.current && store.allLockingDone && hadLocking) {
      hapticSuccess();
      setCelebrated(true);
      review.noteUnlock();
    } else if (!store.allLockingDone) {
      // Unchecked again right away: drop the "unlocked" message at once.
      setCelebrated(false);
    }
    prevDone.current = store.allLockingDone;
  }, [store.allLockingDone, hadLocking]);
  // Hide timer in its own effect. It used to be cleaned up by the effect
  // above, so unchecking the item within 3 seconds cancelled the timer and
  // left the overlay on screen until the next completion.
  useEffect(() => {
    if (!celebrated) return;
    const id = setTimeout(() => setCelebrated(false), UNLOCK_CELEBRATION_MS);
    return () => clearTimeout(id);
  }, [celebrated]);


  // Premium is offered proactively once, right after the first unlock (D11),
  // not at the end of first-run setup, before the app has done anything.
  // On iOS the watch is native (P3-02b, `FirstUnlockWatch`): the hook does nothing there.
  useFirstUnlockOffer({
    ready,
    tasks: store.tasks,
    dailies: store.dailies,
    today: store.today,
    allLockingDone: store.allLockingDone,
    isNativeIOS: st.isNativeIOS,
    status: st.status,
    isPremium: monetization.isPremium,
    onboardingVisible: showIntro || showStarter || nativeOnboardingVisible,
    offer: () => paywall.show({ source: 'first_unlock', trigger: 'proactive' }),
  });

  const finishIntro = (result?: IntroResult) => {
    setShowIntro(false);
    if (introReplay) {
      setIntroReplay(false);
      return;
    }
    void completeFirstRun(result ?? { firstItem: 'none', tryNow: 'unavailable' });
  };

  /** A first run's end, from the React intro or the native onboarding (P2-04b2). */
  /** Resolves once the RevenueCat milestones are recorded (the native finish replies after it). */
  const completeFirstRun = (r: IntroResult): Promise<void> => {
    if (firstRunWrittenNatively) {
      // On iOS only the React intro's fallback comes here (P3-02b): native carries the end out, as for its own
      // onboarding, and this layer records the milestones it still writes (`tl_rc_attributes`).
      const milestones = revenueAttributes.setOnce({ tl_onboarding: 'completed', tl_first_item: r.firstItem, tl_try_now: r.tryNow });
      const ended = NativeOnboarding.complete({
        firstItem: r.firstItem, tryNow: r.tryNow, ...(r.firstItemKind ? { firstItemKind: r.firstItemKind } : {}),
      }).catch(() => undefined);
      return Promise.all([milestones, ended]).then(() => undefined);
    }
    telemetry.track('onboarding_completed', {
      screen_time: st.status.authorization,
      apps_selected: st.status.selectionCount > 0,
      blocking_on: st.enabled,
      ...onboardingCompletedProps(r),
    });
    // RevenueCat milestones (P1-17), the same values as the event above.
    const milestones = revenueAttributes.setOnce({ tl_onboarding: 'completed', tl_first_item: r.firstItem, tl_try_now: r.tryNow });
    setOnboarded?.(true);
    // P1-14: with a first item of their own, land on it: one next action,
    // not the routine builder's list. Without one, the builder stays the way
    // to a first routine.
    if (r.firstItemKind) {
      setStarterDone?.(true);
      setActiveTab(r.firstItemKind === 'daily' ? 'dailies' : 'tasks');
    } else if (!starterDone && store.dailies.length === 0) {
      setShowStarter(true);
    }
    return milestones;
  };

  // The native onboarding's writes, carried out here so every key keeps
  // this layer as its only writer (P2-04b2, plan "One writer per key"). Its end
  // is native's from P3-02b, but for the milestones (`tl_rc_attributes`).
  // On iOS the Blocker keys are native's from P3-04b: the three handlers below
  // keep their contract with the native onboarding and forward to the Blocker
  // bridge, deciding nothing (`forwardBlocker`, as `forwardItemAction` does
  // for the first item), and this layer writes nothing and sends nothing for
  // them there.
  // Read by the bridge after an await: a message can come before React has
  // re-rendered with a change the previous one made (a new item, blocking on).
  const bridgeLive = useRef({ enabled: st.enabled, focusSession: store.focusSession, allLockingDone: store.allLockingDone });
  bridgeLive.current = { enabled: st.enabled, focusSession: store.focusSession, allLockingDone: store.allLockingDone };

  useOnboardingBridge({
    setVisible: setNativeOnboardingVisible,
    recordSkip: () => revenueAttributes.setOnce({ tl_onboarding: 'skipped' }),
    itemExists: id => store.tasks.some(t => t.id === id) || store.dailies.some(d => d.id === id),
    createItem: item => {
      const meta = { source: item.origin === 'suggestion' ? 'chip' as const : 'form' as const, userSet: true, id: item.id };
      if (item.kind === 'task') store.addTask(item.title, 'medium', true, meta);
      else store.addDaily({ title: item.title, emoji: '🎯', targetDays: EVERY_DAY, time: item.time, isLocking: true }, meta);
    },
    focusActive: () => isFocusActive(store.focusSession),
    // React's Try Now start (Onboarding.tsx): the session, then the shield.
    startFocus: async minutes => {
      // On iOS native writes the session and starts the shield (P3-04b); its answer is the reply the native onboarding waits for.
      if (blockerDrivenNatively) return (await forwardBlocker({ kind: 'start_focus', minutes, tryNow: true }))?.started === true;
      const s = store.startFocus(minutes, 'try_now');
      const ok = await st.startFocus(s.id, s.endsAt, { tryNow: true });
      if (!ok) store.cancelFocus('start_failed');
      return ok;
    },
    endFocus: async () => {
      if (blockerDrivenNatively) { await forwardBlocker({ kind: 'cancel_focus', reason: 'cancelled' }); return; }
      const s = store.focusSession;
      if (s) await st.cancelFocus(s.id);
      store.cancelFocus();
    },
    tryNowState: async () => {
      // The native picker changed the selection outside this layer: read it again.
      const fresh = await st.refresh();
      // One more task turn, so the render that follows the last change has run.
      await new Promise(resolve => setTimeout(resolve, 0));
      const live = bridgeLive.current;
      return tryNowState({
        isNativeIOS: st.isNativeIOS,
        authorization: fresh?.authorization ?? st.status.authorization,
        selectionCount: fresh?.selectionCount ?? st.status.selectionCount,
        enabled: live.enabled,
        focusActive: isFocusActive(live.focusSession),
        lockingNow: !live.allLockingDone,
      });
    },
    focusEndsAt: () => {
      const s = bridgeLive.current.focusSession;
      return s && isFocusActive(s) ? Date.parse(s.endsAt) : undefined;
    },
    // React's chooseApps rule (useScreenTime.ts): the first selection turns blocking on. On iOS the Blocker bridge applies the rule from the stored switch (P3-04b): the two values the native onboarding sent, and no decision here.
    appsChosen: async (count, hadSelection) => {
      if (blockerDrivenNatively) {
        await forwardBlocker({ kind: 'apps_chosen', count, hadSelection });
        await st.refresh();
        return;
      }
      if (count > 0 && !hadSelection && !bridgeLive.current.enabled) await st.setEnabled(true, 'auto');
      await st.refresh();
    },
    recordMilestones: r => revenueAttributes.setOnce({ tl_onboarding: 'completed', tl_first_item: r.firstItem, tl_try_now: r.tryNow }),
  }, store.ready && onboardedReady && st.enabledReady);

  // Smart landing tab: the starter flow's addDaily calls are async state
  // updates, so `store.dueDailies` isn't updated yet inside finishStarter
  // itself — a one-shot flag lets an effect make the call once those
  // dailies have actually landed in the store.
  const [justFinishedStarter, setJustFinishedStarter] = useState(false);

  const finishStarter = () => {
    setStarterDone?.(true);
    setShowStarter(false);
    setJustFinishedStarter(true);
  };

  useEffect(() => {
    if (!justFinishedStarter) return;
    setJustFinishedStarter(false);
    // The starter flow just filled Dailies while To-Dos is still empty —
    // land where the new routine actually is, not on an empty list.
    if (store.dueDailies.length > 0 && store.todayTasks.length === 0) {
      setActiveTab('dailies');
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [justFinishedStarter]);

  // Web view reloads (P1-13): keep the tab and the starter questions across
  // one, and leave breadcrumbs for the reload report.
  useSurviveReload({
    // The native builder survives a reload by itself (P3-02b): nothing to put back on iOS.
    ready, activeTab, setActiveTab, showIntro, showStarter, setShowStarter: firstRunWrittenNatively ? () => undefined : setShowStarter, starterDone,
    lockingLeft: store.lockingLeft, allLockingDone: store.allLockingDone,
  });

  // What the native Dailies and Habits tabs (P3-02) ask this layer for while it owns it: the barcode
  // scanner and turning the reminders on from their prompt (until P3-06). An item's stats are native from P3-03 on.
  const relay = useShellRelay(() => { void notif.setEnabled(true, 'prompt'); });

  // The sheets shown here above every tab, none of them a tab's content: the React intro, the starter
  // questions, the dismiss-reason question (and the browser build's paywall), and what a native tab
  // asked for. On a device the native tabs cover the web view (P3-01b, P3-02), so the shell is told
  // while one is up and shows the web view in their place. Toasts and the celebration are not among
  // them: the native screen stays in front. Each flag is the condition its sheet renders under below,
  // so the web view never comes in front with nothing in it (review 6211264528).
  const dismissReasonShown = dismissReason.asking !== null && !paywall.current && !monetization.isPremium;
  useWebFront(webHasSheet({
    intro: showIntro,
    starter: showStarter && !showIntro,
    dismissReason: dismissReasonShown,
    paywall: paywall.current !== null && !paywall.isNative,
    relay: relayIsSheet(relay.request),
  }));

  if (!ready) {
    return <div className="min-h-screen max-w-md mx-auto" style={{ background: '#0a0a0f' }} />;
  }

  return (
    <div
      className="max-w-md md:max-w-2xl lg:max-w-3xl mx-auto relative overflow-hidden animate-slide-up flex flex-col"
      style={{ background: '#0a0a0f', height: '100dvh' }}
    >
      {showIntro && <Onboarding st={st} store={store} replay={introReplay} onDone={finishIntro} />}
      {showStarter && !showIntro && <StarterSetup store={store} isPremium={monetization.isPremium} onDone={finishStarter} />}

      {celebrated && (
        <div className="fixed inset-0 z-50 flex items-center justify-center pointer-events-none">
          <div className="bg-green-500/20 border border-green-400/40 backdrop-blur-xl rounded-3xl px-10 py-8 text-center animate-celebrate">
            <div className="text-6xl mb-3">🎉</div>
            <p className="text-white font-bold text-xl">{msg('apps.unlocked')}</p>
            <p className="text-green-300/70 text-sm mt-1">{msg('all.locking.tasks.done')}</p>
          </div>
        </div>
      )}

      {/* The browser build's paywall (P2-05b: on a device the cover is native, and the hook settles it). */}
      {paywall.current && !paywall.isNative && (
        <PaywallView
          monetization={monetization}
          request={paywall.current}
          onClose={(outcome, info) => {
            const closing = paywall.current;
            paywall.close(outcome);
            if (closing && outcome === 'dismissed' && info) {
              dismissReason.afterDismiss(closing, {
                ...info,
                // Also the hook's own view, in case the paywall's lagged a render.
                purchaseInFlight: info.purchaseInFlight || monetization.purchasing || monetization.restoring,
              });
            }
          }}
        />
      )}

      {dismissReasonShown && <DismissReasonSheet onAnswer={dismissReason.answer} />}

      {/* What a native tab asked for (P3-02): the web view is in front of it while one is up. */}
      {relay.request?.kind === 'scan' && (
        <BarcodeScanner
          title={relay.request.mode === 'register' ? msg('register.a.barcode') : msg('verify', { title: relay.request.title })}
          subtitle={relay.request.mode === 'register'
            ? msg('scan.the.barcode.on.the.item.tied')
            : msg('scan.the.registered.barcode.to.prove.you')}
          expectedCode={relay.request.mode === 'verify' ? relay.request.expectedCode : undefined}
          onResult={code => relay.finish(code)}
          onClose={() => relay.finish()}
        />
      )}

      {store.pendingDeletes.map((pd, index) => {
        if (index !== store.pendingDeletes.length - 1) return null;
        return (
          <UndoToast
            key={pd.item.id}
            message={msg('deleted', { value: pd.item.title || msg('untitled.item') })}
            onUndo={() => store.undoDelete(pd.item)}
            onDismiss={() => store.commitDelete(pd.item.id)}
          />
        );
      })}

      {streakSaved && (
        <StreakSavedToast
          title={streakSaved.title}
          body={streakSaved.body}
          onDismiss={() => setStreakSaved(null)}
        />
      )}

      <div className="flex-1 overflow-y-auto min-h-0">
        {/* On a device the Tasks tab is the native screen in front of the web view (P3-01b): the React one is the browser build's until P3-08 removes it. */}
        {activeTab === 'tasks' && !shell.mirror.embedded && <TasksView store={store} monetization={monetization} st={st} onShowPaywall={showLimitPaywall('locking')} onOpenBlocker={() => setActiveTab('blocker')} onOpenStats={() => setActiveTab('settings')} />}
        {/* On a device the Dailies and Habits tabs are native screens too (P3-02): the React ones are the browser build's until P3-08. */}
        {activeTab === 'dailies' && !shell.mirror.embedded && <DailiesView store={store} monetization={monetization} notif={notif} onShowPaywall={showLimitPaywall('daily')} onSeeStatsPremium={() => paywall.show({ source: 'stats', trigger: 'user', itemType: 'daily' })}
          scanDailyId={widgetScanDailyId}
          onScanHandled={() => setWidgetScanDailyId(null)}
        />}
        {activeTab === 'habits' && !shell.mirror.embedded && <HabitsView store={store} monetization={monetization} onSeeStatsPremium={() => paywall.show({ source: 'stats', trigger: 'user', itemType: 'habit' })} />}
        {/* The Blocker tab is native on a device (P3-04b): the shell shows its screen; the web layer's tab is the browser build's. */}
        {activeTab === 'blocker' && !shell.mirror.embedded && <BlockerView store={store} st={st} />}
        {activeTab === 'settings' && <SettingsView store={store} notif={notif} monetization={monetization} shield={shieldSettings} onShowIntro={() => openIntro(true)} onShowPaywall={() => paywall.show({ source: 'settings', trigger: 'user' })} onOpenWeeklyReport={canOpenWeeklyReport(st.isNativeIOS) ? openWeeklyReport : undefined} />}
      </div>
      {/* In the native shell (P3-01b) the bar is native: this one would be a second bar. */}
      {!shell.mirror.embedded && (
        <BottomNav
          activeTab={activeTab}
          setActiveTab={setActiveTab}
          allLockingDone={store.allLockingDone}
          lockingLeft={store.lockingLeft}
          locale={store.locale}
        />
      )}
    </div>
  );
}
