import { registerPlugin, type PluginListenerHandle } from '@capacitor/core';

/**
 * The native onboarding's messages (roadmap P2-04b2), reached through
 * `ios/App/App/OnboardingPlugin.swift` over `OnboardingChannel` in
 * `TaskLockKit`. What the messages mean and how they are answered is in
 * `src/lib/onboardingBridge.ts`; `src/hooks/useOnboardingBridge.ts` listens.
 * Only on iOS, where it replaces the React intro (P2-04b4).
 */
export interface NativeOnboardingReply {
  seq: number;
  ok: boolean;
  started?: boolean;
  /** Try Now eligibility: `running`, `locked`, `offer` or `none`. */
  state?: string;
  /** With `state` `running`: when that focus lock ends, in milliseconds since 1970. */
  endsAt?: number;
  error?: string;
}

export interface NativeOnboardingApi {
  /** Once per page load, after listening: every message still unanswered, oldest first. */
  ready(): Promise<{ messages: unknown[] }>;
  reply(options: NativeOnboardingReply): Promise<void>;
  /** Shows the native onboarding (P2-04b4); one already on screen stays. */
  present(options: { mode: 'first_run' | 'replay' }): Promise<{ presented: boolean }>;
  /** Whether it is on screen, e.g. after a web view reload. */
  isPresented(): Promise<{ presented: boolean }>;
  addListener(eventName: 'message', listener: (message: unknown) => void): Promise<PluginListenerHandle>;
}

export const NativeOnboarding = registerPlugin<NativeOnboardingApi>('Onboarding');
