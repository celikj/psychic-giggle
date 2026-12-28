import { readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { comments, trackedFiles, withoutComments } from './lint-comments.mjs';

const texts = (name, source) => comments(name, source).map(([start, end]) => source.slice(start, end));

describe('the comment lint', () => {
  it('finds line, doc and nested block comments in Swift', () => {
    expect(texts('a.swift', 'let a = 1 // one\n/// doc\n/* x /* y */ z */ let b = 2')).toEqual(['// one', '/// doc', '/* x /* y */ z */']);
  });

  it('leaves what only looks like a comment in a Swift string', () => {
    expect(texts('a.swift', 'let u = "https://a.b" + #"c // \\"#')).toEqual([]);
    expect(texts('a.swift', 'let m = """\n// kept\n"quoted" /* kept */\n"""')).toEqual([]);
    expect(texts('a.swift', 'let s = "\\(f("//", (1)))//" // real')).toEqual(['// real']);
  });

  it('reads a raw string that holds two quotes as one line', () => {
    expect(texts('a.swift', 'let e = #""""#\n// gone')).toEqual(['// gone']);
  });

  it('keeps the line the Swift package manager reads, and a shebang', () => {
    expect(texts('Package.swift', '// swift-tools-version: 5.9\nimport PackageDescription')).toEqual([]);
    expect(texts('a.mjs', '#!/usr/bin/env node\nlet a')).toEqual([]);
    expect(texts('a.sh', '#!/bin/bash\n# gone\necho "a#b"')).toEqual(['# gone']);
  });

  it('tells a script comment from a regular expression and a template', () => {
    expect(texts('a.mjs', 'const r = /[/*]\\/\\//; const t = `//`; // gone')).toEqual(['// gone']);
  });

  it('removes whole lines, trailing comments and the blank lines they leave', () => {
    const source = 'struct A {\n    // MARK: x\n\n    let a = 1 // one\n\n    /// b\n    let b = 2\n\n    // end\n}\n';
    expect(withoutComments('a.swift', source)).toBe('struct A {\n    let a = 1\n\n    let b = 2\n}\n');
  });

  it('finds no comment in the repository; npm run lint:fix removes them', () => {
    const found = trackedFiles().flatMap(name => {
      const source = readFileSync(new URL(`../${name}`, import.meta.url), 'utf8');
      return comments(name, source).map(([start]) => `${name}:${source.slice(0, start).split('\n').length}`);
    });
    expect(found).toEqual([]);
  });
});
