/**
 * Guard for roadmap P1-07: the app's display name has one source per layer
 * (APP_DISPLAY_NAME in ./appName.ts, AppBrand.displayName in Swift, the
 * APP_DISPLAY_NAME Xcode build setting for Info.plists). This test fails if
 * those disagree, or if any user-facing string in the app spells a name out
 * instead of reading it from them — so a rename (decision D6) can't leave a
 * stray old name behind.
 *
 * "User-facing string" here means string literals and JSX text in TS/TSX,
 * string literals in Swift, <string> values in Info.plists, and the text of
 * index.html, storyboards and string catalogs. Comments, identifiers and type
 * names are not checked.
 */
import { describe, it, expect } from 'vitest';
import { readFileSync, readdirSync, statSync } from 'node:fs';
import { join, relative } from 'node:path';
import { fileURLToPath } from 'node:url';
import ts from 'typescript';
import { APP_DISPLAY_NAME, PREMIUM_DISPLAY_NAME } from './appName';
import capacitorConfig from '../../capacitor.config';

const ROOT = fileURLToPath(new URL('../..', import.meta.url));
const IOS = join(ROOT, 'ios', 'App');

/** The app's original name. Still checked after a rename, to catch leftovers. */
const ORIGINAL_NAME = 'TaskLock';

/**
 * Strings that contain a name but are identifiers, not copy. Changing them
 * would break something users already have, so they stay as they are.
 * (All-lowercase matches such as "com.celikj.tasklock", "tl_…" keys or
 * "tasklock_auto_backup.json" are treated as identifiers automatically.)
 */
const IDENTIFIER_STRINGS: Record<string, string> = {
  TaskLockWidget: 'Native widget target directory used by localization checks',
  TaskLockStatus: 'WidgetKit kind of the home screen widget; changing it removes the widget from home screens',
  TasklockBuildInfo: 'Swift package name the Capacitor CLI derives from the local plugin "@tasklock/build-info" (CapApp-SPM/Package.swift)',
  TaskLockKit: 'Swift package and target name of the persisted-data models (ios/App/TaskLockKit/Package.swift; the Xcode project refers to it by this name)',
  'Sources/TaskLockKit': 'Path of that package\'s target, as Package.swift names it',
};

/** Files that are allowed to spell the name: the TS source and this test. */
const SOURCE_FILES = new Set([
  'src/lib/appName.ts',
  'src/lib/appName.test.ts',
]);

/** The Swift source: the literal on `static let displayName = …` inside `enum AppBrand`. */
const SWIFT_SOURCE_FILE = 'ios/App/Shared/TaskLockShared.swift';
const SWIFT_SOURCE_DEFINITION = /enum AppBrand\s*\{[^}]*?static let displayName = "((?:[^"\\]|\\.)*)"/g;

function swiftSourceLine(src: string): number | undefined {
  const m = [...src.matchAll(SWIFT_SOURCE_DEFINITION)][0];
  if (!m || m.index === undefined) return undefined;
  const literalAt = m.index + m[0].lastIndexOf('"', m[0].length - 2);
  return src.slice(0, literalAt).split('\n').length;
}

const SKIP_DIRS = new Set(['node_modules', 'dist', 'dist-screenshots', '.build', 'Pods', 'DerivedData', 'public', 'App.xcodeproj', '.git']);

function walk(dir: string, accept: (file: string) => boolean): string[] {
  const out: string[] = [];
  for (const entry of readdirSync(dir)) {
    if (SKIP_DIRS.has(entry)) continue;
    const full = join(dir, entry);
    if (statSync(full).isDirectory()) out.push(...walk(full, accept));
    else if (accept(full)) out.push(full);
  }
  return out;
}

const rel = (file: string) => relative(ROOT, file).split('\\').join('/');
const read = (file: string) => readFileSync(file, 'utf8');

function escapeRegExp(s: string): string {
  return s.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
}

/** "TaskLock" -> /Task[\s-]*Lock/gi, so "Task Lock" and "TASKLOCK" are caught too. */
function namePattern(name: string): RegExp {
  const words = name.split(/\s+|(?<=[a-z])(?=[A-Z])/).filter(Boolean).map(escapeRegExp);
  return new RegExp(words.join('[\\s-]*'), 'gi');
}

