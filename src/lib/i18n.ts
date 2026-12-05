import en from './messages/en';
import tr from './messages/tr';
import de from './messages/de';
import es from './messages/es';
import fr from './messages/fr';

export const supportedLocales = ['en', 'tr', 'de', 'es', 'fr'] as const;
export type Locale = (typeof supportedLocales)[number];

const catalogs: Record<Locale, Record<keyof typeof en, string>> = { en, tr, de, es, fr };

export function msg(key: keyof typeof en, values: Record<string, unknown> = {}, locale = getDeviceLocale()): string {
  return (catalogs[locale][key] ?? en[key]).replace(/\{(\w+)\}/g, (placeholder, name: string) => {
    const value = values[name];
    if (typeof value === 'number') return new Intl.NumberFormat(locale).format(value);
    return value == null ? placeholder : String(value);
  });
}

export function weekdayLabels(width: 'narrow' | 'short' | 'long', locale = getDeviceLocale()): string[] {
  const format = new Intl.DateTimeFormat(locale, { weekday: width, timeZone: 'UTC' });
  return Array.from({ length: 7 }, (_, day) => format.format(new Date(Date.UTC(2024, 0, 7 + day))));
}

export function getDeviceLocale(language = typeof navigator === 'undefined' ? 'en' : navigator.language): Locale {
  const primary = language.toLowerCase().split('-')[0];
  return supportedLocales.find(locale => locale === primary) ?? 'en';
}

type PluralKey = {
  [Key in keyof typeof en]: Key extends `${infer Base}.one` ? Extract<Base, keyof typeof en> : never
}[keyof typeof en];

export function pluralMessage(
  key: PluralKey,
  count: number,
  values: Record<string, unknown>,
  locale = getDeviceLocale(),
): string {
  const category = new Intl.PluralRules(locale).select(count);
  return msg(category === 'one' ? `${key}.one` : key, values, locale);
}

export function formatPercent(percent: number, locale = getDeviceLocale()): string {
  return new Intl.NumberFormat(locale, { style: 'percent' }).format(percent / 100);
}
