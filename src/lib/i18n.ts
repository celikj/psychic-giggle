import en from './messages/en';
import tr from './messages/tr';
import de from './messages/de';
import es from './messages/es';
import fr from './messages/fr';

export const supportedLocales = ['en', 'tr', 'de', 'es', 'fr'] as const;
export type Locale = (typeof supportedLocales)[number];

const catalogs: Record<Locale, Record<keyof typeof en, string>> = { en, tr, de, es, fr };

export function msg(key: keyof typeof en, values: Record<string, unknown> = {}, locale = getDeviceLanguageTag()): string {
  return (catalogs[getDeviceLocale(locale)][key] ?? en[key]).replace(/\{(\w+)\}/g, (placeholder, name: string) => {
    const value = values[name];
    if (typeof value === 'number') return new Intl.NumberFormat(locale).format(value);
    return value == null ? placeholder : String(value);
  });
}

export function weekdayLabels(width: 'narrow' | 'short' | 'long', locale = getDeviceLanguageTag()): string[] {
  const format = new Intl.DateTimeFormat(locale, { weekday: width, timeZone: 'UTC' });
  return Array.from({ length: 7 }, (_, day) => format.format(new Date(Date.UTC(2024, 0, 7 + day))));
}

export function getDeviceLanguageTag(
  preferred = typeof navigator === 'undefined' ? [] : navigator.languages,
  fallback = typeof navigator === 'undefined' ? 'en-US' : navigator.language,
): string {
  for (const tag of [...preferred, fallback]) {
    const primary = tag.toLowerCase().split('-')[0];
    if (!supportedLocales.some(locale => locale === primary)) continue;
    try {
      return Intl.getCanonicalLocales(tag)[0];
    } catch {
      // Ignore malformed preferences and try the next language.
    }
  }
  return 'en-US';
}

export function getDeviceLocale(language = getDeviceLanguageTag()): Locale {
  const primary = language.toLowerCase().split('-')[0];
  return supportedLocales.find(locale => locale === primary) ?? 'en';
}

export function formatTime(time: string, locale = getDeviceLanguageTag()): string {
  const [hour, minute] = time.split(':').map(Number);
  const date = new Date(Date.UTC(2024, 0, 1, hour, minute));
  return new Intl.DateTimeFormat(locale, { hour: 'numeric', minute: '2-digit', timeZone: 'UTC' }).format(date);
}

type PluralKey = {
  [Key in keyof typeof en]: Key extends `${infer Base}.one` ? Extract<Base, keyof typeof en> : never
}[keyof typeof en];

export function pluralMessage(
  key: PluralKey,
  count: number,
  values: Record<string, unknown>,
  locale = getDeviceLanguageTag(),
): string {
  const category = new Intl.PluralRules(locale).select(count);
  return msg(category === 'one' ? `${key}.one` : key, values, locale);
}

export function formatPercent(percent: number, locale = getDeviceLanguageTag()): string {
  return new Intl.NumberFormat(locale, { style: 'percent' }).format(percent / 100);
}
