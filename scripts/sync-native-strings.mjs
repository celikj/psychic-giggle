// Writes the native strings into ios/App/App/Localizable.xcstrings (roadmap
// P2-07, P3-01b, P2-06b): every `String(localized: "key", defaultValue: "…")` in the
// Swift files below, in English from the Swift source and in tr, de, es and
// fr from the translations file named next to each, or, for keys the web
// layer already has, from src/lib/messages.
//
// Swift interpolations become positional format specifiers in the order the
// English text has them: `%N$lld` for the integers below, `%N$@` otherwise.
// Translations name the same placeholders as `{name}`.
//
// A translations file maps each key to one of:
//   { "tr": "…", "de": "…", "es": "…", "fr": "…" }   its own translations;
//   { "web": "<message key>" }                        the web layer's message of that
//                                                      key (src/lib/messages/<lang>.ts):
//                                                      its translations are taken, and the
//                                                      script stops when the English in the
//                                                      Swift file is not that message verbatim;
//   { "catalog": "<catalog key>" }                    another native screen's sentence, already in
//                                                      the catalog under that key: its entry is
//                                                      taken whole, English included;
//   nothing                                           a key the web layer has under the same name.
//
// A screen whose view is in TaskLockKit and looks its keys up by name (the
// weekly report, P2-06b) has no String(localized:) call to read the English
// from. Its file under TEMPLATES maps each key to
//   { "en": "…", "tr": "…", "de": "…", "es": "…", "fr": "…" }
// with the English itself, spelled with `{name}` placeholders. Every
// placeholder of such a file is text (`%N$@`): the screen formats its
// numbers itself, and a translation may reorder them.
//
// The paywall's copy is looked up by name from two Swift dictionaries
// (PaywallText.templates, the kit's PaywallCopy.english), so it has no
// String(localized:) call either, and its English is the Swift table's
// (scripts/paywall-copy.test.mjs holds the catalog to it). Its file under
// COPY maps each key to
//   { "en": "…", "tr": "…", "de": "…", "es": "…", "fr": "…" }   its own translations;
//   { "web": "<message key>" }                        the frozen web message with that English:
//                                                      its five languages are taken.
// Every placeholder there is text too: the paywall names the specifiers
// again and fills them as strings (PaywallCopy.named, PaywallText.text).
//
//   node scripts/sync-native-strings.mjs           # write
//   node scripts/sync-native-strings.mjs --check   # exit 1 if the catalog is stale
//
// Since P3-08 (the web build deleted) the web layer's messages live frozen in
// scripts/native-strings/web-messages.json, snapped from src/lib/messages
// when src/ went away; the script stops when a Swift English is not the
// frozen message verbatim, so the pairing cannot drift either way.
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('..', import.meta.url));
const LANGS = ['tr', 'de', 'es', 'fr'];
// Every placeholder name, with its type: an integer (`%lld`) or text (`%@`).
// A name that is not listed stops the script, so a new number is never
// written as text (or the other way round), which garbles or crashes at runtime.
// (In a templates or copy file every placeholder is text whatever its name:
// those screens format their numbers themselves.)
const INTEGERS = new Set(['step', 'total', 'count', 'lockingLeft', 'length', 'done', 'FREE_LOCKING_TASKS_PER_DAY', 'doneCount', 'totalDone', 'longest', 'FREE_LOCKING_DAILIES', 'freezesLeft', 'size', 'totalCompleted', 'totalDue', 'completedToday', 'lockingDone', 'value1', 'minutes', 'emergencyPassMinutes', 'selectionCount', 'mins', 'leadMinutes', 'thisWeek', 'lastWeek', 'passesLeft', 'passesPerDay', 'seconds']);
// The paywall's names (paywall-copy.json) are filled as strings by PaywallText.text, `count` included.
const TEXT = new Set(['duration', 'categories', 'goal', 'appName', 'title', 'value', 'message', 'label', 'pct', 'overallPct', 'time', 'left', 'weekday', 'value2', 'locking', 'emoji', 'premiumName', 'name', 'version', 'number', 'date', 'price', 'cadence', 'dayNumber', 'plan', 'terms', 'cancelDate', 'cancelTime', 'introSpan', 'billed', 'introSpanTotal', 'priceString', 'code', 'identifier', 'percent', 'years', 'hours', 'days', 'months', 'start', 'end', 'unit', 'passes', 'freezes', 'perDay']);
// Every Swift file whose strings are in the catalog, and where its other languages come from.
const SOURCES = [
  // P3-22: the first run's screens live in the kit, over `OnboardingModel`; the App target only hosts them.
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/OnboardingScreens.swift', translations: 'scripts/native-strings/onboarding.json' },
  { swift: 'ios/App/App/TasksScreen.swift', translations: 'scripts/native-strings/tasks.json' },
  { swift: 'ios/App/App/ShellView.swift', translations: 'scripts/native-strings/tasks.json' },
  // P3-02: the Dailies screen lives in the kit, so a new screen needs no project file entry (the Habits screen went with P3-19).
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/DailiesScreen.swift', translations: 'scripts/native-strings/dailies.json' },
  // P3-03: the stats live in the kit, so a new screen needs no project file entry.
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/StatsScreens.swift', translations: 'scripts/native-strings/stats.json' },
  // P3-04b: the Blocker screen lives in the kit too.
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/BlockerScreen.swift', translations: 'scripts/native-strings/blocker.json' },
  // P3-05: the barcode scanner cover, every line a web message.
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/BarcodeScannerScreen.swift', translations: 'scripts/native-strings/barcode.json' },
  // P3-06: the reminders' copy and the Settings tab's (with the block screen's card), every line a web message.
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/Reminders.swift', translations: 'scripts/native-strings/settings.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/SettingsScreen.swift', translations: 'scripts/native-strings/settings.json' },
  // P3-08's fix round: the dismiss-reason question, every line a web message (its keys are the web layer's, so the file needs no entries).
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/DismissReasonScreen.swift', translations: 'scripts/native-strings/paywall.json' },
  // iCloud sync: the Settings switch, its status line and the About page's note, native copy.
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/CloudSyncSettings.swift', translations: 'scripts/native-strings/sync.json' },
  // The iPad layout: the Mac notice and the iPad tip, in the kit so the screenshot tests can draw them.
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/DeviceLayout.swift', translations: 'scripts/native-strings/devices.json' },
  // P3-14: the engagement pack's screens, native copy.
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/EngagementScreens.swift', translations: 'scripts/native-strings/engagement.json' },
  // P3-15: the screen time page around the report extension's view.
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/ScreenTimeScreens.swift', translations: 'scripts/native-strings/engagement.json' },
  // P3-19: the tab screens around the existing ones (Today, Blocks, Stats, Sleep).
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/ShellTabs.swift', translations: 'scripts/native-strings/tabs.json' },
  // P3-20: a schedule's break, the uninstall lock and the rating sheet, native copy.
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/ScheduleSnoozeViews.swift', translations: 'scripts/native-strings/breaks.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/UninstallLock.swift', translations: 'scripts/native-strings/breaks.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/PreRating.swift', translations: 'scripts/native-strings/breaks.json' },
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/PreRatingSheet.swift', translations: 'scripts/native-strings/breaks.json' },
  // P3-21: the one-time streak introduction, native copy.
  { swift: 'ios/App/TaskLockKit/Sources/TaskLockKit/StreakIntroScreen.swift', translations: 'scripts/native-strings/streak-intro.json' },
  // Siri and Shortcuts: the intents' titles and spoken answers.
  { swift: 'ios/App/App/AppShortcuts.swift', translations: 'scripts/native-strings/intents.json' },
];
// Every templates file: the English in the file itself, every placeholder text.
const TEMPLATES = ['scripts/native-strings/weekly-report.json'];
// Every copy file: keys a screen looks up by name from a Swift dictionary, each with its own five languages or the web layer's message of that English.
const COPY = ['scripts/native-strings/paywall-copy.json'];
const CATALOG = 'ios/App/App/Localizable.xcstrings';

