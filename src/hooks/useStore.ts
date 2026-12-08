import { useState, useEffect, useCallback, useRef } from 'react';
import type { Task, Habit, Daily, Priority } from '../types';
import { noteFirstLocking } from '../lib/firstSession';
import { telemetry } from '../lib/telemetry';
import { bucketForegroundTime, bucketSmallCount } from '../lib/telemetryBuckets';
import { localToday } from '../lib/date';
import { uid } from '../lib/id';
import { usePersisted } from './usePersisted';
import type { FocusSession, ScheduledBlock } from '../lib/focusSessions';
import { createFocusSession, computeActiveSchedules } from '../lib/focusSessions';
import {
  minutesOfDay,
  computeLockState,
  computeCompletedDates,
  computeDailyStreak,
  computeHabitStreak,
  computePendingLockDates,
  computePendingTimedLockDates,
  computeLast7Days,
  computeOverdueTasks,
  computeWeeklyStats,
  computeStrictState,
  reorderByIds,
} from '../lib/storeLogic';
import { autoBackupToDocuments } from '../lib/backup';
import { getDeviceLocale } from '../lib/i18n';
import { forwardTaskAction, tasksWrittenNatively } from '../lib/taskWriter';
import { forwardItemAction, itemsWrittenNatively } from '../lib/itemWriter';
import { blockerDrivenNatively, forwardBlocker } from '../lib/blockerWriter';

// 15 minutes is the floor DeviceActivity allows for a scheduled interval, so
// at this length the native re-lock enforces even if the app is force-quit.
const EMERGENCY_PASS_MINUTES = 15;

interface EmergencyPass {
  /** Local date the pass was used — it's one per day. */
  date: string;
  /** Epoch ms when the shield comes back. */
  expiresAt: number;
}

/**
 * Where a new item came from, reported as `source` on `addTask`/`addDaily`
 * and `first_block_created`: the first-run routine builder, a quick-start
 * suggestion chip, or the add form (typed by the user).
 */
export type ItemSource = 'builder' | 'chip' | 'form';

export interface AddMeta {
  source: ItemSource;
  /**
   * False when the item is a default the user didn't touch (a builder row
   * left preselected as it was), so analyses can exclude defaults. True for
   * anything the user picked, changed or typed.
   */
  userSet: boolean;
  /**
   * The new item's id, when the caller chose it: the native onboarding does,
   * so a create it asks for again after a web view reload is recognised
   * (P2-04b2). Otherwise a fresh one.
   */
  id?: string;
}

const FORM: AddMeta = { source: 'form', userSet: true };

/**
 * Which focus session this build reported as started, and whether its end
 * was reported yet (`tl_focus_telemetry`, telemetry only, optional). A
 * session started by an older build has no marker and never reports an end.
 */
interface FocusTelemetryMarker {
  id: string;
  ended: boolean;
}

/*
 * Telemetry rule for this hook: never call telemetry.track() inside a state
 * updater function (`setX(prev => …)`). React may run an updater twice
 * (StrictMode, or a re-render that rebases queued updates), which sent
 * events twice. Each action reads the before-state from `latest` (the state
 * of the last render, i.e. what the user acted on), decides its events,
 * tracks them once, and only then queues a pure updater.
 * src/hooks/useStore.test.ts runs every updater twice to hold this.
 *
 * `tl_tasks` has one writer (P3-01b; src/lib/taskWriter.ts): this hook in the
 * browser build, native code on iOS. There each task action below hands its
 * `TaskAction` over first (`forwardTaskAction`) and stops: it writes nothing
 * and sends no event, because native sends the events of what it applied.
 * The list is read-only here on iOS and updates through the Store change
 * event. Every caller keeps working: the Tasks tab, the React intro, the
 * onboarding bridge and the widget drain read the list later.
 *
 * `tl_dailies`, `tl_habits` and `tl_emergency_pass` follow the same rule
 * since P3-02 (src/lib/itemWriter.ts): on iOS the daily and habit actions
 * and `startEmergencyPass` hand their request over (`forwardItemAction`) and
 * stop. `tl_freezes_used` and `tl_freeze_month` are read-only there too:
 * the native freeze driver is their only writer, and App.tsx's freeze effect
 * does not run on iOS.
 */


