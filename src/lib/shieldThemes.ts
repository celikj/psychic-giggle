import { msg } from './i18n';
import { hasPremiumExtras } from './premiumExtras';

/**
 * Color themes for the block screen (the Screen Time shield). The default is
 * free; the rest are a Premium extra (decision D4).
 *
 * The shield itself is drawn by the ShieldConfig extension, which has its own
 * copy of these colors in ios/App/ShieldConfig/ShieldTheme.swift (Swift can't
 * import this file). shieldSnapshot.test.ts fails if the two lists drift.
 * The snapshot only carries the theme's id, never colors.
 */
export interface ShieldTheme {
  /** Stored in Preferences and in the App Group snapshot. Never rename one. */
  id: string;
  /** Shown in Settings. */
  name: string;
  /** Icon tint and button background. */
  accent: string;
  /** Shield background (drawn over a dark blur). */
  background: string;
  /** Button label; dark on light accents so it stays readable. */
  buttonText: string;
}

export const DEFAULT_SHIELD_THEME_ID = 'ember';

// Ember is the brand orange (#FF6B35) a touch deeper, so the white button
// label reaches the 3:1 contrast large text needs (shieldThemes.test.ts).
export const SHIELD_THEMES: readonly ShieldTheme[] = [
  { id: 'ember', name: msg('ember'), accent: '#F86430', background: '#0A0A0F', buttonText: '#FFFFFF' },
  { id: 'ocean', name: msg('ocean'), accent: '#38BDF8', background: '#07131F', buttonText: '#04111C' },
  { id: 'forest', name: msg('forest'), accent: '#4ADE80', background: '#07140C', buttonText: '#05140A' },
  { id: 'dusk', name: msg('dusk'), accent: '#C4B5FD', background: '#110C1D', buttonText: '#140C24' },
  { id: 'mono', name: msg('mono'), accent: '#F4F4F5', background: '#000000', buttonText: '#0A0A0A' },
];

/** Longest custom shield message, in characters. The shield has little room. */
export const SHIELD_MESSAGE_MAX = 100;

export function shieldThemeById(id: string | null | undefined): ShieldTheme {
  return SHIELD_THEMES.find(t => t.id === id) ?? SHIELD_THEMES.find(t => t.id === DEFAULT_SHIELD_THEME_ID)!;
}

/** Whether a theme is a Premium extra. Unknown ids count as Premium (never free by accident). */
export function isPremiumShieldTheme(id: string): boolean {
  return id !== DEFAULT_SHIELD_THEME_ID;
}

/** Can this user pick this theme in Settings? */
export function canUseShieldTheme(id: string, isPremium: boolean): boolean {
  if (!SHIELD_THEMES.some(t => t.id === id)) return false;
  return !isPremiumShieldTheme(id) || hasPremiumExtras(isPremium);
}

/** Can this user set a custom shield message? */
export function canSetShieldMessage(isPremium: boolean): boolean {
  return hasPremiumExtras(isPremium);
}

/**
 * The message as the shield will show it: one line, trimmed, at most
 * SHIELD_MESSAGE_MAX characters (counted in code points, so an emoji is never
 * cut in half).
 */
export function normalizeShieldMessage(raw: string): string {
  const oneLine = raw.replace(/\s+/g, ' ').trim();
  const chars = Array.from(oneLine);
  return chars.length <= SHIELD_MESSAGE_MAX ? oneLine : chars.slice(0, SHIELD_MESSAGE_MAX).join('').trimEnd();
}

/** The user's saved block-screen choices (persisted in Preferences). */
export interface ShieldPrefs {
  theme: string;
  message: string;
}

export const DEFAULT_SHIELD_PREFS: ShieldPrefs = { theme: DEFAULT_SHIELD_THEME_ID, message: '' };

/** What the shield should actually use: the default for free users, whatever is saved. */
export interface ShieldStyle {
  theme: string;
  /** Empty: show the daily rotating line instead. */
  message: string;
}

/**
 * Applies the D4 gate. Free users (including a lapsed subscriber, whose
 * choices stay saved for when they come back) get null, which the shield
 * draws as the default theme with the rotating line. Unknown theme ids fall
 * back to the default.
 */
export function effectiveShieldStyle(prefs: ShieldPrefs, isPremium: boolean): ShieldStyle | null {
  if (!hasPremiumExtras(isPremium)) return null;
  const theme = SHIELD_THEMES.some(t => t.id === prefs.theme) ? prefs.theme : DEFAULT_SHIELD_THEME_ID;
  const message = normalizeShieldMessage(prefs.message ?? '');
  if (theme === DEFAULT_SHIELD_THEME_ID && message === '') return null;
  return { theme, message };
}
