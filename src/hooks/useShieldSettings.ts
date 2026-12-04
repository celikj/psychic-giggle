import { useCallback } from 'react';
import { usePersisted } from './usePersisted';
import { telemetry } from '../lib/telemetry';
import {
  DEFAULT_SHIELD_THEME_ID,
  normalizeShieldMessage,
  type ShieldPrefs,
} from '../lib/shieldThemes';

/**
 * The block screen's saved look: color theme and custom message (Premium
 * extras, decision D4). Saved even when the user is (or becomes) free, so a
 * returning subscriber gets their choices back; effectiveShieldStyle() decides
 * what the shield actually shows.
 *
 * Owned by App and passed down, so Settings and the snapshot writer share one
 * copy of the state (two usePersisted hooks on one key would drift apart).
 * New keys with defaults: existing installs simply start from the default.
 */
export function useShieldSettings() {
  const [theme, setThemePersisted, themeReady] = usePersisted<string>('tl_shield_theme', DEFAULT_SHIELD_THEME_ID);
  const [message, setMessagePersisted, messageReady] = usePersisted<string>('tl_shield_message', '');

  // Guard against a corrupted slot: anything but a string means "default".
  const prefs: ShieldPrefs = {
    theme: typeof theme === 'string' ? theme : DEFAULT_SHIELD_THEME_ID,
    message: typeof message === 'string' ? message : '',
  };

  const setTheme = useCallback((id: string) => {
    setThemePersisted(id);
    telemetry.track('shield_customized', { setting: 'theme', theme: id });
  }, [setThemePersisted]);

  /** Saves the normalized message; an empty one brings back the daily line. */
  const savedMessage = prefs.message;
  const setMessage = useCallback((raw: string) => {
    const next = normalizeShieldMessage(raw);
    if (next === savedMessage) return;
    setMessagePersisted(next);
    // Never the text itself: only whether there is one.
    telemetry.track('shield_customized', { setting: 'message', has_message: next !== '' });
  }, [savedMessage, setMessagePersisted]);

  return { prefs, setTheme, setMessage, ready: themeReady && messageReady };
}

export type ShieldSettingsController = ReturnType<typeof useShieldSettings>;
