import type { DayStat, MonthlyStats } from './monthlyStats';

/**
 * The stats screens' small decisions, out of their components so the native
 * port (StatsRules.swift, roadmap P3-03) is held to the same answers through
 * src/lib/__fixtures__/stats.json: the calendar strip's cells
 * (CalendarStrip.tsx), the heatmap's grid (MonthlyCalendarHeatmap.tsx), the
 * item stats' month navigation (ItemStatsModal.tsx) and the weekly card's
 * bars (SettingsView.tsx).
 */

export type StripDot = 'done' | 'tasks' | 'none';

export interface StripCell {
  isSelected: boolean;
  isToday: boolean;
  isFuture: boolean;
  /** Done wins over has to-dos; keeps days with work findable at a glance. */
  dot: StripDot;
}

export function stripCell(date: string, selected: string, today: string, completed: Set<string>, withTasks: Set<string>): StripCell {
  return {
    isSelected: date === selected,
    isToday: date === today,
    isFuture: date > today,
    dot: completed.has(date) ? 'done' : withTasks.has(date) ? 'tasks' : 'none',
  };
}

export type HeatmapState = 'done' | 'frozen' | 'none';

/** Done wins over frozen; a day the item is not due looks like a missed one. */
export function heatmapState(day: DayStat): HeatmapState {
  return day.completed ? 'done' : day.frozen ? 'frozen' : 'none';
}

/** Blank cells before the month's first day, so days sit under their weekday (0 for Sunday). */
export function heatmapLeading(stats: MonthlyStats): number {
  if (stats.days.length === 0) return 0;
  const [y, m, d] = stats.days[0].date.split('-').map(Number);
  return new Date(y, m - 1, d).getDay();
}

export interface StatsNavigation {
  /** The month shown, "YYYY-MM". */
  month: string;
  /** The past-months note, after a free user asked for one. */
  showUpsell: boolean;
}

export type StatsNavigationAction =
  | { type: 'previous'; isPremium: boolean }
  | { type: 'next'; today: string }
  | { type: 'dismiss_upsell' };

/** The sheet opens on today's month. */
export function openStatsNavigation(today: string): StatsNavigation {
  return { month: today.substring(0, 7), showUpsell: false };
}

const monthKey = (d: Date) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}`;

/**
 * Past months are Premium: a free user asking for one gets the note in place
 * (P1-12), never the paywall. Next never goes past today's month.
 */
export function navigateStats(state: StatsNavigation, action: StatsNavigationAction): StatsNavigation {
  switch (action.type) {
    case 'previous': {
      if (!action.isPremium) return { ...state, showUpsell: true };
      const [y, m] = state.month.split('-').map(Number);
      return { ...state, month: monthKey(new Date(y, m - 2, 1)) };
    }
    case 'next': {
      const [y, m] = state.month.split('-').map(Number);
      const next = monthKey(new Date(y, m, 1));
      if (next > action.today.substring(0, 7)) return state;
      return { ...state, month: next };
    }
    case 'dismiss_upsell':
      return { ...state, showUpsell: false };
  }
}

/** A weekly bar's height in percent of the chart's: null for a day with nothing (a stub is drawn), else at least 8. */
export function barHeightPercent(total: number, max: number): number | null {
  if (total === 0) return null;
  return Math.max(8, (total / Math.max(1, max)) * 100);
}
