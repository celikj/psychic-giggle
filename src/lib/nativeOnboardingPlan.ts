import type { FirstItemWhen, TryNowOutcome, TryNowState } from './firstSession';
import type { RcAttributes } from './revenueAttributes';
import type { AuthResult } from './screenTimeAuth';
import type { AuthorizationState } from '../native/screenTime';

export type Distraction = 'social' | 'video' | 'games' | 'news' | 'other';
export type OnboardingGoal = 'finish_task' | 'build_routine' | 'make_focus_time';

export interface OnboardingAnswers {
  distractions: readonly Distraction[];
  estimatedDailyMinutes: number | null;
  goal: OnboardingGoal | null;
}

const minutesPerDay = 24 * 60;
const projectionIncrement = 5;
const maxProjectedDailyMinutes = 30;

export function projectReclaimedTime(estimate: number | null) {
  if (estimate === null || !Number.isFinite(estimate) || estimate < 0 || estimate > minutesPerDay) {
    return null;
  }
  // Model a scenario in which the user redirects 10% of their estimate.
  // Round down to avoid overstating a rough estimate.
  const dailyMinutes = Math.min(
    maxProjectedDailyMinutes,
    Math.floor((estimate / 10) / projectionIncrement) * projectionIncrement,
  );
  return { dailyMinutes, weeklyMinutes: dailyMinutes * 7 };
}

export function buildPersonalPlan(answers: OnboardingAnswers) {
  const firstItemWhen: FirstItemWhen = answers.goal === 'build_routine' ? 'daily' : 'today';
  const projection = projectReclaimedTime(answers.estimatedDailyMinutes);
  return {
    pickerHints: [...new Set(answers.distractions)],
    estimatedDailyMinutes: projection === null ? null : answers.estimatedDailyMinutes,
    goal: answers.goal,
    projection,
    firstItemWhen,
  };
}

/** Stable analytics positions. Skipped or unavailable steps keep their numbers. */
const planSteps = ['distractions', 'screen_time_estimate', 'goal', 'projection', 'personal_plan'] as const;
export const onboardingSteps = [...planSteps, 'setup', 'first_item', 'try_now'] as const;

export type NativeOnboardingStep = (typeof onboardingSteps)[number];
type PlanStep = (typeof planSteps)[number];
type Mode = 'first_run' | 'replay';

export type OnboardingState = { skippedPlan: boolean } & (
  | { mode: Mode; step: PlanStep }
  | { mode: Mode; step: 'setup'; result?: AuthResult }
  | { mode: 'first_run'; step: 'first_item'; setup: 'configured' | 'deferred' }
  | { mode: 'first_run'; step: 'try_now' }
  | { mode: Mode; step: 'done'; tryNow: TryNowOutcome }
);

export type OnboardingAction =
  | { type: 'next' }
  | { type: 'skip' }
  | { type: 'auth_result'; result: AuthResult }
  | { type: 'setup_done'; authorization: AuthorizationState; selectionCount: number }
  | { type: 'setup_later' }
  | { type: 'first_item_done'; tryNow: TryNowState }
  | { type: 'try_now_done'; outcome: TryNowOutcome };

export function startOnboarding(mode: Mode): OnboardingState {
  return { mode, step: 'distractions', skippedPlan: false };
}

function afterSetup(
  { mode, skippedPlan }: Pick<OnboardingState, 'mode' | 'skippedPlan'>,
  setup: 'configured' | 'deferred',
): OnboardingState {
  return mode === 'replay'
    ? { mode, skippedPlan, step: 'done', tryNow: 'unavailable' }
    : { mode, skippedPlan, step: 'first_item', setup };
}

export function advanceOnboarding(state: OnboardingState, action: OnboardingAction): OnboardingState {
  const { mode, step, skippedPlan } = state;
  switch (step) {
    case 'done':
      return state;
    case 'setup':
      if (action.type === 'auth_result') return { ...state, result: action.result };
      // The picker is a separate user action. Re-read status after it closes.
      if (action.type === 'setup_done' && action.authorization === 'approved' && action.selectionCount > 0) {
        return afterSetup(state, 'configured');
      }
      if (action.type === 'setup_later') return afterSetup(state, 'deferred');
      return state;
    case 'first_item':
      if (action.type !== 'first_item_done') return state;
      return state.setup === 'deferred' || action.tryNow === 'none'
        ? { mode, skippedPlan, step: 'done', tryNow: 'unavailable' }
        : { mode, skippedPlan, step: 'try_now' };
    case 'try_now':
      return action.type === 'try_now_done'
        ? { mode, skippedPlan, step: 'done', tryNow: action.outcome }
        : state;
    default:
      if (action.type === 'skip') return { mode, step: 'setup', skippedPlan: true };
      if (action.type !== 'next') return state;
      const next = planSteps[planSteps.indexOf(step) + 1];
      return { mode, skippedPlan, step: next ?? 'setup' };
  }
}

type OnboardingMilestones = Required<Pick<RcAttributes, 'tl_onboarding' | 'tl_first_item' | 'tl_try_now'>>;

/** The cohort values for a finished first run. Replays and incomplete runs produce no update. */
export function onboardingMilestones(
  state: OnboardingState,
  firstItem: OnboardingMilestones['tl_first_item'],
): OnboardingMilestones | null {
  if (state.mode !== 'first_run' || state.step !== 'done') return null;
  return {
    tl_onboarding: state.skippedPlan ? 'skipped' : 'completed',
    tl_first_item: firstItem,
    tl_try_now: state.tryNow,
  };
}
