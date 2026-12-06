import { registerPlugin, type PluginListenerHandle } from '@capacitor/core';

/**
 * The native onboarding's messages (roadmap P2-04b2), reached through
 * `ios/App/App/OnboardingPlugin.swift` over `OnboardingChannel` in
 * `TaskLockKit`. What the messages mean and how they are answered is in
 * `src/lib/onboardingBridge.ts`; `src/hooks/useOnboardingBridge.ts` listens.
 * Only on iOS; nothing sends any until the native screens land (P2-04b3).
 */
export interface NativeOnboardingReply {
  seq: number;
  ok: boolean;
  started?: boolean;
  /** Try Now eligibility: `running`, `locked`, `offer` or `none`. */
  state?: string;
  error?: string;
}

export interface NativeOnboardingApi {
  /** Once per page load, after listening: every message still unanswered, oldest first. */
  ready(): Promise<{ messages: unknown[] }>;
  reply(options: NativeOnboardingReply): Promise<void>;
  addListener(eventName: 'message', listener: (message: unknown) => void): Promise<PluginListenerHandle>;
}

export const NativeOnboarding = registerPlugin<NativeOnboardingApi>('Onboarding');
