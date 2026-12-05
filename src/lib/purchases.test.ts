import { describe, it, expect, vi } from 'vitest';
import {
  planFromCustomerInfo,
  hasPremium,
  outcomeFromCustomerInfo,
  classifyPurchaseError,
  restoreResultFromCustomerInfo,
  classifyRestoreError,
  settleWithin,
} from './purchases';

const info = (premium?: { periodType?: string }) => ({
  entitlements: { active: premium ? { premium } : {} },
});

describe('hasPremium', () => {
  it('reads the premium entitlement', () => {
    expect(hasPremium(info({ periodType: 'NORMAL' }))).toBe(true);
    expect(hasPremium(info())).toBe(false);
    expect(hasPremium(null)).toBe(false);
    expect(hasPremium({ entitlements: { active: { other: {} } } })).toBe(false);
  });
});

describe('planFromCustomerInfo (P1-17)', () => {
  const info = (periodType?: string, id = 'premium') => ({ entitlements: { active: { [id]: { periodType } } } });
  it('is trial during the free trial, premium for any other active Premium, free otherwise', () => {
    expect(planFromCustomerInfo(info('TRIAL'))).toBe('trial');
    expect(planFromCustomerInfo(info('trial'))).toBe('trial');
    expect(planFromCustomerInfo(info('NORMAL'))).toBe('premium');
    expect(planFromCustomerInfo(info('INTRO'))).toBe('premium');
    expect(planFromCustomerInfo(info(undefined))).toBe('premium');
    expect(planFromCustomerInfo(info('TRIAL', 'something_else'))).toBe('free');
    expect(planFromCustomerInfo({ entitlements: { active: {} } })).toBe('free');
    expect(planFromCustomerInfo(null)).toBe('free');
  });
});

describe('outcomeFromCustomerInfo', () => {
  it('tells a free-trial start apart from a paid purchase', () => {
    expect(outcomeFromCustomerInfo(info({ periodType: 'TRIAL' })).outcome).toBe('trial');
    expect(outcomeFromCustomerInfo(info({ periodType: 'trial' })).outcome).toBe('trial');
    expect(outcomeFromCustomerInfo(info({ periodType: 'NORMAL' })).outcome).toBe('purchased');
    expect(outcomeFromCustomerInfo(info({ periodType: 'INTRO' })).outcome).toBe('purchased');
  });

  it('flags a completed transaction that did not grant the entitlement', () => {
    const r = outcomeFromCustomerInfo(info());
    expect(r.outcome).toBe('failed');
    expect(r.code).toBe('not_entitled');
    expect(r.message).toMatch(/Restore Purchases/);
  });
});

describe('classifyPurchaseError', () => {
  it('treats the Capacitor iOS cancel shape (code "1", no userCancelled) as a cancel', () => {
    // This is what the plugin actually rejects with; the old check read
    // e.userCancelled and showed "Purchase failed" for every cancel.
    expect(classifyPurchaseError({ code: '1', message: 'Purchase was cancelled.' })).toEqual({ outcome: 'cancelled', code: '1' });
    expect(classifyPurchaseError({ code: 1 }).outcome).toBe('cancelled');
    expect(classifyPurchaseError({ userCancelled: true }).outcome).toBe('cancelled');
    expect(classifyPurchaseError({ data: { userCancelled: true } }).outcome).toBe('cancelled');
  });

  it('reports Ask to Buy / deferred payments as pending, not failed', () => {
    const r = classifyPurchaseError({ code: '20' });
    expect(r.outcome).toBe('pending');
    expect(r.message).toMatch(/waiting for approval/);
  });

  it('gives a specific message for common failures and keeps the code', () => {
    expect(classifyPurchaseError({ code: '10' }).message).toMatch(/offline/);
    expect(classifyPurchaseError({ code: '35' }).message).toMatch(/offline/);
    expect(classifyPurchaseError({ code: '3' }).message).toMatch(/turned off/);
    expect(classifyPurchaseError({ code: '6' }).message).toMatch(/Restore Purchases/);
    const unknown = classifyPurchaseError(new Error('weird'));
    expect(unknown).toMatchObject({ outcome: 'failed', code: 'unknown' });
    expect(unknown.message).toMatch(/error unknown/);
  });
});

describe('restore', () => {
  it('distinguishes restored from nothing to restore', () => {
    expect(restoreResultFromCustomerInfo(info({ periodType: 'NORMAL' })).outcome).toBe('restored');
    expect(restoreResultFromCustomerInfo(info()).outcome).toBe('nothing_to_restore');
  });

  it('classifies restore errors', () => {
    expect(classifyRestoreError({ code: '10' }).message).toMatch(/offline/);
    expect(classifyRestoreError({ code: '16' })).toMatchObject({ outcome: 'failed', code: '16' });
  });
});

describe('settleWithin', () => {
  it('returns the value when it arrives in time', async () => {
    await expect(settleWithin(Promise.resolve(5), 100)).resolves.toBe(5);
  });

  it('gives up after the timeout without rejecting', async () => {
    vi.useFakeTimers();
    const slow = new Promise<number>(() => { /* never settles */ });
    const p = settleWithin(slow, 1000);
    vi.advanceTimersByTime(1000);
    await expect(p).resolves.toBeUndefined();
    vi.useRealTimers();
  });

  it('swallows rejections', async () => {
    await expect(settleWithin(Promise.reject(new Error('x')), 100)).resolves.toBeUndefined();
  });
});
