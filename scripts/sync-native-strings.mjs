import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('..', import.meta.url));
const LANGS = ['tr', 'de', 'es', 'fr'];
const INTEGERS = new Set(['step', 'total', 'count', 'lockingLeft', 'length', 'done', 'FREE_LOCKING_TASKS_PER_DAY', 'doneCount', 'totalDone', 'longest', 'FREE_LOCKING_DAILIES', 'freezesLeft', 'size', 'totalCompleted', 'totalDue', 'completedToday', 'lockingDone', 'value1', 'minutes', 'emergencyPassMinutes', 'selectionCount', 'mins', 'leadMinutes', 'thisWeek', 'lastWeek', 'passesLeft', 'passesPerDay', 'seconds']);
const TEXT = new Set(['duration', 'categories', 'goal', 'appName', 'title', 'value', 'message', 'label', 'pct', 'overallPct', 'time', 'left', 'weekday', 'value2', 'locking', 'emoji', 'premiumName', 'name', 'version', 'number', 'date', 'price', 'cadence', 'dayNumber', 'plan', 'terms', 'cancelDate', 'cancelTime', 'introSpan', 'billed', 'introSpanTotal', 'priceString', 'code', 'identifier', 'percent', 'years', 'hours', 'days', 'months', 'start', 'end', 'unit', 'passes', 'freezes', 'perDay', 'address']);
const SOURCES = [
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/OnboardingScreens.swift', translations: 'scripts/native-strings/onboarding.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/TodayScreen.swift', translations: 'scripts/native-strings/tasks.json' },
  { swift: 'ios/App/App/ShellView.swift', translations: 'scripts/native-strings/tasks.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/UnlockCelebration.swift', translations: 'scripts/native-strings/tasks.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/DailiesScreen.swift', translations: 'scripts/native-strings/dailies.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/StatsScreens.swift', translations: 'scripts/native-strings/stats.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/BlockerScreen.swift', translations: 'scripts/native-strings/blocker.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/BarcodeScannerScreen.swift', translations: 'scripts/native-strings/barcode.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/Reminders.swift', translations: 'scripts/native-strings/settings.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/SettingsScreen.swift', translations: 'scripts/native-strings/settings.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/DismissReasonScreen.swift', translations: 'scripts/native-strings/paywall.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/CloudSyncSettings.swift', translations: 'scripts/native-strings/sync.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/DeviceLayout.swift', translations: 'scripts/native-strings/devices.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/EngagementScreens.swift', translations: 'scripts/native-strings/engagement.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/ScreenTimeScreens.swift', translations: 'scripts/native-strings/engagement.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/ShellTabs.swift', translations: 'scripts/native-strings/tabs.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/ShellChrome.swift', translations: 'scripts/native-strings/shell.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/AppListScreen.swift', translations: 'scripts/native-strings/shell.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/ScheduleSnoozeViews.swift', translations: 'scripts/native-strings/breaks.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/UninstallLock.swift', translations: 'scripts/native-strings/breaks.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/EarlyStop.swift', translations: 'scripts/native-strings/breaks.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/PreRating.swift', translations: 'scripts/native-strings/breaks.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/PreRatingSheet.swift', translations: 'scripts/native-strings/breaks.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/FeedbackPromptSheet.swift', translations: 'scripts/native-strings/feedback-prompt.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/StreakIntroScreen.swift', translations: 'scripts/native-strings/streak-intro.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/SavedDataScreen.swift', translations: 'scripts/native-strings/saved-data.json' },
  { swift: 'ios/App/App/AppShortcuts.swift', translations: 'scripts/native-strings/intents.json' },
];
const TEMPLATES = ['scripts/native-strings/weekly-report.json'];
const COPY = ['scripts/native-strings/paywall-copy.json'];
const CATALOG = 'ios/App/App/Localizable.xcstrings';

function toFormat(text, order, pattern, type = name => (INTEGERS.has(name) ? 'lld' : '@')) {
  return text.replace(pattern, (_, name) => {
    const index = order.indexOf(name);
    if (index < 0) throw new Error(`placeholder ${name} not in the English text: ${text}`);
    if (!INTEGERS.has(name) && !TEXT.has(name)) throw new Error(`placeholder ${name} has no type: add it to INTEGERS or TEXT`);
    return `%${index + 1}$${type(name)}`;
  });
}

function textsFor(key, english, source, web, existing) {
  const braces = english.replace(/\\\((\w+)\)/g, '{$1}');
  if (source && typeof source.web === 'string') {
    if (web.en?.[source.web] !== braces) {
      throw new Error(`${key}: the English is not the web layer's "${source.web}"\n  Swift: ${JSON.stringify(braces)}\n  web:  ${JSON.stringify(web.en?.[source.web])}`);
    }
    return { texts: Object.fromEntries(['en', ...LANGS].map(lang => [lang, web[lang]?.[source.web]])) };
  }
  if (source && typeof source.catalog === 'string') {
    const entry = existing?.[source.catalog]?.localizations;
    const taken = Object.fromEntries(['en', ...LANGS].map(lang => [lang, entry?.[lang]?.stringUnit?.value]));
    if (braces.includes('{')) throw new Error(`${key}: a catalog reference cannot carry a placeholder: ${source.catalog}`);
    if (taken.en !== braces) throw new Error(`${key}: the English is not the catalog's "${source.catalog}"\n  Swift:   ${JSON.stringify(braces)}\n  catalog: ${JSON.stringify(taken.en)}`);
    return { texts: taken, done: true };
  }
  const own = source ?? Object.fromEntries(LANGS.map(lang => [lang, web[lang]?.[key]]));
  return { texts: { en: braces, ...own } };
}