const NAME_PATTERNS = [...new Set([APP_DISPLAY_NAME, ORIGINAL_NAME])].map(namePattern);

/** Does this piece of user-facing text spell out a name (rather than use an identifier)? */
function spellsName(text: string): boolean {
  if (Object.prototype.hasOwnProperty.call(IDENTIFIER_STRINGS, text)) return false;
  return NAME_PATTERNS.some(pattern =>
    [...text.matchAll(pattern)].some(m => m[0] !== m[0].toLowerCase()),
  );
}

interface Found { text: string; line: number }

/** String literals, template literal parts and JSX text of a TS/TSX file. */
function tsStrings(file: string, src: string): Found[] {
  const kind = file.endsWith('.tsx') ? ts.ScriptKind.TSX : ts.ScriptKind.TS;
  const sf = ts.createSourceFile(file, src, ts.ScriptTarget.Latest, true, kind);
  const out: Found[] = [];
  const visit = (node: ts.Node) => {
    if (
      ts.isStringLiteral(node) ||
      ts.isNoSubstitutionTemplateLiteral(node) ||
      ts.isTemplateHead(node) ||
      ts.isTemplateMiddle(node) ||
      ts.isTemplateTail(node) ||
      ts.isJsxText(node)
    ) {
      out.push({ text: node.text, line: sf.getLineAndCharacterOfPosition(node.getStart(sf)).line + 1 });
    }
    ts.forEachChild(node, visit);
  };
  visit(sf);
  return out;
}

/**
 * String literals of a Swift file, comments skipped. Interpolations become
 * "…" in the outer literal; string literals inside them are reported on their
 * own. Handles "…" and """…""" literals; raw strings (#"…"#) are not used in
 * this codebase and are not supported.
 */
function swiftStrings(src: string): Found[] {
  const out: Found[] = [];
  const lineAt = (pos: number) => src.slice(0, pos).split('\n').length;

  const readString = (start: number): number => {
    const delim = src.startsWith('"""', start) ? '"""' : '"';
    let j = start + delim.length;
    let text = '';
    while (j < src.length && !src.startsWith(delim, j)) {
      if (delim === '"' && src[j] === '\n') break; // unterminated; stop at end of line
      if (src[j] === '\\' && src[j + 1] === '(') {
        j = skipInterpolation(j + 2);
        text += '…';
      } else if (src[j] === '\\') {
        text += src[j + 1] ?? '';
        j += 2;
      } else {
        text += src[j];
        j += 1;
      }
    }
    out.push({ text, line: lineAt(start) });
    return src.startsWith(delim, j) ? j + delim.length : j;
  };

  const skipInterpolation = (pos: number): number => {
    let depth = 1;
    let j = pos;
    while (j < src.length && depth > 0) {
      if (src[j] === '"') { j = readString(j); continue; }
      if (src[j] === '(') depth += 1;
      else if (src[j] === ')') depth -= 1;
      j += 1;
    }
    return j;
  };

  let i = 0;
  while (i < src.length) {
    if (src.startsWith('//', i)) {
      const nl = src.indexOf('\n', i);
      i = nl < 0 ? src.length : nl;
    } else if (src.startsWith('/*', i)) {
      let depth = 1; // Swift block comments nest
      i += 2;
      while (i < src.length && depth > 0) {
        if (src.startsWith('/*', i)) { depth += 1; i += 2; }
        else if (src.startsWith('*/', i)) { depth -= 1; i += 2; }
        else i += 1;
      }
    } else if (src[i] === '"') {
      i = readString(i);
    } else {
      i += 1;
    }
  }
  return out;
}