/** `\(name)` or `{name}` -> `%N$type`, N from the English order. `type` names a placeholder's specifier; the default is the integer ones, text for the rest. */
function toFormat(text, order, pattern, type = name => (INTEGERS.has(name) ? 'lld' : '@')) {
  return text.replace(pattern, (_, name) => {
    const index = order.indexOf(name);
    if (index < 0) throw new Error(`placeholder ${name} not in the English text: ${text}`);
    if (!INTEGERS.has(name) && !TEXT.has(name)) throw new Error(`placeholder ${name} has no type: add it to INTEGERS or TEXT`);
    return `%${index + 1}$${type(name)}`;
  });
}

/** Where each language's text of a key comes from. `done` is set when the texts are already the catalog's format strings. */
function textsFor(key, english, source, web, existing) {
  // The English as the web layer spells it: `\(name)` becomes `{name}`.
  const braces = english.replace(/\\\((\w+)\)/g, '{$1}');
  if (source && typeof source.web === 'string') {
    if (web.en?.[source.web] !== braces) {
      throw new Error(`${key}: the English is not the web layer's "${source.web}"\n  Swift: ${JSON.stringify(braces)}\n  web:  ${JSON.stringify(web.en?.[source.web])}`);
    }
    return { texts: Object.fromEntries(['en', ...LANGS].map(lang => [lang, web[lang]?.[source.web]])) };
  }
  if (source && typeof source.catalog === 'string') {
    // Another native screen's sentence, already in the catalog: same key, same text, its translations.
    const entry = existing?.[source.catalog]?.localizations;
    const taken = Object.fromEntries(['en', ...LANGS].map(lang => [lang, entry?.[lang]?.stringUnit?.value]));
    if (braces.includes('{')) throw new Error(`${key}: a catalog reference cannot carry a placeholder: ${source.catalog}`);
    if (taken.en !== braces) throw new Error(`${key}: the English is not the catalog's "${source.catalog}"\n  Swift:   ${JSON.stringify(braces)}\n  catalog: ${JSON.stringify(taken.en)}`);
    return { texts: taken, done: true };
  }
  const own = source ?? Object.fromEntries(LANGS.map(lang => [lang, web[lang]?.[key]]));
  return { texts: { en: braces, ...own } };
}

/** `translations` is the Swift file's translations file, `web` the web layer's messages, `existing` the catalog's entries. */
export function nativeEntries(swift, translations, web, existing = {}) {
  const entries = [];
  // An App Intent's metadata (its title, a parameter's) is a `LocalizedStringResource("key", defaultValue: "…")`: read the same way.
  const re = /(?:String\(localized: |LocalizedStringResource\()"([^"]+)", defaultValue: "((?:[^"\\]|\\.)*)"\)/g;
  const calls = swift.split('String(localized:').length - 1 + swift.split('LocalizedStringResource("').length - 1;
  const found = [...swift.matchAll(re)];
  // A call this pattern doesn't read (another argument, a variable key) would silently stay English.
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

/** A templates file (`TEMPLATES`): each key's five languages, every `{name}` as `%N$@` in the order the English has it. `_comment` is the file's own. */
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

/** A copy file (`COPY`): as a templates file, except that a key may name the web layer's message with its English (`{ "web": "<message key>" }`), whose five languages are taken then. `_comment` is the file's own. */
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
/** Writes one key's five languages as a manual entry of the catalog. */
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
