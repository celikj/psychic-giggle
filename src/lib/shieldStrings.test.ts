/**
 * The block screen's copy lives in ios/App/ShieldConfig/Localizable.xcstrings
 * (English now; tr/de/es/fr come from roadmap P1-08b). ShieldContent.swift
 * looks every string up by key and passes the English text along as a
 * fallback for a build without the catalog. These tests keep the two in step
 * and guard the things translators and the shield rely on.
 */
import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const ROOT = fileURLToPath(new URL('../..', import.meta.url));
const swift = readFileSync(ROOT + 'ios/App/ShieldConfig/ShieldContent.swift', 'utf8');
const catalog = JSON.parse(readFileSync(ROOT + 'ios/App/ShieldConfig/Localizable.xcstrings', 'utf8')) as {
  sourceLanguage: string;
  version: string;
  strings: Record<string, {
    comment?: string;
    extractionState?: string;
    localizations?: Record<string, {
      stringUnit?: { state: string; value: string };
      variations?: { plural?: Record<string, { stringUnit: { state: string; value: string } }> };
    }>;
  }>;
};

const STR = String.raw`"((?:[^"\\]|\\.)*)"`;
const unescape = (s: string) => JSON.parse(`"${s}"`) as string;

/** key -> English fallback(s) as written in Swift. */
const singles = new Map<string, string>();
const plurals = new Map<string, { one: string; other: string }>();
for (const m of swift.matchAll(new RegExp(String.raw`\bL\(${STR},\s*${STR}\)`, 'g'))) {
  singles.set(m[1], unescape(m[2]));
}
for (const m of swift.matchAll(new RegExp(String.raw`\bP\(${STR},\s*[^,]+,\s*one:\s*${STR},\s*other:\s*${STR}\)`, 'g'))) {
  plurals.set(m[1], { one: unescape(m[2]), other: unescape(m[3]) });
}

/** Every value of an entry in one language: the string, or each plural variant. */
function values(key: string, lang: string): string[] {
  const loc = catalog.strings[key]?.localizations?.[lang];
  if (!loc) return [];
  if (loc.stringUnit) return [loc.stringUnit.value];
  return Object.values(loc.variations?.plural ?? {}).map(v => v.stringUnit.value);
}

/** Format specifiers in a string, positional ones normalized, sorted. */
function specifiers(s: string): string[] {
  const found = [...s.matchAll(/%(?:(\d+)\$)?(lld|ld|d|@)/g)].map((m, i) => `${m[1] ?? i + 1}:${m[2]}`);
  return found.sort();
}

describe('shield String Catalog', () => {
  it('is an English-source catalog', () => {
    expect(catalog.sourceLanguage).toBe('en');
    expect(catalog.version).toBe('1.0');
  });

  it('finds the Swift lookups (sanity)', () => {
    expect(singles.size).toBeGreaterThan(30);
    expect(plurals.size).toBeGreaterThanOrEqual(4);
  });

  it('has every key the shield looks up, with the same English as the Swift fallback', () => {
    for (const [key, english] of singles) {
      expect(catalog.strings[key]?.localizations?.en?.stringUnit?.value, key).toBe(english);
    }
    for (const [key, { one, other }] of plurals) {
      const plural = catalog.strings[key]?.localizations?.en?.variations?.plural;
      expect(plural?.one?.stringUnit.value, `${key} (one)`).toBe(one);
      expect(plural?.other?.stringUnit.value, `${key} (other)`).toBe(other);
    }
  });

  it('has no keys the shield doesn\'t use', () => {
    const used = new Set([...singles.keys(), ...plurals.keys()]);
    expect(Object.keys(catalog.strings).filter(k => !used.has(k))).toEqual([]);
  });

  it('explains every string to translators and keeps keys out of Xcode\'s extraction', () => {
    for (const [key, entry] of Object.entries(catalog.strings)) {
      expect(entry.comment?.trim(), key).toBeTruthy();
      expect(entry.extractionState, key).toBe('manual');
    }
  });

  it('has every shield message in each supported language', () => {
    for (const key of Object.keys(catalog.strings)) {
      for (const lang of ['en', 'tr', 'de', 'es', 'fr']) {
        const translated = values(key, lang);
        expect(translated.length, key + ' [' + lang + ']').toBeGreaterThan(0);
        expect(translated.every(text => text.trim().length > 0)).toBe(true);
      }
    }
  });

  it('keeps the same placeholders in every language and plural form', () => {
    for (const key of Object.keys(catalog.strings)) {
      const english = values(key, 'en');
      const expected = specifiers(english[english.length - 1]);
      for (const lang of Object.keys(catalog.strings[key].localizations ?? {})) {
        for (const value of values(key, lang)) {
          expect(specifiers(value), `${key} [${lang}]: ${value}`).toEqual(expected);
        }
      }
    }
  });

  it('gives every plural an "other" form', () => {
    for (const key of plurals.keys()) {
      for (const [lang, loc] of Object.entries(catalog.strings[key].localizations ?? {})) {
        expect(loc.variations?.plural?.other, `${key} [${lang}]`).toBeDefined();
      }
    }
  });
});

describe('rotating line pool', () => {
  const lines = [...singles].filter(([k]) => k.startsWith('shield.line.'));

  it('has at least 20 lines, numbered without gaps', () => {
    expect(lines.length).toBeGreaterThanOrEqual(20);
    expect(lines.map(([k]) => k)).toEqual(lines.map((_, i) => `shield.line.${String(i + 1).padStart(2, '0')}`));
  });

  it('has unique, short lines', () => {
    const texts = lines.map(([, v]) => v);
    expect(new Set(texts).size).toBe(texts.length);
    for (const t of texts) expect(Array.from(t).length, t).toBeLessThanOrEqual(70);
  });

  it('reads as original writing, not quotations', () => {
    // No quote marks or "— Name" attributions; see the pool's comment in ShieldContent.swift.
    for (const [, t] of lines) {
      expect(t, t).not.toMatch(/["“”«»]|\s[—–-]\s*[A-Z]/);
    }
  });
});

describe('block screen button', () => {
  it('says what it does: iOS cannot open the app from a shield', () => {
    expect(singles.get('shield.button.close')).toBe('Close app');
    expect(swift).not.toMatch(/Back to Tasks/i);
  });
});