const XML_ENTITIES: Record<string, string> = { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'" };
const decodeXml = (s: string) => s.replace(/&(amp|lt|gt|quot|apos);/g, (_, e: string) => XML_ENTITIES[e]);

/** <string> values of a plist, with line numbers. */
function plistStrings(src: string): Found[] {
  return [...src.matchAll(/<string>([\s\S]*?)<\/string>/g)].map(m => ({
    text: decodeXml(m[1]),
    line: src.slice(0, m.index).split('\n').length,
  }));
}

/** Every line of a text file (HTML comments removed), for files that are all copy. */
function textLines(src: string): Found[] {
  const stripped = src.replace(/<!--[\s\S]*?-->/g, m => m.replace(/[^\n]/g, ' '));
  return stripped.split('\n').map((text, i) => ({ text, line: i + 1 }));
}

/** Value of a build setting in an XCBuildConfiguration block, unquoted. */
function buildSetting(block: string, key: string): string | undefined {
  const m = block.match(new RegExp(`^\\s*${key} = (?:"((?:[^"\\\\]|\\\\.)*)"|([^;]*));$`, 'm'));
  if (!m) return undefined;
  return m[1] !== undefined ? m[1].replace(/\\(.)/g, '$1') : m[2];
}

function infoDictValue(plist: string, key: string): string | undefined {
  const m = plist.match(new RegExp(`<key>${escapeRegExp(key)}</key>\\s*<string>([\\s\\S]*?)</string>`));
  return m ? decodeXml(m[1]) : undefined;
}

describe('app display name (P1-07)', () => {
  it('has a premium name derived from it', () => {
    expect(APP_DISPLAY_NAME.trim()).not.toBe('');
    expect(PREMIUM_DISPLAY_NAME).toBe(`${APP_DISPLAY_NAME} Premium`);
  });

  it('is the same in Swift (AppBrand.displayName)', () => {
    const swift = read(join(ROOT, SWIFT_SOURCE_FILE));
    const defs = [...swift.matchAll(SWIFT_SOURCE_DEFINITION)];
    expect(defs, `exactly one AppBrand.displayName in ${SWIFT_SOURCE_FILE}`).toHaveLength(1);
    expect(defs[0][1]).toBe(APP_DISPLAY_NAME);
  });

  it('is the same in the APP_DISPLAY_NAME build setting of every project configuration', () => {
    const pbxproj = read(join(IOS, 'App.xcodeproj', 'project.pbxproj'));
    const list = pbxproj.match(
      /\/\* Build configuration list for PBXProject "App" \*\/ = \{\s*isa = XCConfigurationList;\s*buildConfigurations = \(([\s\S]*?)\);/,
    );
    expect(list, 'project-level configuration list').not.toBeNull();
    const ids = [...list![1].matchAll(/([0-9A-F]{24}) \/\*/g)].map(m => m[1]);
    expect(ids.length).toBeGreaterThan(0);
    for (const id of ids) {
      const block = pbxproj.match(new RegExp(`\\t\\t${id} /\\* \\w+ \\*/ = \\{\\s*isa = XCBuildConfiguration;[\\s\\S]*?\\n\\t\\t\\};`));
      expect(block, `configuration ${id}`).not.toBeNull();
      expect(buildSetting(block![0], 'APP_DISPLAY_NAME'), `APP_DISPLAY_NAME in configuration ${id}`).toBe(APP_DISPLAY_NAME);
    }
    // A target-level override would shadow the project value; none may differ.
    const all = [...pbxproj.matchAll(/^\s*APP_DISPLAY_NAME = (?:"((?:[^"\\]|\\.)*)"|([^;]*));$/gm)]
      .map(m => (m[1] !== undefined ? m[1].replace(/\\(.)/g, '$1') : m[2]));
    expect(new Set(all)).toEqual(new Set([APP_DISPLAY_NAME]));
  });

  it('feeds CFBundleDisplayName of the app and every extension', () => {
    const plists = walk(IOS, f => f.endsWith('Info.plist'));
    expect(plists.length).toBeGreaterThanOrEqual(4);
    for (const file of plists) {
      const name = infoDictValue(read(file), 'CFBundleDisplayName');
      if (rel(file) === 'ios/App/App/Info.plist') expect(name, rel(file)).toBe('$(APP_DISPLAY_NAME)');
      else if (name !== undefined) expect(name, rel(file)).toContain('$(APP_DISPLAY_NAME)');
    }
  });

  it('names the app in the Capacitor config and the page title', () => {
    expect(capacitorConfig.appName).toBe(APP_DISPLAY_NAME);
    expect(read(join(ROOT, 'src', 'main.tsx'))).toContain('document.title = APP_DISPLAY_NAME');
  });

  it('is not spelled out in any other user-facing string', () => {
    const scans: Array<[string, (src: string, file: string) => Found[]]> = [];
    const tsFiles = [
      ...walk(join(ROOT, 'src'), f => /\.tsx?$/.test(f)),
      ...walk(join(ROOT, 'e2e'), f => /\.tsx?$/.test(f)),
      ...readdirSync(ROOT).filter(f => /\.ts$/.test(f)).map(f => join(ROOT, f)),
    ];
    for (const f of tsFiles) scans.push([f, (src, file) => tsStrings(file, src)]);
    for (const f of walk(IOS, f => f.endsWith('.swift'))) scans.push([f, src => swiftStrings(src)]);
    for (const f of walk(IOS, f => f.endsWith('.plist'))) scans.push([f, src => plistStrings(src)]);
    for (const f of walk(IOS, f => /\.(storyboard|xib|strings|stringsdict|xcstrings)$/.test(f))) scans.push([f, src => textLines(src)]);
    scans.push([join(ROOT, 'index.html'), src => textLines(src)]);

    // Sanity: the scan actually covers each layer.
    const scanned = scans.map(([f]) => rel(f));
    for (const expected of [
      'src/components/PaywallView.tsx',
      'e2e/smoke.spec.ts',
      'capacitor.config.ts',
      'ios/App/ShieldConfig/ShieldConfigurationProvider.swift',
      'ios/App/TaskLockWidget/TaskLockWidget.swift',
      'ios/App/App/Info.plist',
      'ios/App/App/Base.lproj/LaunchScreen.storyboard',
      'index.html',
    ]) expect(scanned).toContain(expected);

    const offenders: string[] = [];
    for (const [file, extract] of scans) {
      if (SOURCE_FILES.has(rel(file))) continue;
      const src = read(file);
      const allowedLine = rel(file) === SWIFT_SOURCE_FILE ? swiftSourceLine(src) : undefined;
      for (const { text, line } of extract(src, file)) {
        if (line === allowedLine) continue;
        if (spellsName(text)) offenders.push(`${rel(file)}:${line}: ${JSON.stringify(text.trim())}`);
      }
    }
    expect(
      offenders,
      'Use APP_DISPLAY_NAME / PREMIUM_DISPLAY_NAME (TS), AppBrand.displayName (Swift) or $(APP_DISPLAY_NAME) (Info.plist) instead',
    ).toEqual([]);
  });
});

describe('name scanner', () => {
  it('flags spelled-out names but not identifiers', () => {
    expect(spellsName(`Welcome to ${ORIGINAL_NAME}`)).toBe(true);
    expect(spellsName('Locked by Task Lock')).toBe(true);
    expect(spellsName('group.com.celikj.tasklock')).toBe(false);
    expect(spellsName('tasklock_auto_backup.json')).toBe(false);
    expect(spellsName('TaskLockStatus')).toBe(false);
    expect(spellsName('Finish your locking tasks')).toBe(false);
  });

  it('reads TS string literals, template parts and JSX text, not comments', () => {
    const src = [
      '// Comment about TaskLock',
      "const a = 'Plain TaskLock';",
      'const b = `Template ${a} TaskLock tail`;',
      'const c = <p title="Attr TaskLock">Jsx TaskLock {a}</p>;',
    ].join('\n');
    const texts = tsStrings('x.tsx', src).map(f => f.text.trim());
    expect(texts).toEqual(expect.arrayContaining(['Plain TaskLock', 'Template', 'TaskLock tail', 'Attr TaskLock', 'Jsx TaskLock']));
    expect(texts.join(' ')).not.toContain('Comment');
  });

  it('reads Swift string literals through interpolation, not comments', () => {
    const src = [
      '/// Doc comment about TaskLock',
      '/* block /* nested */ TaskLock */',
      'let url = "https://example.com" // trailing TaskLock',
      'let s = "in \\(AppBrand.displayName) to unlock \\(f("inner TaskLock"))."',
      'let m = """',
      'Multi TaskLock',
      '"""',
    ].join('\n');
    const found = swiftStrings(src);
    expect(found.map(f => f.text)).toEqual(['https://example.com', 'inner TaskLock', 'in … to unlock ….', '\nMulti TaskLock\n']);
    expect(found.map(f => f.line)).toEqual([3, 4, 4, 5]);
  });
});
