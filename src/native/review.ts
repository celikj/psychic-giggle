import { Capacitor } from '@capacitor/core';
import ScreenTime from './screenTime';

/**
 * Asks iOS for its App Store review prompt (P1-17), through
 * `requestReview` on the existing ScreenTime plugin
 * (ios/App/App/ScreenTimePlugin.swift, `AppStore.requestReview(in:)`).
 * iOS decides whether anything is shown and doesn't say; `requested` only
 * means the request was handed to iOS.
 *
 * Off-device (web, e2e) it's a no-op stub that records the call on
 * `window.__tlReviewRequests`, so an e2e test can check when it happens,
 * and reports the request as made, so the web build runs the same
 * bookkeeping. Never throws.
 */
export async function requestStoreReview(): Promise<boolean> {
  if (Capacitor.getPlatform() === 'ios') {
    try {
      const { requested } = await ScreenTime.requestReview();
      return requested;
    } catch {
      return false;
    }
  }
  if (typeof window !== 'undefined') {
    const w = window as { __tlReviewRequests?: number[] };
    (w.__tlReviewRequests ??= []).push(Date.now());
  }
  return true;
}
