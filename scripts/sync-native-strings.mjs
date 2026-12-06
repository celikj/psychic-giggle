// Writes the native onboarding's strings into ios/App/App/Localizable.xcstrings
// (roadmap P2-07): every `String(localized: "key", defaultValue: "…")` in
// ios/App/App/NativeOnboarding.swift, in English from the Swift source and in
// tr, de, es and fr from scripts/native-strings/onboarding.json, or, for keys
// the web layer already has (the Screen Time messages), from src/lib/messages.
//
// Swift interpolations become positional format specifiers in the order the
// English text has them: `%N$lld` for the integers below, `%N$@` otherwise.
// Translations name the same placeholders as `{name}`.
//
//   node scripts/sync-native-strings.mjs           # write
//   node scripts/sync-native-strings.mjs --check   # exit 1 if the catalog is stale
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { build } from 'esbuild';

const root = fileURLToPath(new URL('..', import.meta.url));
const LANGS = ['tr', 'de', 'es', 'fr'];
// Every placeholder name, with its type: an integer (`%lld`) or text (`%@`).
// A name that is not listed stops the script, so a new number is never
// written as text (or the other way round), which garbles or crashes at runtime.
const INTEGERS = new Set(['step', 'total', 'count']);
const TEXT = new Set(['duration', 'categories', 'goal', 'appName']);
const SWIFT = 'ios/App/App/NativeOnboarding.swift';
const CATALOG = 'ios/App/App/Localizable.xcstrings';

async function loadModule(entry) {
  const bundled = await build({ entryPoints: [`${root}/${entry}`], bundle: true, format: 'esm', platform: 'node', write: false, logLevel: 'warning' });
  return import(`data:text/javascript;base64,${Buffer.from(bundled.outputFiles[0].text).toString('base64')}`);
}

/** `\(name)` or `{name}` -> `%N$type`, N from the English order. */
function toFormat(text, order, pattern) {
  return text.replace(pattern, (_, name) => {
    const index = order.indexOf(name);
    if (index < 0) throw new Error(`placeholder ${name} not in the English text: ${text}`);
    if (!INTEGERS.has(name) && !TEXT.has(name)) throw new Error(`placeholder ${name} has no type: add it to INTEGERS or TEXT`);
    return `%${index + 1}$${INTEGERS.has(name) ? 'lld' : '@'}`;
  });
}

export function nativeEntries(swift, translations, web) {
  const entries = [];
  const re = /String\(localized: "([^"]+)", defaultValue: "((?:[^"\\]|\\.)*)"\)/g;
  const calls = swift.split('String(localized:').length - 1;
  const found = [...swift.matchAll(re)];
  // A call this pattern doesn't read (another argument, a variable key) would silently stay English.
  if (found.length !== calls) throw new Error(`${calls - found.length} String(localized:) call(s) not in the form String(localized: "key", defaultValue: "…")`);
  for (const [, key, raw] of found) {
    if (/\\\((?!\w+\))/.test(raw)) throw new Error(`${key}: interpolate a plain name, not an expression`);
    const english = raw.replace(/\\"/g, '"');
    const order = [...english.matchAll(/\\\((\w+)\)/g)].map(m => m[1]);
    const source = translations[key] ?? Object.fromEntries(LANGS.map(lang => [lang, web[lang]?.[key]]));
    const values = { en: toFormat(english, order, /\\\((\w+)\)/g) };
    for (const lang of LANGS) {
      const text = source?.[lang];
      if (typeof text !== 'string' || !text) throw new Error(`${key}: no ${lang} translation`);
      values[lang] = toFormat(text, order, /\{(\w+)\}/g);
    }
    entries.push([key, values]);
  }
  return entries;
}

const swift = readFileSync(`${root}/${SWIFT}`, 'utf8');
const translations = JSON.parse(readFileSync(`${root}/scripts/native-strings/onboarding.json`, 'utf8'));
const web = {};
for (const lang of LANGS) web[lang] = (await loadModule(`src/lib/messages/${lang}.ts`)).default;

const catalogText = readFileSync(`${root}/${CATALOG}`, 'utf8');
const catalog = JSON.parse(catalogText);
for (const [key, values] of nativeEntries(swift, translations, web)) {
  catalog.strings[key] = {
    extractionState: 'manual',
    localizations: Object.fromEntries(['en', ...LANGS].map(lang => [lang, { stringUnit: { state: 'translated', value: values[lang] } }])),
  };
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
