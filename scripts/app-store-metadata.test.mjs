// The App Store metadata check (scripts/check-app-store-metadata.mjs), run as
// CI and the upload workflow run it: the files in the repo pass, and the
// rules it exists for fail a folder that breaks them. Also what the rename
// (D6, P2-07b) put in the files: every locale proposes a store name
// (`name.txt`, uploaded by fastlane deliver), and the name starts with the
// display name the app shows under its icon. en-US alone puts the search
// phrase first and ends with the display name (Ali, 2026-12-22).
import { describe, it, expect, afterEach } from 'vitest';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, mkdirSync, writeFileSync, readFileSync, readdirSync, statSync, rmSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = fileURLToPath(new URL('..', import.meta.url));
const SCRIPT = join(ROOT, 'scripts', 'check-app-store-metadata.mjs');
const METADATA = join(ROOT, 'docs', 'app-store', 'metadata');
const LOCALES = ['en-US', 'tr', 'de-DE', 'es-ES', 'fr-FR'];
/** English-only localizations the US storefront also indexes for search: their names, subtitles and keywords are extra US keyword space. */
const US_SEARCH = ['es-MX', 'pt-BR', 'ru', 'ko', 'zh-Hans', 'zh-Hant', 'vi', 'ar-SA'];
const ALL = [...LOCALES, ...US_SEARCH];

const displayName = /^[ \t]*static let displayName = "([^"\\]*)"[ \t]*$/m.exec(
  readFileSync(join(ROOT, 'ios/App/Shared/TaskLockShared.swift'), 'utf8'),
)?.[1];

/** Runs the check on a folder: its exit code and what it printed. */
function check(folder) {
  const run = spawnSync(process.execPath, [SCRIPT, folder], { encoding: 'utf8' });
  return { code: run.status, out: `${run.stdout}${run.stderr}` };
}

const made = [];
/** A metadata folder with one locale holding the given files. */
function folder(files) {
  const root = mkdtempSync(join(tmpdir(), 'metadata-'));
  made.push(root);
  mkdirSync(join(root, 'en-US'));
  for (const [file, text] of Object.entries(files)) writeFileSync(join(root, 'en-US', file), text);
  return root;
}
afterEach(() => {
  while (made.length) rmSync(made.pop(), { recursive: true, force: true });
});

describe('the App Store metadata check', () => {
  it('passes the files in the repo', () => {
    const { code, out } = check(METADATA);
    expect(out).toContain('App Store metadata OK');
    expect(code).toBe(0);
  });

  it('counts the keyword field in bytes', () => {
    // 99 characters, 102 bytes: three of them take two bytes in UTF-8.
    const keywords = `${'a'.repeat(90)},çüğ,bbbb`;
    expect([...keywords].length).toBeLessThanOrEqual(100);
    const { code, out } = check(folder({ 'keywords.txt': keywords }));
    expect(out).toContain('102 bytes');
    expect(code).toBe(1);
  });

  it('refuses a store name over 30 characters', () => {
    const { code, out } = check(folder({ 'name.txt': 'N'.repeat(31) }));
    expect(out).toContain('name.txt is 31 characters');
    expect(code).toBe(1);
  });

  it('refuses a keyword the name already holds', () => {
    const { code, out } = check(folder({ 'name.txt': 'Brand: Tasks Before Apps', 'keywords.txt': 'focus,tasks' }));
    expect(out).toContain('repeats words from the name/subtitle: tasks');
    expect(code).toBe(1);
  });
});

describe('the store names (D6)', () => {
  it('are the five locales and the US search locales, and no other folder is there', () => {
    const folders = readdirSync(METADATA).filter((d) => statSync(join(METADATA, d)).isDirectory());
    expect(folders.sort()).toEqual([...ALL].sort());
  });

  it('start with the display name the app shows under its icon, and end with it in en-US', () => {
    expect(displayName).toBeTruthy();
    for (const locale of ALL) {
      const name = readFileSync(join(METADATA, locale, 'name.txt'), 'utf8').trim();
      const placed = locale === 'en-US' ? name.endsWith(`: ${displayName}`) : name.startsWith(displayName);
      expect(placed, `${locale}: ${name}`).toBe(true);
      expect(name.length, locale).toBeGreaterThan(displayName.length);
    }
  });

  it('say the name in every description', () => {
    for (const locale of ALL) {
      const description = readFileSync(join(METADATA, locale, 'description.txt'), 'utf8');
      expect(description.startsWith(displayName), locale).toBe(true);
    }
  });
});
