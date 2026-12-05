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

export const translations = {
  en: {
    // Nav
    tasks: 'To-Dos',
    dailies: 'Dailies',
    habits: 'Habits',
    blocker: 'Blocker',
    settings: 'Settings',

    // Tasks View
    appsUnlocked: 'Apps Unlocked',
    leftToUnlock: 'left to unlock',
    tasksComplete: 'tasks complete',
    addTask: 'Add task',
    editTask: 'Edit Task',
    newTask: 'New Task',
    taskTitle: 'Task title...',
    priority: 'Priority',
    low: 'Low',
    med: 'Med',
    high: 'High',
    locksApps: 'Locks apps until done',
    save: 'Save',
    overdue: 'Overdue',
    moveAllToToday: 'Move all to today',
    moveToToday: 'Move to today',

    // Dailies View
    dailiesTitle: 'Dailies',
    dailiesSubtitle: 'Routines and gates',
    addDaily: 'Add daily',
    editDaily: 'Edit Daily',
    newDaily: 'New Daily',
    dailyTitle: 'Daily title...',
    repeat: 'Repeat',
    everyday: 'Everyday',
    weekdays: 'Weekdays',
    weekends: 'Weekends',
    when: 'When',
    anyTime: 'Any time',
    morning: 'Morning (Before 12 PM)',
    evening: 'Evening (After 6 PM)',

    // Habits View
    habitsTitle: 'Habits',
    habitsSubtitle: 'Build good behaviors',
    addHabit: 'Add habit',
    editHabit: 'Edit Habit',
    newHabit: 'New Habit',
    habitTitle: 'Habit title...',

    // Blocker View
    blockerTitle: 'Blocker',
    blockerSubtitle: 'Focus on what matters',
    focusSession: 'Focus Session',
    scheduledBlocks: 'Scheduled Blocks',

    // Settings
    settingsTitle: 'Settings',
    settingsSubtitle: 'Your data, your device',
    language: 'Language',
    autoBackup: 'Auto Backup',
  },
  tr: {
    // Nav
    tasks: 'Görevler',
    dailies: 'Günlük görevler',
    habits: 'Alışkanlıklar',
    blocker: 'Engelleyici',
    settings: 'Ayarlar',

    // Tasks View
    appsUnlocked: 'Uygulamalar Açık',
    leftToUnlock: 'kaldı',
    tasksComplete: 'görev tamamlandı',
    addTask: 'Görev ekle',
    editTask: 'Görevi Düzenle',
    newTask: 'Yeni Görev',
    taskTitle: 'Görev adı...',
    priority: 'Öncelik',
    low: 'Düşük',
    med: 'Orta',
    high: 'Yüksek',
    locksApps: 'Bitene kadar uygulamaları kilitler',
    save: 'Kaydet',
    overdue: 'Gecikmiş',
    moveAllToToday: 'Hepsini bugüne taşı',
    moveToToday: 'Bugüne taşı',

    // Dailies View
    dailiesTitle: 'Günlükler',
    dailiesSubtitle: 'Rutinler',
    addDaily: 'Günlük ekle',
    editDaily: 'Günlüğü Düzenle',
    newDaily: 'Yeni Günlük',
    dailyTitle: 'Günlük adı...',
    repeat: 'Tekrar',
    everyday: 'Her gün',
    weekdays: 'Hafta içi',
    weekends: 'Hafta sonu',
    when: 'Zaman',
    anyTime: 'Herhangi bir zaman',
    morning: 'Sabah (12:00 öncesi)',
    evening: 'Akşam (18:00 sonrası)',

    // Habits View
    habitsTitle: 'Alışkanlıklar',
    habitsSubtitle: 'İyi davranışlar edin',
    addHabit: 'Alışkanlık ekle',
    editHabit: 'Alışkanlığı Düzenle',
    newHabit: 'Yeni Alışkanlık',
    habitTitle: 'Alışkanlık adı...',

    // Blocker View
    blockerTitle: 'Engelleyici',
    blockerSubtitle: 'Önemli olana odaklan',
    focusSession: 'Odak Oturumu',
    scheduledBlocks: 'Zamanlanmış Bloklar',

    // Settings
    settingsTitle: 'Ayarlar',
    settingsSubtitle: 'Verileriniz, cihazınız',
    language: 'Dil',
    autoBackup: 'Otomatik Yedek',
  }
};

type StringKey = keyof typeof translations.en;

const navigation = {
  de: { tasks: 'Aufgaben', dailies: 'Tägliche Aufgaben', habits: 'Gewohnheiten', blocker: 'Sperre', settings: 'Einstellungen', settingsTitle: 'Einstellungen', settingsSubtitle: 'Deine Daten, dein Gerät', appsUnlocked: 'Apps freigegeben', leftToUnlock: 'bis zur Freigabe', tasksComplete: 'Aufgaben erledigt' },
  es: { tasks: 'Tareas', dailies: 'Tareas diarias', habits: 'Hábitos', blocker: 'Bloqueo', settings: 'Ajustes', settingsTitle: 'Ajustes', settingsSubtitle: 'Tus datos, tu dispositivo', appsUnlocked: 'Apps desbloqueadas', leftToUnlock: 'para desbloquear', tasksComplete: 'tareas hechas' },
  fr: { tasks: 'Tâches', dailies: 'Tâches quotidiennes', habits: 'Habitudes', blocker: 'Blocage', settings: 'Réglages', settingsTitle: 'Réglages', settingsSubtitle: 'Tes données, ton appareil', appsUnlocked: 'Apps débloquées', leftToUnlock: 'avant le déblocage', tasksComplete: 'tâches terminées' },
} satisfies Record<'de' | 'es' | 'fr', Partial<Record<StringKey, string>>>;

export function t(locale: Locale, key: StringKey): string {
  const strings: Partial<Record<StringKey, string>> = locale === 'en' || locale === 'tr' ? translations[locale] : navigation[locale];
  return strings[key] ?? translations.en[key];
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