export function nativeEntries(swift, translations, web, existing = {}) {
  const entries = [];
  const re = /(?:String\(localized: |LocalizedStringResource\()"([^"]+)", defaultValue: "((?:[^"\\]|\\.)*)"\)/g;
  const calls = swift.split('String(localized:').length - 1 + swift.split('LocalizedStringResource("').length - 1;
  const found = [...swift.matchAll(re)];
  if (found.length !== calls) throw new Error(`${calls - found.length} String(localized:) or LocalizedStringResource( call(s) not in the form String(localized: "key", defaultValue: "…")`);
  for (const [, key, raw] of found) {
    if (/\\\((?!\w+\))/.test(raw)) throw new Error(`${key}: interpolate a plain name, not an expression`);
    const english = raw.replace(/\\"/g, '"');
    const order = [...english.matchAll(/\\\((\w+)\)/g)].map(m => m[1]);
    const { texts, done } = textsFor(key, english, translations[key], web, existing);
    const values = {};
    for (const lang of ['en', ...LANGS]) {
      const text = texts[lang];
      if (typeof text !== 'string' || !text) throw new Error(`${key}: no ${lang} translation`);
      values[lang] = done ? text : toFormat(text, order, /\{(\w+)\}/g);
    }
    entries.push([key, values]);
  }
  return entries;
}

export function templateEntries(templates) {
  const entries = [];
  for (const [key, source] of Object.entries(templates)) {
    if (key === '_comment') continue;
    if (!source || typeof source !== 'object') throw new Error(`${key}: not a { en, tr, de, es, fr } entry`);
    const english = source.en;
    if (typeof english !== 'string' || !english) throw new Error(`${key}: no en text`);
    const order = [...english.matchAll(/\{(\w+)\}/g)].map(m => m[1]);
    const values = {};
    for (const lang of ['en', ...LANGS]) {
      const text = source[lang];
      if (typeof text !== 'string' || !text) throw new Error(`${key}: no ${lang} translation`);
      values[lang] = toFormat(text, order, /\{(\w+)\}/g, () => '@');
    }
    entries.push([key, values]);
  }
  return entries;
}

export function copyEntries(copy, web) {
  const templates = {};
  for (const [key, source] of Object.entries(copy)) {
    if (key === '_comment') continue;
    if (source && typeof source.web === 'string') {
      const five = { en: web.en?.[source.web] };
      if (typeof five.en !== 'string' || !five.en) throw new Error(`${key}: the web layer has no message "${source.web}"`);
      for (const lang of LANGS) five[lang] = web[lang]?.[source.web];
      templates[key] = five;
    } else {
      templates[key] = source;
    }
  }
  return templateEntries(templates);
}

const web = JSON.parse(readFileSync(`${root}/scripts/native-strings/web-messages.json`, 'utf8'));

const catalogText = readFileSync(`${root}/${CATALOG}`, 'utf8');
const catalog = JSON.parse(catalogText);
function put(key, values) {
  catalog.strings[key] = {
    extractionState: 'manual',
    localizations: Object.fromEntries(['en', ...LANGS].map(lang => [lang, { stringUnit: { state: 'translated', value: values[lang] } }])),
  };
}
for (const { swift: file, translations } of SOURCES) {
  const entries = nativeEntries(
    readFileSync(`${root}/${file}`, 'utf8'),
    JSON.parse(readFileSync(`${root}/${translations}`, 'utf8')),
    web,
    catalog.strings,
  );
  for (const [key, values] of entries) put(key, values);
}
for (const file of TEMPLATES) {
  for (const [key, values] of templateEntries(JSON.parse(readFileSync(`${root}/${file}`, 'utf8')))) put(key, values);
}
for (const file of COPY) {
  for (const [key, values] of copyEntries(JSON.parse(readFileSync(`${root}/${file}`, 'utf8')), web)) put(key, values);
}
const next = JSON.stringify(catalog, null, 2) + '\n';
if (process.argv.includes('--check')) {
  if (next !== catalogText) {
    console.error(`${CATALOG} is out of date: run node scripts/sync-native-strings.mjs`);
    process.exit(1);
  }
  console.log(`${CATALOG} is current`);
} else {
  writeFileSync(`${root}/${CATALOG}`, next);
  console.log(`wrote ${CATALOG}: ${Object.keys(catalog.strings).length} strings`);
}
