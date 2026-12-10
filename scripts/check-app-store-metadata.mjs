#!/usr/bin/env node
// Validates docs/app-store/metadata before anything is uploaded to App Store
// Connect: Apple's length limits, keyword-field formatting, and a few rules
// from AGENTS.md (no keywords repeated from the name/subtitle, no links to a
// domain that isn't ours). Runs in CI and at the start of the upload workflow, so
// a bad edit fails on the PR instead of halfway through an upload.
import { readdirSync, readFileSync, statSync, existsSync } from 'node:fs';
import { join } from 'node:path';

const ROOT = process.argv[2] ?? 'docs/app-store/metadata';

const LIMITS = {
  'name.txt': 30,
  'subtitle.txt': 30,
  'keywords.txt': 100,
  'promotional_text.txt': 170,
  'description.txt': 4000,
  'release_notes.txt': 4000,
};
// App Store Connect measures the keyword field in bytes (UTF-8), not
// characters: "ç", "ü" or "ğ" take two, so a Turkish or French list that
// fits 100 characters can still be refused.
const BYTE_LIMITS = { 'keywords.txt': 100 };
const URL_FILES = ['support_url.txt', 'privacy_url.txt', 'marketing_url.txt'];
// Domains that aren't ours (roadmap D8). Never link to them.
const FORBIDDEN = [/tasklockapp\.com/i];

const errors = [];
const fail = (msg) => errors.push(msg);

if (!existsSync(ROOT)) {
  console.error(`No metadata folder at ${ROOT}`);
  process.exit(1);
}

const locales = readdirSync(ROOT).filter((d) => statSync(join(ROOT, d)).isDirectory());
if (locales.length === 0) fail(`No locale folders in ${ROOT}`);

for (const locale of locales) {
  const dir = join(ROOT, locale);
  const read = (f) => (existsSync(join(dir, f)) ? readFileSync(join(dir, f), 'utf8') : null);

  for (const [file, limit] of Object.entries(LIMITS)) {
    const text = read(file);
    if (text === null) continue;
    const len = [...text.trim()].length;
    if (len === 0) fail(`${locale}/${file} is empty; delete it instead so the store value is left alone`);
    if (len > limit) fail(`${locale}/${file} is ${len} characters; the limit is ${limit}`);
  }

  for (const [file, limit] of Object.entries(BYTE_LIMITS)) {
    const text = read(file);
    if (text === null) continue;
    const bytes = Buffer.byteLength(text.trim(), 'utf8');
    if (bytes > limit) fail(`${locale}/${file} is ${bytes} bytes; the limit is ${limit} bytes`);
  }

  for (const file of readdirSync(dir)) {
    const text = read(file) ?? '';
    for (const re of FORBIDDEN) {
      if (re.test(text)) fail(`${locale}/${file} mentions ${re.source.replace(/\\/g, '')}, which is not our domain`);
    }
  }

  for (const file of URL_FILES) {
    const url = read(file)?.trim();
    if (url != null && !/^https:\/\/\S+$/.test(url)) fail(`${locale}/${file} must be a single https URL`);
  }

  const keywords = read('keywords.txt');
  if (keywords !== null) {
    const raw = keywords.trim();
    if (/,\s/.test(raw)) fail(`${locale}/keywords.txt: no spaces after commas (they count against the 100 characters)`);
    const terms = raw.split(',').map((t) => t.trim().toLowerCase()).filter(Boolean);
    const dupes = terms.filter((t, i) => terms.indexOf(t) !== i);
    if (dupes.length) fail(`${locale}/keywords.txt repeats: ${[...new Set(dupes)].join(', ')}`);
    // Apple already indexes the name and subtitle; repeating their words wastes the field.
    const visible = `${read('name.txt') ?? ''} ${read('subtitle.txt') ?? ''}`
      .toLowerCase()
      .split(/[^\p{L}\p{N}]+/u)
      .filter((w) => w.length > 2);
    const wasted = terms.filter((t) => visible.includes(t));
    if (wasted.length) fail(`${locale}/keywords.txt repeats words from the name/subtitle: ${wasted.join(', ')}`);
  }
}

if (errors.length) {
  console.error('App Store metadata check failed:\n' + errors.map((e) => `  - ${e}`).join('\n'));
  process.exit(1);
}
console.log(`App Store metadata OK (${locales.join(', ')})`);
