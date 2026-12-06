import { formatTime, msg } from './i18n';
/** Starter suggestions shown on an empty Dailies/Habits list, one tap to add. */

export interface DailyTemplate {
  emoji: string;
  title: string;
  subtitle: string;
  targetDays: number[];
  time?: string;
  isLocking: boolean;
}

export const EVERY_DAY = [0, 1, 2, 3, 4, 5, 6];
const WEEKDAYS = [1, 2, 3, 4, 5];

export const DAILY_TEMPLATES: DailyTemplate[] = ([
  { emoji: '🪥', title: msg('brush.teeth'), subtitle: 'every.night.at.locking', targetDays: EVERY_DAY, time: '21:00', isLocking: true },
  { emoji: '🧺', title: msg('do.laundry'), subtitle: 'weekdays.locking', targetDays: WEEKDAYS, isLocking: true },
  { emoji: '📖', title: msg('read.before.bed'), subtitle: 'every.night.at.locking', targetDays: EVERY_DAY, time: '22:00', isLocking: true },
  { emoji: '💊', title: msg('take.vitamins'), subtitle: 'every.morning.at', targetDays: EVERY_DAY, time: '08:00', isLocking: false },
  { emoji: '🐕', title: msg('walk.the.dog'), subtitle: 'every.day', targetDays: EVERY_DAY, isLocking: false },
] as const).map(({ subtitle, ...template }) => ({
  ...template,
  subtitle: msg(subtitle, 'time' in template ? { time: formatTime(template.time) } : {}),
}));

/**
 * First-run setup: each entry is a question we ask the user right after the
 * intro. Saying yes adds the matching daily with a sensible default time
 * (editable inline before adding).
 */
export interface StarterQuestion {
  emoji: string;
  /** The question shown, e.g. "Brush your teeth before bed?" */
  question: string;
  /** Daily title once added. */
  title: string;
  /** Short schedule summary shown under the question. */
  schedule: string;
  targetDays: number[];
  time: string;
  isLocking: boolean;
  /** Checked by default — reserve for the strongest defaults. */
  preselected?: boolean;
}

/**
 * The list order matters under the free plan: locking routines keep their
 * lock in list order until the plan's allowance is used (planStarterDailies),
 * so the preselected evening routine comes first, and the locking morning
 * routine (P1-15) second: whichever the user keeps, that one locks.
 */
export const STARTER_QUESTIONS: StarterQuestion[] = [
  { emoji: '🪥', question: msg('brush.your.teeth.before.bed'), title: msg('brush.teeth'), schedule: msg('every.night'), targetDays: EVERY_DAY, time: '21:30', isLocking: true, preselected: true },
  { emoji: '🚿', question: msg('a.morning.routine.before.you.check.your'), title: msg('morning.routine'), schedule: msg('every.morning'), targetDays: EVERY_DAY, time: '07:30', isLocking: true },
  { emoji: '🛏️', question: msg('make.your.bed.in.the.morning'), title: msg('make.the.bed'), schedule: msg('every.morning'), targetDays: EVERY_DAY, time: '08:00', isLocking: false },
  { emoji: '💊', question: msg('vitamins.or.meds.to.take'), title: msg('take.vitamins'), schedule: msg('every.morning'), targetDays: EVERY_DAY, time: '09:00', isLocking: false },
  { emoji: '🏃', question: msg('move.your.body.during.the.day'), title: msg('exercise'), schedule: msg('weekdays'), targetDays: WEEKDAYS, time: '17:30', isLocking: false },
  { emoji: '🧹', question: msg('a.quick.10.minute.tidy.up'), title: msg('tidy.up'), schedule: msg('every.evening'), targetDays: EVERY_DAY, time: '19:00', isLocking: false },
  { emoji: '📖', question: msg('read.before.sleep'), title: msg('read.before.bed'), schedule: msg('every.night'), targetDays: EVERY_DAY, time: '22:00', isLocking: true },
];

export interface HabitTemplate {
  emoji: string;
  title: string;
  subtitle: string;
  color: string;
  targetDays: number[];
}

export const HABIT_TEMPLATES: HabitTemplate[] = [
  { emoji: '💪', title: msg('morning.workout'), subtitle: msg('weekdays'), color: '#FF6B35', targetDays: WEEKDAYS },
  { emoji: '🧘', title: msg('meditate'), subtitle: msg('every.day'), color: '#A78BFA', targetDays: EVERY_DAY },
  { emoji: '💧', title: msg('drink.water'), subtitle: msg('every.day'), color: '#4F9EF8', targetDays: EVERY_DAY },
  { emoji: '📵', title: msg('no.social.media'), subtitle: msg('weekdays'), color: '#34D399', targetDays: WEEKDAYS },
];
