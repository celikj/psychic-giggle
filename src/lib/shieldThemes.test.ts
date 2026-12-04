import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { hasPremiumExtras, PREMIUM_EXTRAS_REQUIRE_PREMIUM } from './premiumExtras';
import {
  SHIELD_THEMES,
  SHIELD_MESSAGE_MAX,
  DEFAULT_SHIELD_THEME_ID,
  DEFAULT_SHIELD_PREFS,
  shieldThemeById,
  canUseShieldTheme,
  canSetShieldMessage,
  effectiveShieldStyle,
  normalizeShieldMessage,
} from './shieldThemes';

const ROOT = fileURLToPath(new URL('../..', import.meta.url));

describe('Premium extras gate (D4)', () => {
  it('is one flag, on: extras need Premium', () => {
    expect(PREMIUM_EXTRAS_REQUIRE_PREMIUM).toBe(true);
    expect(hasPremiumExtras(true)).toBe(true);
    expect(hasPremiumExtras(false)).toBe(false);
  });
});

describe('block screen settings: who may pick what', () => {
  it('gives free users the default theme only', () => {
    expect(canUseShieldTheme(DEFAULT_SHIELD_THEME_ID, false)).toBe(true);
    for (const t of SHIELD_THEMES.filter(t => t.id !== DEFAULT_SHIELD_THEME_ID)) {
      expect(canUseShieldTheme(t.id, false), t.id).toBe(false);
    }
  });

  it('gives Premium users every theme', () => {
    for (const t of SHIELD_THEMES) expect(canUseShieldTheme(t.id, true), t.id).toBe(true);
  });

  it('never accepts an unknown theme', () => {
    expect(canUseShieldTheme('neon', true)).toBe(false);
    expect(canUseShieldTheme('neon', false)).toBe(false);
  });

  it('lets only Premium users set a message', () => {
    expect(canSetShieldMessage(false)).toBe(false);
    expect(canSetShieldMessage(true)).toBe(true);
  });
});

describe('effective shield style', () => {
  it('is the default (null) for free users, whatever they saved while subscribed', () => {
    expect(effectiveShieldStyle({ theme: 'ocean', message: 'Hi' }, false)).toBeNull();
    expect(effectiveShieldStyle(DEFAULT_SHIELD_PREFS, false)).toBeNull();
  });

  it('is the default (null) for Premium users who changed nothing', () => {
    expect(effectiveShieldStyle(DEFAULT_SHIELD_PREFS, true)).toBeNull();
    expect(effectiveShieldStyle({ theme: DEFAULT_SHIELD_THEME_ID, message: '   ' }, true)).toBeNull();
  });

  it('carries a Premium user\'s theme and message', () => {
    expect(effectiveShieldStyle({ theme: 'dusk', message: '' }, true)).toEqual({ theme: 'dusk', message: '' });
    expect(effectiveShieldStyle({ theme: DEFAULT_SHIELD_THEME_ID, message: ' Go  outside ' }, true))
      .toEqual({ theme: DEFAULT_SHIELD_THEME_ID, message: 'Go outside' });
  });

  it('falls back to the default theme for an unknown id', () => {
    expect(effectiveShieldStyle({ theme: 'neon', message: 'Hi' }, true)).toEqual({ theme: DEFAULT_SHIELD_THEME_ID, message: 'Hi' });
    expect(shieldThemeById('neon').id).toBe(DEFAULT_SHIELD_THEME_ID);
  });
});

describe('custom message', () => {
  it('becomes one trimmed line', () => {
    expect(normalizeShieldMessage('  Close\nthe\tapp  ')).toBe('Close the app');
  });

  it('is capped without splitting an emoji', () => {
    const long = '🌿'.repeat(SHIELD_MESSAGE_MAX + 10);
    const out = normalizeShieldMessage(long);
    expect(Array.from(out)).toHaveLength(SHIELD_MESSAGE_MAX);
    expect(Array.from(out).every(c => c === '🌿')).toBe(true);
  });
});

describe('themes', () => {
  it('have unique ids and include the default', () => {
    const ids = SHIELD_THEMES.map(t => t.id);
    expect(new Set(ids).size).toBe(ids.length);
    expect(ids).toContain(DEFAULT_SHIELD_THEME_ID);
    expect(SHIELD_THEMES.length).toBeGreaterThanOrEqual(3);
  });

  it('match the shield extension\'s copy in ShieldTheme.swift', () => {
    const swift = readFileSync(ROOT + 'ios/App/ShieldConfig/ShieldTheme.swift', 'utf8');
    const parsed = [...swift.matchAll(
      /ShieldTheme\(id: "(\w+)", accent: 0x([0-9A-F]{6}), background: 0x([0-9A-F]{6}), buttonText: 0x([0-9A-F]{6})\)/g,
    )].map(m => ({ id: m[1], accent: `#${m[2]}`, background: `#${m[3]}`, buttonText: `#${m[4]}` }));
    expect(parsed).toEqual(SHIELD_THEMES.map(({ id, accent, background, buttonText }) => ({ id, accent, background, buttonText })));
    expect(swift).toContain(`static let defaultId = "${DEFAULT_SHIELD_THEME_ID}"`);
  });

  it('keep the button label readable on its accent (WCAG contrast >= 3)', () => {
    const lum = (hex: string) => {
      const [r, g, b] = [1, 3, 5].map(i => parseInt(hex.slice(i, i + 2), 16) / 255)
        .map(c => (c <= 0.03928 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4));
      return 0.2126 * r + 0.7152 * g + 0.0722 * b;
    };
    const contrast = (a: string, b: string) => {
      const [hi, lo] = [lum(a), lum(b)].sort((x, y) => y - x);
      return (hi + 0.05) / (lo + 0.05);
    };
    for (const t of SHIELD_THEMES) {
      expect(contrast(t.accent, t.buttonText), t.id).toBeGreaterThanOrEqual(3);
      // White title text on the background.
      expect(contrast('#FFFFFF', t.background), t.id).toBeGreaterThanOrEqual(7);
    }
  });
});
