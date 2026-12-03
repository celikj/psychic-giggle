import { describe, it, expect, vi, afterEach } from 'vitest';
import { uid } from './id';

describe('uid', () => {
  afterEach(() => vi.unstubAllGlobals());

  it('uses crypto.randomUUID when available', () => {
    expect(uid()).toMatch(/^[0-9a-f-]{36}$/);
  });

  it('falls back to a unique string when randomUUID is missing', () => {
    vi.stubGlobal('crypto', {});
    const a = uid();
    const b = uid();
    expect(a).toMatch(/^\d+-[a-z0-9]+$/);
    expect(a).not.toBe(b);
  });
});