export function useStore() {
  const [today, setToday] = useState(localToday);
  const [nowMinutes, setNowMinutes] = useState(() => minutesOfDay(new Date()));

  // Roll "today" over at midnight and tick the clock while the app stays
  // open, re-checking on foreground. This is what re-arms the blocker for a
  // new day and triggers timed dailies at their start time.
  useEffect(() => {
    const check = () => {
      setToday(prev => {
        const now = localToday();
        return now === prev ? prev : now;
      });
      setNowMinutes(prev => {
        const now = minutesOfDay(new Date());
        return now === prev ? prev : now;
      });
    };
    const id = setInterval(check, 30_000);
    document.addEventListener('visibilitychange', check);
    return () => {
      clearInterval(id);
      document.removeEventListener('visibilitychange', check);
    };
  }, []);

  // Read-only where native writes `tl_tasks` (P3-01b): no setter there.
  const [tasks, setTasks, tasksReady] = usePersisted<Task[]>('tl_tasks', [], { readOnly: tasksWrittenNatively });
  // Read-only where native writes them (P3-02): no setter there.
  const [habits, setHabits, habitsReady] = usePersisted<Habit[]>('tl_habits', [], { readOnly: itemsWrittenNatively });
  const [dailies, setDailies, dailiesReady] = usePersisted<Daily[]>('tl_dailies', [], { readOnly: itemsWrittenNatively });

  const [freezesUsed, setFreezesUsed, freezesReady] = usePersisted<number>('tl_freezes_used', 0, { readOnly: itemsWrittenNatively });
  const [freezeMonth, setFreezeMonth, freezeMonthReady] = usePersisted<string>('tl_freeze_month', today.substring(0, 7), { readOnly: itemsWrittenNatively });
  
  // Read-only where native writes them (P3-04b): no setter there.
  const [focusSession, setFocusSession, focusReady] = usePersisted<FocusSession | null>('tl_focus', null, { readOnly: blockerDrivenNatively });
  const [scheduledBlocks, setScheduledBlocks, blocksReady] = usePersisted<ScheduledBlock[]>('tl_schedules', [], { readOnly: blockerDrivenNatively });
  const [lastBackup, setLastBackup, backupReady] = usePersisted<string | null>('tl_last_backup', null);

  /** True once tasks/habits/dailies have loaded from disk — gate rendering on this to avoid a flash of the empty default before real data arrives. */
  // freezeMonth included: the streak-insurance pass compares it against the
  // current month, and judging the default before the stored value loads
  // could skip a monthly reset or plan with a stale inventory.
  const ready = tasksReady && habitsReady && dailiesReady && freezesReady && freezeMonthReady && focusReady && blocksReady && backupReady;

  // Read-only where native writes them (P3-04b): the Blocker tab's switches and the session's end report are native's there.
  const [strictEnabled, setStrictEnabledPersisted] = usePersisted<boolean>('tl_strict', false, { readOnly: blockerDrivenNatively });
  const [focusMarker, setFocusMarker, focusMarkerReady] = usePersisted<FocusTelemetryMarker | null>('tl_focus_telemetry', null, { readOnly: blockerDrivenNatively });

  // The state the user is acting on, for deciding events outside updaters.
  const latest = useRef({ tasks, habits, dailies, focusSession, scheduledBlocks, strictEnabled });
  latest.current = { tasks, habits, dailies, focusSession, scheduledBlocks, strictEnabled };

  // Activation-funnel milestone — fires once per install, whichever kind of
  // locking item (to-do or daily) is created first.
  const trackFirstLocking = useCallback((type: 'task' | 'daily', meta: AddMeta) => {
    // first_shield_applied's `user_set` (P1-14) is this item's, kept only
    // when first_block_created really fires now: an install whose first
    // locking item predates this build never gets one.
    noteFirstLocking(telemetry.trackOnce('first_block_created', { type, source: meta.source, user_set: meta.userSet }), meta.userSet);
  }, []);

  const locale = getDeviceLocale();

  interface PendingDelete {
    type: 'task' | 'habit' | 'daily';
    item: any; // Task | Habit | Daily
  }
  const [pendingDeletes, setPendingDeletes] = useState<PendingDelete[]>([]);

  const [selectedDate, setSelectedDate] = useState(today);

  // Follow the day rollover if the user was looking at "today": with the
  // app left open past midnight, the To-Dos header kept showing yesterday's
  // date and new to-dos were filed under yesterday (instantly overdue).
  const prevTodayRef = useRef(today);
  useEffect(() => {
    if (prevTodayRef.current === today) return;
    const previous = prevTodayRef.current;
    prevTodayRef.current = today;
    setSelectedDate(sel => (sel === previous ? today : sel));
  }, [today]);

  // Auto-backup to Documents (iCloud)
  useEffect(() => {
    if (!ready) return;
    const t = setTimeout(() => {
      autoBackupToDocuments({
        version: 1,
        exportedAt: new Date().toISOString(),
        tasks,
        habits,
        dailies
      }).then(saved => {
        if (saved) setLastBackup(new Date().toISOString());
      });
    }, 5000); // 5s debounce
    return () => clearTimeout(t);
  }, [tasks, habits, dailies, ready, setLastBackup]);

  const isDailyDoneToday = useCallback(
    (d: Daily) => d.completedDates.includes(today),
    [today],
  );

  // "now" only needs to be precise to the minute here (nowMinutes already
  // ticks independently), so today at nowMinutes is a faithful stand-in for
  // computeLockState's reference Date.
  const referenceNow = new Date();
  referenceNow.setHours(Math.floor(nowMinutes / 60), nowMinutes % 60, 0, 0);
  const lockState = computeLockState(tasks, dailies, today, referenceNow);
  const { dueDailies, gatingDailies, nextGate, lockingLeft, allLockingDone, hasLockingToday } = lockState;

  const activeSchedules = computeActiveSchedules(scheduledBlocks, referenceNow);
  const isScheduleActive = activeSchedules.length > 0;

  const todayTasks = tasks.filter(t => t.date === selectedDate);
  const completedToday = todayTasks.filter(t => t.completed).length;

  const getCompletedDates = useCallback((): Set<string> => computeCompletedDates(tasks), [tasks]);

  const addTask = useCallback((title: string, priority: Priority, isLocking: boolean, meta: AddMeta = FORM) => {
    if (forwardTaskAction({ type: 'add', id: meta.id ?? uid(), title, isLocking, date: selectedDate, source: meta.source, userSet: meta.userSet })) return;
    // No `priority` on the event: the selector is hidden (D12), so every new to-do is `medium`.
    telemetry.track('addTask', { isLocking: isLocking ? 'true' : 'false', source: meta.source });
    if (isLocking) trackFirstLocking('task', meta);
    setTasks?.(prev => [
      ...(Array.isArray(prev) ? prev : []),
      { id: meta.id ?? uid(), title, completed: false, date: selectedDate, priority, isLocking },
    ]);
  }, [selectedDate, setTasks, trackFirstLocking]);

  const editTask = useCallback((id: string, updates: { title: string; priority: Priority; isLocking: boolean }) => {
    if (forwardTaskAction({ type: 'edit', id, title: updates.title, isLocking: updates.isLocking })) return;
    const before = latest.current.tasks.find(t => t.id === id);
    if (before) {
      telemetry.track('item_edited', { type: 'task', is_locking: updates.isLocking, locking_changed: before.isLocking !== updates.isLocking });
    }
    setTasks?.(prev => (Array.isArray(prev) ? prev : []).map(t => t.id === id ? { ...t, ...updates } : t));
  }, [setTasks]);

  const toggleTask = useCallback((id: string) => {
    // Native decides on the stored list where it writes (P3-01b), not on this render's copy.
    if (forwardTaskAction({ type: 'toggle', id })) return;
    const before = latest.current.tasks.find(t => t.id === id);
    if (before && !before.completed) telemetry.track('completeTask', { isLocking: before.isLocking ? 'true' : 'false' });
    else if (before) telemetry.track('item_unchecked', { type: 'task', is_locking: before.isLocking });
    setTasks?.(prev => (Array.isArray(prev) ? prev : []).map(t => t.id === id ? { ...t, completed: !t.completed } : t));
  }, [setTasks]);

  /**
   * Marks a to-do done and never reopens it, unlike toggleTask: a widget tap
   * (P1-05) applied twice must not undo its own completion. Records
   * `completeTask` like a tap in the app, but only when the to-do was open.
   */
  const completeTask = useCallback((id: string) => {
    if (forwardTaskAction({ type: 'complete', id })) return;
    const before = latest.current.tasks.find(t => t.id === id);
    if (!before || before.completed) return;
    telemetry.track('completeTask', { isLocking: before.isLocking ? 'true' : 'false' });
    setTasks?.(prev => (Array.isArray(prev) ? prev : []).map(t => t.id === id && !t.completed ? { ...t, completed: true } : t));
  }, [setTasks]);

  const deleteTask = useCallback((id: string) => {
    // The undo toast is this layer's: it needs the to-do as last shown here. Its only caller is the
    // React `TasksView`, which a device no longer renders from P3-01b: the Tasks tab is native there,
    // with its own toast, and the delete is forwarded below. In the browser build this is the toast.
    const item = latest.current.tasks.find(t => t.id === id);
    if (item) setPendingDeletes(pd => [...pd, { type: 'task', item }]);
    if (forwardTaskAction({ type: 'delete', id })) return;
    if (item) telemetry.track('item_deleted', { type: 'task', is_locking: item.isLocking });
    setTasks?.(prev => (Array.isArray(prev) ? prev : []).filter(t => t.id !== id));
  }, [setTasks]);

  const overdueTasks = computeOverdueTasks(tasks, today);

  const moveTaskToToday = useCallback((id: string) => {
    if (forwardTaskAction({ type: 'move_to_today', id, today })) return;
    setTasks?.(prev => (Array.isArray(prev) ? prev : []).map(t => t.id === id ? { ...t, date: today } : t));
  }, [today, setTasks]);

  const moveAllOverdueToToday = useCallback(() => {
    if (forwardTaskAction({ type: 'move_all_overdue', today })) return;
    setTasks?.(prev => (Array.isArray(prev) ? prev : []).map(
      t => !t.completed && t.date < today ? { ...t, date: today } : t,
    ));
  }, [today, setTasks]);

  /** Persist a manual order for the given ids; other tasks keep their positions. */
  const reorderTasks = useCallback((orderedIds: string[]) => {
    if (forwardTaskAction({ type: 'reorder', ids: orderedIds })) return;
    setTasks?.(prev => reorderByIds(Array.isArray(prev) ? prev : [], orderedIds));
  }, [setTasks]);

  const toggleHabit = useCallback((id: string, overrideDate?: string) => {
    const targetDate = overrideDate || today;
    if (forwardItemAction({ kind: 'habit', action: { type: 'toggle', id, date: targetDate } })) return;
    const before = latest.current.habits.find(h => h.id === id);
    if (before && !before.completedDates.includes(targetDate)) telemetry.track('checkoffHabit');
    else if (before) telemetry.track('item_unchecked', { type: 'habit', is_locking: false });
    setHabits?.(prev => (Array.isArray(prev) ? prev : []).map(h => {
      if (h.id === id) {
        const isDone = h.completedDates.includes(targetDate);
        return {
          ...h,
          completedDates: isDone
            ? h.completedDates.filter(d => d !== targetDate)
            : [...h.completedDates, targetDate],
        };
      }
      return h;
    }));
  }, [today, setHabits]);

  const addHabit = useCallback((title: string, emoji: string, color: string, targetDays: number[]) => {
    if (forwardItemAction({ kind: 'habit', action: { type: 'add', id: uid(), habit: { title, emoji, color, targetDays } } })) return;
    telemetry.track('addHabit');
    setHabits?.(prev => [
      ...(Array.isArray(prev) ? prev : []),
      { id: uid(), title, emoji, completedDates: [], color, targetDays },
    ]);
  }, [setHabits]);

  const editHabit = useCallback((id: string, updates: { title: string; emoji: string; color: string; targetDays: number[] }) => {
    if (forwardItemAction({ kind: 'habit', action: { type: 'edit', id, habit: { title: updates.title, emoji: updates.emoji, color: updates.color, targetDays: updates.targetDays } } })) return;
    if (latest.current.habits.some(h => h.id === id)) {
      telemetry.track('item_edited', { type: 'habit', is_locking: false, locking_changed: false });
    }
    setHabits?.(prev => (Array.isArray(prev) ? prev : []).map(h => h.id === id ? { ...h, ...updates } : h));
  }, [setHabits]);

  const deleteHabit = useCallback((id: string) => {
    // The toast is this layer's while the Habits tab is web: it needs the habit as last shown here.
    const item = latest.current.habits.find(h => h.id === id);
    if (item) setPendingDeletes(pd => [...pd, { type: 'habit', item }]);
    if (forwardItemAction({ kind: 'habit', action: { type: 'delete', id } })) return;
    if (item) telemetry.track('item_deleted', { type: 'habit', is_locking: false });
    setHabits?.(prev => (Array.isArray(prev) ? prev : []).filter(h => h.id !== id));
  }, [setHabits]);

  const addDaily = useCallback((daily: Omit<Daily, 'id' | 'completedDates'>, meta: AddMeta = FORM) => {
    if (forwardItemAction({ kind: 'daily', action: { type: 'add', id: meta.id ?? uid(), daily, source: meta.source, userSet: meta.userSet } })) return;
    telemetry.track('addDaily', { isLocking: daily.isLocking ? 'true' : 'false', source: meta.source });
    if (daily.isLocking) trackFirstLocking('daily', meta);
    setDailies?.(prev => [
      ...(Array.isArray(prev) ? prev : []),
      { ...daily, id: meta.id ?? uid(), completedDates: [] },
    ]);
  }, [setDailies, trackFirstLocking]);

  const toggleDaily = useCallback((id: string) => {
    // Native decides on the stored list where it writes (P3-02), not on this render's copy.
    if (forwardItemAction({ kind: 'daily', action: { type: 'toggle', id, today } })) return;
    const before = latest.current.dailies.find(d => d.id === id);
    if (before && !before.completedDates.includes(today)) telemetry.track('checkoffDaily', { isLocking: before.isLocking ? 'true' : 'false' });
    else if (before) telemetry.track('item_unchecked', { type: 'daily', is_locking: before.isLocking });
    setDailies?.(prev => (Array.isArray(prev) ? prev : []).map(d => {
      if (d.id === id) {
        const isDone = d.completedDates.includes(today);
        return {
          ...d,
          completedDates: isDone
            ? d.completedDates.filter(dt => dt !== today)
            : [...d.completedDates, today],
        };
      }
      return d;
    }));
  }, [today, setDailies]);

  /**
   * Checks a daily off for today and never unchecks it, unlike toggleDaily
   * (see completeTask). Records `checkoffDaily` only when it was open.
   */
  const completeDaily = useCallback((id: string) => {
    if (forwardItemAction({ kind: 'daily', action: { type: 'complete', id, today } })) return;
    const before = latest.current.dailies.find(d => d.id === id);
    if (!before || before.completedDates.includes(today)) return;
    telemetry.track('checkoffDaily', { isLocking: before.isLocking ? 'true' : 'false' });
    setDailies?.(prev => (Array.isArray(prev) ? prev : []).map(d =>
      d.id === id && !d.completedDates.includes(today) ? { ...d, completedDates: [...d.completedDates, today] } : d,
    ));
  }, [today, setDailies]);

  const applyFreeze = useCallback((type: 'daily' | 'habit', id: string, date: string) => {
    if (forwardItemAction(type === 'daily'
      ? { kind: 'daily', action: { type: 'apply_freeze', id, date } }
      : { kind: 'habit', action: { type: 'apply_freeze', id, date } })) return;
    const items: { id: string }[] = type === 'daily' ? latest.current.dailies : latest.current.habits;
    if (items.some(i => i.id === id)) telemetry.track('applyFreeze', { type });
    if (type === 'daily') {
      setDailies?.(prev => (Array.isArray(prev) ? prev : []).map(d =>
        d.id === id ? { ...d, frozenDates: [...(d.frozenDates || []), date] } : d,
      ));
    } else {
      setHabits?.(prev => (Array.isArray(prev) ? prev : []).map(h =>
        h.id === id ? { ...h, frozenDates: [...(h.frozenDates || []), date] } : h,
      ));
    }
  }, [setDailies, setHabits]);

  // No setter on iOS: the native freeze driver is the only writer there (P3-02).
  const incrementFreezesUsed = useCallback(() => {
    setFreezesUsed?.(prev => prev + 1);
  }, [setFreezesUsed]);

  const resetFreezesForNewMonth = useCallback((newMonth: string) => {
    setFreezeMonth?.(newMonth);
    setFreezesUsed?.(0);
  }, [setFreezeMonth, setFreezesUsed]);

  // The month the freeze count is for, stored when a freeze is counted. Since #69 a default is no
  // longer written back, so a ledger that never had a month would never be reset (review 6211499273).
  const rememberFreezeMonth = useCallback((month: string) => {
    setFreezeMonth?.(month);
  }, [setFreezeMonth]);

  const editDaily = useCallback((id: string, updates: Omit<Daily, 'id' | 'completedDates'>) => {
    if (forwardItemAction({ kind: 'daily', action: { type: 'edit', id, daily: updates } })) return;
    const before = latest.current.dailies.find(d => d.id === id);
    if (before) {
      telemetry.track('item_edited', { type: 'daily', is_locking: updates.isLocking, locking_changed: before.isLocking !== updates.isLocking });
    }
    setDailies?.(prev => (Array.isArray(prev) ? prev : []).map(d => d.id === id ? { ...d, ...updates } : d));
  }, [setDailies]);

  const deleteDaily = useCallback((id: string) => {
    // The toast is this layer's while the Dailies tab is web: it needs the daily as last shown here.
    const item = latest.current.dailies.find(d => d.id === id);
    if (item) setPendingDeletes(pd => [...pd, { type: 'daily', item }]);
    if (forwardItemAction({ kind: 'daily', action: { type: 'delete', id } })) return;
    if (item) telemetry.track('item_deleted', { type: 'daily', is_locking: item.isLocking });
    setDailies?.(prev => (Array.isArray(prev) ? prev : []).filter(d => d.id !== id));
  }, [setDailies]);

  const getDailyStreak = useCallback((daily: Daily): number => computeDailyStreak(daily), []);

  const getPendingLockDates = useCallback(
    (): string[] => computePendingLockDates(tasks, dailies, today),
    [tasks, dailies, today],
  );

  const getPendingTimedLockDates = useCallback(
    (): Record<string, string[]> => computePendingTimedLockDates(dailies),
    [dailies],
  );

  const getStreak = useCallback((habit: Habit): number => computeHabitStreak(habit), []);

  const getLast7Days = useCallback((): string[] => computeLast7Days(), []);

  const getWeeklyStats = useCallback(
    () => computeWeeklyStats(tasks, dailies, habits),
    [tasks, dailies, habits],
  );

  // ---- Emergency pass: pause the shield for a few minutes, once per day ----
  const [emergencyPass, setEmergencyPass, emergencyReady] = usePersisted<EmergencyPass | null>('tl_emergency_pass', null, { readOnly: itemsWrittenNatively });
  const [nowMs, setNowMs] = useState(() => Date.now());

  // Tick every second only while a pass is running, so the countdown updates
  // and `emergencyActive` flips off (re-locking apps) the moment it expires.
  useEffect(() => {
    if (!emergencyPass || emergencyPass.expiresAt <= Date.now()) return;
    setNowMs(Date.now());
    const id = setInterval(() => {
      setNowMs(Date.now());
      if (Date.now() >= emergencyPass.expiresAt) clearInterval(id);
    }, 1000);
    return () => clearInterval(id);
  }, [emergencyPass]);

  const emergencyActive = !!emergencyPass && emergencyPass.expiresAt > nowMs;
  const emergencyUsedToday = emergencyPass?.date === today;

  // Strict Mode — blocks bypass actions while locking items are pending.
  // Must be after emergencyPass so we know whether the pass was used today.
  const strictState = computeStrictState(strictEnabled, lockState, emergencyUsedToday);
  const emergencySecondsLeft = emergencyActive ? Math.ceil((emergencyPass!.expiresAt - nowMs) / 1000) : 0;

  const startEmergencyPass = useCallback(() => {
    // On iOS native starts it from the stored pass (once per day there too); the countdown follows the key's change event.
    if (forwardItemAction({ kind: 'emergency_pass' })) {
      setNowMs(Date.now());
      return;
    }
    if (emergencyPass?.date === today) return; // once per day, no exceptions
    telemetry.track('emergency_pass_used', { strict_mode: latest.current.strictEnabled });
    setNowMs(Date.now());
    setEmergencyPass?.({ date: today, expiresAt: Date.now() + EMERGENCY_PASS_MINUTES * 60_000 });
  }, [emergencyPass, today, setEmergencyPass]);

  const setStrictEnabled = useCallback((value: boolean) => {
    // Strict Mode's switch is the native Blocker tab's on iOS (P3-04b).
    if (blockerDrivenNatively) return;
    if (value !== latest.current.strictEnabled) telemetry.track('strict_mode_changed', { enabled: value });
    setStrictEnabledPersisted?.(value);
  }, [setStrictEnabledPersisted]);

  const startFocus = useCallback((durationMins: number, source?: 'try_now') => {
    if (blockerDrivenNatively) {
      // iOS (P3-04b): native writes the session, starts the focus shield and
      // sends `focus_started`, once, through the Blocker bridge. The session
      // returned has the shape a caller expects; the stored one is native's.
      void forwardBlocker({ kind: 'start_focus', minutes: durationMins, tryNow: source === 'try_now' });
      return createFocusSession(durationMins);
    }
    const session = createFocusSession(durationMins);
    // The presets (25/50/90, and 30/45/60 for the first run's try-it-now
    // lock) as a label, so a dashboard can group by them.
    telemetry.track('focus_started', { duration_min: String(durationMins), source });
    setFocusMarker?.({ id: session.id, ended: false });
    setFocusSession?.(session);
    return session;
  }, [setFocusSession, setFocusMarker]);

  /**
   * Ends the running session early. `start_failed`: native refused to start
   * it (no focus apps chosen), so the focus_started just before didn't block
   * anything.
   */
  const cancelFocus = useCallback((reason: 'cancelled' | 'start_failed' = 'cancelled') => {
    if (blockerDrivenNatively) {
      // iOS (P3-04b): native ends the shield, stores the session as ended and
      // sends `focus_ended`, once.
      void forwardBlocker({ kind: 'cancel_focus', reason });
      return;
    }
    const s = latest.current.focusSession;
    if (s && !s.completed) {
      telemetry.track('focus_ended', {
        reason,
        duration_min: String(s.duration),
        elapsed: bucketForegroundTime(Date.now() - Date.parse(s.startedAt)),
      });
      setFocusMarker?.({ id: s.id, ended: true });
    }
    setFocusSession?.(prev => prev ? { ...prev, completed: true } : null);
  }, [setFocusSession, setFocusMarker]);

  // A session started by this build that ran its full length: report its end
  // once, when it ends with the app open, or at the next launch otherwise.
  // On iOS the coordinator reports it (P3-04b).
  const focusEndReported = useRef<string | null>(null);
  useEffect(() => {
    if (!focusReady || !focusMarkerReady || blockerDrivenNatively) return;
    const s = focusSession;
    if (!s || s.completed || !focusMarker || focusMarker.id !== s.id || focusMarker.ended) return;
    const report = () => {
      if (focusEndReported.current === s.id) return;
      focusEndReported.current = s.id;
      telemetry.track('focus_ended', { reason: 'completed', duration_min: String(s.duration) });
      setFocusMarker?.({ id: s.id, ended: true });
    };
    const left = Date.parse(s.endsAt) - Date.now();
    if (!(left > 0)) {
      report();
      return;
    }
    const timer = setTimeout(report, left);
    return () => clearTimeout(timer);
  }, [focusReady, focusMarkerReady, focusSession, focusMarker, setFocusMarker]);

  // The schedule editor is the web Blocker tab's, the browser build's from
  // P3-04b: on iOS the native tab writes the blocks and sends the events.
  const trackScheduleChange = (action: 'added' | 'edited' | 'enabled' | 'disabled' | 'deleted', blocksAfter: number) => {
    telemetry.track('scheduled_block_changed', { action, blocks: bucketSmallCount(blocksAfter) });
  };

  const addSchedule = useCallback((block: ScheduledBlock) => {
    if (blockerDrivenNatively) return;
    trackScheduleChange('added', latest.current.scheduledBlocks.length + 1);
    setScheduledBlocks?.(prev => [...prev, block]);
  }, [setScheduledBlocks]);

  const editSchedule = useCallback((id: string, updates: Partial<ScheduledBlock>) => {
    if (blockerDrivenNatively) return;
    const blocks = latest.current.scheduledBlocks;
    if (blocks.some(s => s.id === id)) trackScheduleChange('edited', blocks.length);
    setScheduledBlocks?.(prev => prev.map(s => s.id === id ? { ...s, ...updates } : s));
  }, [setScheduledBlocks]);

  const deleteSchedule = useCallback((id: string) => {
    if (blockerDrivenNatively) return;
    const blocks = latest.current.scheduledBlocks;
    if (blocks.some(s => s.id === id)) trackScheduleChange('deleted', blocks.length - 1);
    setScheduledBlocks?.(prev => prev.filter(s => s.id !== id));
  }, [setScheduledBlocks]);

  const toggleSchedule = useCallback((id: string) => {
    if (blockerDrivenNatively) return;
    const blocks = latest.current.scheduledBlocks;
    const before = blocks.find(s => s.id === id);
    if (before) trackScheduleChange(before.enabled ? 'disabled' : 'enabled', blocks.length);
    setScheduledBlocks?.(prev => prev.map(s => s.id === id ? { ...s, enabled: !s.enabled } : s));
  }, [setScheduledBlocks]);

  return {
    ready,
    tasks,
    habits,
    dailies,
    dueDailies,
    gatingDailies,
    nextGate,
    isDailyDoneToday,
    selectedDate,
    setSelectedDate,
    today,
    allLockingDone,
    lockingLeft,
    hasLockingToday,
    todayTasks,
    completedToday,
    getCompletedDates,
    getPendingLockDates,
    getPendingTimedLockDates,
    addTask,
    editTask,
    toggleTask,
    completeTask,
    deleteTask,
    overdueTasks,
    moveTaskToToday,
    moveAllOverdueToToday,
    reorderTasks,
    getWeeklyStats,
    emergencyActive,
    /** The stored pass has loaded, so emergencyActive is real (not the default). */
    emergencyReady,
    emergencyUsedToday,
    emergencySecondsLeft,
    startEmergencyPass,
    emergencyPassMinutes: EMERGENCY_PASS_MINUTES,
    emergencyPassExpiresAt: emergencyActive ? emergencyPass!.expiresAt : null,
    strictEnabled,
    setStrictEnabled,
    strictState,
    toggleHabit,
    addHabit,
    editHabit,
    deleteHabit,
    applyFreeze,
    freezesUsed,
    incrementFreezesUsed,
    freezeMonth,
    resetFreezesForNewMonth,
    rememberFreezeMonth,
    addDaily,
    editDaily,
    toggleDaily,
    completeDaily,
    deleteDaily,
    getDailyStreak,
    getStreak,
    getLast7Days,
    focusSession,
    startFocus,
    cancelFocus,
    scheduledBlocks,
    isScheduleActive,
    addSchedule,
    editSchedule,
    deleteSchedule,
    toggleSchedule,
    lastBackup,
    locale,
    pendingDeletes,
    undoDelete: useCallback((item: any) => {
      if (item.date && !item.targetDays) {
        // A to-do: on iOS native writes it (P3-01b), from the to-do as this layer last showed it.
        if (!forwardTaskAction({ type: 'undo_delete', task: item as Task })) {
          telemetry.track('item_delete_undone', { type: 'task', is_locking: !!item.isLocking });
          setTasks?.(prev => [...prev, item as Task]);
        }
      } else if (item.targetDays && typeof item.isLocking === 'boolean') {
        // A daily, and below a habit: on iOS native writes them (P3-02), from the item as this layer last showed it.
        if (!forwardItemAction({ kind: 'daily', action: { type: 'undo_delete', daily: item as Daily } })) {
          telemetry.track('item_delete_undone', { type: 'daily', is_locking: item.isLocking });
          setDailies?.(prev => [...prev, item as Daily]);
        }
      } else if (!forwardItemAction({ kind: 'habit', action: { type: 'undo_delete', habit: item as Habit } })) {
        telemetry.track('item_delete_undone', { type: 'habit', is_locking: false });
        setHabits?.(prev => [...prev, item as Habit]);
      }
      setPendingDeletes(pd => pd.filter(p => p.item.id !== item.id));
    }, [setTasks, setDailies, setHabits]),
    commitDelete: useCallback((id: string) => {
      setPendingDeletes(pd => pd.filter(p => p.item.id !== id));
    }, []),
  };
}

export type Store = ReturnType<typeof useStore>;
