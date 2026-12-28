import { execFileSync } from 'node:child_process';
import { readFileSync, writeFileSync } from 'node:fs';
import { extname, join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { parse } from 'acorn';

const ROOT = fileURLToPath(new URL('..', import.meta.url));

const ALLOWED = /^(\/\/ ?swift-tools-version:|#!)/;

const RULE = 'No comments in code. Say it with a name or a test, or put the reason in the commit message, DESIGN.md or docs/.';

export function swiftComments(source) {
  const found = [];
  let at = 0;

  function blockEnd(from) {
    let depth = 0;
    let i = from;
    while (i < source.length) {
      if (source.startsWith('/*', i)) {
        depth += 1;
        i += 2;
      } else if (source.startsWith('*/', i)) {
        depth -= 1;
        i += 2;
        if (depth === 0) return i;
      } else {
        i += 1;
      }
    }
    return source.length;
  }

  function string(hashes) {
    const pounds = '#'.repeat(hashes);
    const multiline = source.startsWith('"""', at) && (hashes === 0 || /^"""[ \t]*\r?\n/.test(source.slice(at, at + 200)));
    const close = (multiline ? '"""' : '"') + pounds;
    const escape = '\\' + pounds;
    at += multiline ? 3 : 1;
    while (at < source.length) {
      if (source.startsWith(close, at)) {
        at += close.length;
        return;
      }
      if (source.startsWith(escape + '(', at)) {
        at += escape.length + 1;
        code(true);
      } else if (source.startsWith(escape, at)) {
        at += escape.length + 1;
      } else if (!multiline && source[at] === '\n') {
        return;
      } else {
        at += 1;
      }
    }
  }

  function code(interpolated) {
    let depth = 1;
    while (at < source.length) {
      const c = source[at];
      if (source.startsWith('//', at)) {
        const newline = source.indexOf('\n', at);
        const end = newline === -1 ? source.length : newline;
        found.push([at, end]);
        at = end;
      } else if (source.startsWith('/*', at)) {
        const end = blockEnd(at);
        found.push([at, end]);
        at = end;
      } else if (c === '"') {
        string(0);
      } else if (c === '#' && /^#+"/.test(source.slice(at, at + 8))) {
        const hashes = source.slice(at).match(/^#+/)[0].length;
        at += hashes;
        string(hashes);
      } else {
        if (interpolated && c === '(') depth += 1;
        if (interpolated && c === ')') depth -= 1;
        at += 1;
        if (interpolated && depth === 0) return;
      }
    }
  }

  code(false);
  return found;
}

export function scriptComments(source) {
  const found = [];
  const options = { ecmaVersion: 'latest', allowHashBang: true, onComment: (_block, _text, start, end) => found.push([start, end]) };
  try {
    parse(source, { ...options, sourceType: 'module' });
  } catch {
    found.length = 0;
    parse(source, { ...options, sourceType: 'script', allowReturnOutsideFunction: true });
  }
  return found.filter(([start]) => !source.startsWith('#!', start));
}

const matches = pattern => source => [...source.matchAll(pattern)].map(m => [m.index + m[0].length - m[1].length, m.index + m[0].length]);

const READERS = {
  '.swift': swiftComments,
  '.js': scriptComments,
  '.mjs': scriptComments,
  '.cjs': scriptComments,
  '.css': matches(/(\/\*[\s\S]*?\*\/)/g),
  '.xcconfig': matches(/^[ \t]*(\/\/.*)$/gm),
  '.py': matches(/^[ \t]*(#.*)$/gm),
  '.sh': matches(/^[ \t]*(#.*)$/gm),
};

export function comments(name, source) {
  const read = READERS[extname(name)];
  return read ? read(source).filter(([start, end]) => !ALLOWED.test(source.slice(start, end))) : [];
}

export function withoutComments(name, source) {
  let out = source;
  for (const [start, end] of comments(name, source).reverse()) {
    const lineStart = out.lastIndexOf('\n', start - 1) + 1;
    const newline = out.indexOf('\n', end);
    const lineEnd = newline === -1 ? out.length : newline;
    const before = out.slice(lineStart, start);
    const after = out.slice(end, lineEnd);
    if (before.trim() || after.trim()) {
      const joined = after.trim() ? before + after.replace(/^[ \t]+/, before.trim() ? ' ' : '') : before.trimEnd();
      out = out.slice(0, lineStart) + joined + out.slice(lineEnd);
      continue;
    }
    let head = out.slice(0, lineStart);
    let tail = out.slice(Math.min(lineEnd + 1, out.length));
    const opens = head === '' || /(^|\n)[ \t]*\n$/.test(head) || /[{([][ \t]*\n$/.test(head);
    if (opens) tail = tail.replace(/^([ \t]*\n)+/, '');
    if (/^[ \t]*[})\]]/.test(tail) || tail === '') head = head.replace(/\n([ \t]*\n)+$/, '\n');
    out = head + tail;
  }
  return out;
}

export function trackedFiles() {
  return execFileSync('git', ['ls-files', '-z', '--cached', '--others', '--exclude-standard'], { cwd: ROOT, encoding: 'utf8' })
    .split('\0')
    .filter(name => READERS[extname(name)]);
}

function main() {
  const fix = process.argv.includes('--fix');
  let count = 0;
  for (const name of trackedFiles()) {
    const path = join(ROOT, name);
    const source = readFileSync(path, 'utf8');
    const found = comments(name, source);
    if (fix && found.length) writeFileSync(path, withoutComments(name, source));
    if (fix) {
      count += found.length;
      continue;
    }
    for (const [start] of found) {
      const line = source.slice(0, start).split('\n').length;
      console.error(process.env.GITHUB_ACTIONS ? `::error file=${name},line=${line}::${RULE}` : `${name}:${line}: comment`);
      count += 1;
    }
  }
  if (fix) console.log(`Removed ${count} comments.`);
  else if (count) console.error(`\n${count} comments. ${RULE}\nnpm run lint:fix removes them.`);
  else console.log('No comments in code.');
  process.exitCode = !fix && count ? 1 : 0;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) main();
