import { describe, it, expect } from 'vitest';
import { readFileSync, readdirSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { join } from 'node:path';
import { parsePropertyList } from './property-list.mjs';

const ROOT = fileURLToPath(new URL('..', import.meta.url));
const read = (path) => readFileSync(ROOT + path, 'utf8');

const SHARED = 'ios/App/Shared/TaskLockShared.swift';

const definition = /^[ \t]*static let displayName = "([^"\\]*)"[ \t]*$/m.exec(read(SHARED));
const name = definition?.[1];

const settings = [...read('ios/App/App.xcodeproj/project.pbxproj').matchAll(/^[ \t]*APP_DISPLAY_NAME = (.*);$/gm)].map((m) => m[1]);

function files(under, ending) {
  const out = [];
  for (const entry of readdirSync(join(ROOT, under), { withFileTypes: true })) {
    const path = `${under}/${entry.name}`;
    if (entry.isDirectory()) out.push(...files(path, ending));
    else if (entry.name.endsWith(ending)) out.push(path);
  }
  return out;
}

function stringLiterals(source) {
  const out = [];
  function readString(start, open, close = open) {
    let i = start + open.length;
    let text = '';
    while (i < source.length) {
      if (source.startsWith(close, i)) {
        out.push({ text, line: source.slice(0, start).split('\n').length });
        return i + close.length;
      }
      if (source[i] === '\\') {
        if (source[i + 1] === '(') {
          let depth = 1;
          i += 2;
          while (i < source.length && depth > 0) {
            if (source[i] === '"') {
              i = readString(i, source.startsWith('"""', i) ? '"""' : '"');
            } else {
              if (source[i] === '(') depth += 1;
              else if (source[i] === ')') depth -= 1;
              i += 1;
            }
          }
          continue;
        }
        i += 2;
        continue;
      }
      text += source[i];
      i += 1;
    }
    throw new Error(`string opened on line ${source.slice(0, start).split('\n').length} never closes`);
  }
  let i = 0;
  while (i < source.length) {
    if (source.startsWith('//', i)) {
      const end = source.indexOf('\n', i);
      i = end < 0 ? source.length : end + 1;
    } else if (source.startsWith('/*', i)) {
      let depth = 1;
      i += 2;
      while (i < source.length && depth > 0) {
        if (source.startsWith('/*', i)) { depth += 1; i += 2; }
        else if (source.startsWith('*/', i)) { depth -= 1; i += 2; }
        else i += 1;
      }
    } else if (source[i] === '#') {
      const raw = /^(#+)"/.exec(source.slice(i));
      if (raw) i = readString(i, `${raw[1]}"`, `"${raw[1]}`);
      else i += 1;
    } else if (source[i] === '"') {
      i = source.startsWith('"""', i) ? readString(i, '"""') : readString(i, '"');
    } else {
      i += 1;
    }
  }
  return out;
}

function catalogTexts(catalog) {
  const out = [];
  const walk = (node) => {
    if (Array.isArray(node)) { node.forEach(walk); return; }
    if (node && typeof node === 'object') {
      if (node.stringUnit?.value !== undefined) out.push(node.stringUnit.value);
      Object.values(node).forEach(walk);
    }
  };
  walk(catalog.strings);
  return out;
}

describe('the display name', () => {
  const spellsName = (text) => new RegExp(`(?<![A-Za-z0-9_])${name}(?![A-Za-z0-9_])`).test(text);

  it('is spelled once in Swift', () => {
    expect(name).toBeTruthy();
    expect(name).not.toMatch(/[{}\\]/);
  });

  it('is Steadlock, the name decided on 2026-12-12 (D6)', () => {
    expect(name).toBe('Steadlock');
  });

  it('reaches every Info.plist through the build setting, never as a literal', () => {
    const plists = { App: '', ShieldConfig: ' Shield', ShieldActions: ' Shield Buttons', TaskMonitor: ' Monitor', TaskLockWidget: ' Widget', ScreenTimeReport: ' Report' };
    for (const [target, suffix] of Object.entries(plists)) {
      const plist = parsePropertyList(read(`ios/App/${target}/Info.plist`));
      expect(plist.CFBundleDisplayName, target).toBe(`$(APP_DISPLAY_NAME)${suffix}`);
      for (const [key, value] of Object.entries(plist)) {
        if (typeof value === 'string') expect(spellsName(value), `${target} ${key}`).toBe(false);
      }
    }
    expect(parsePropertyList(read('ios/App/App/Info.plist')).NSCameraUsageDescription.startsWith('$(APP_DISPLAY_NAME) ')).toBe(true);
  });

  it('is what every APP_DISPLAY_NAME of the project file says', () => {
    expect(settings.length).toBeGreaterThanOrEqual(2);
    for (const setting of settings) expect(setting).toBe(name);
  });

  it('is in no value of the four String Catalogs', () => {
    for (const catalog of ['ios/App/App/Localizable.xcstrings', 'ios/App/ShieldConfig/Localizable.xcstrings', 'ios/App/TaskLockWidget/Localizable.xcstrings', 'ios/App/ScreenTimeReport/Localizable.xcstrings']) {
      const offenders = catalogTexts(JSON.parse(read(catalog))).filter(spellsName);
      expect(offenders, catalog).toEqual([]);
    }
  });

  it('is inside no Swift string literal but its own definition', () => {
    const definitionLine = read(SHARED).slice(0, definition.index).split('\n').length;
    const offenders = [];
    for (const file of files('ios', '.swift')) {
      for (const { text, line } of stringLiterals(read(file))) {
        if (spellsName(text) && !(file === SHARED && line === definitionLine)) {
          offenders.push(`${file}:${line}: ${JSON.stringify(text.slice(0, 60))}`);
        }
      }
    }
    expect(offenders).toEqual([]);
  });

  it('finds literals, comments and interpolations as meant (sanity)', () => {
    const source = [
      '// "TaskLock" in a comment',
      '/* "TaskLock" /* nested "TaskLock" */ still a comment */',
      'let a = "TaskLock \\(f("TaskLock")) end", b = #"raw TaskLock"#',
      'let c = """',
      'line "TaskLock"',
      '"""',
      'let d = "no name here \\(TaskLockShared.x)"',
    ].join('\n');
    const literals = stringLiterals(source).map((l) => l.text);
    expect(literals).toEqual(['TaskLock', 'TaskLock  end', 'raw TaskLock', '\nline "TaskLock"\n', 'no name here ']);
  });
});
