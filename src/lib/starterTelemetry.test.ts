import { describe, it, expect } from 'vitest';
import { isStarterRowUserSet, isStarterSetupUserSet } from './starterTelemetry';
import type { StarterQuestion } from './templates';

const q = (preselected: boolean, time = '21:30'): StarterQuestion => ({
  emoji: '🪥', question: 'Brush your teeth before bed?', title: 'Brush teeth', schedule: 'Every night',
  targetDays: [0, 1, 2, 3, 4, 5, 6], time, isLocking: true, preselected,
});

describe('isStarterRowUserSet', () => {
  it('is false only for a preselected row at its suggested time', () => {
    expect(isStarterRowUserSet(q(true), '21:30')).toBe(false);
    expect(isStarterRowUserSet(q(true), '22:00')).toBe(true);
    expect(isStarterRowUserSet(q(false), '21:30')).toBe(true);
  });
});

describe('isStarterSetupUserSet', () => {
  const questions = [q(true), q(false, '07:00'), q(false, '08:00')];
  const times = ['21:30', '07:00', '08:00'];

  it('is false when the defaults are accepted as they are', () => {
    expect(isStarterSetupUserSet(questions, new Set([0]), times)).toBe(false);
    // Editing the time of a row that isn't added changes nothing.
    expect(isStarterSetupUserSet(questions, new Set([0]), ['21:30', '06:00', '08:00'])).toBe(false);
  });

  it('is true when the selection or a selected time changed', () => {
    expect(isStarterSetupUserSet(questions, new Set([0, 1]), times)).toBe(true);
    expect(isStarterSetupUserSet(questions, new Set([1]), times)).toBe(true);
    expect(isStarterSetupUserSet(questions, new Set([0]), ['22:00', '07:00', '08:00'])).toBe(true);
  });
});
