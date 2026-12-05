import type { StarterQuestion } from './templates';

/**
 * `user_set` for the first-run routine builder (P1-11): false only for what
 * the builder chose on its own, so analyses can tell defaults from choices.
 */

/** A builder row is a default when it was preselected and kept its suggested time. */
export function isStarterRowUserSet(question: StarterQuestion, time: string): boolean {
  return !question.preselected || time !== question.time;
}

/** The whole setup is a default when the selection and the selected rows' times are untouched. */
export function isStarterSetupUserSet(
  questions: readonly StarterQuestion[],
  selected: ReadonlySet<number>,
  times: readonly string[],
): boolean {
  return questions.some((q, i) => {
    const isSelected = selected.has(i);
    if (isSelected !== !!q.preselected) return true;
    return isSelected && (times[i] ?? q.time) !== q.time;
  });
}
