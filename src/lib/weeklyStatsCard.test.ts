/**
 * Guard for the "This Week" card (review 6215913513, finding 7, re-raised by
 * the review of #102): on a device the card is a <button> — the way to the
 * native weekly report (P2-06b) — and a <button> may wrap phrasing content
 * only, never a <div> or <p>. Its markup is therefore all <span>s, with the
 * classes that give them the display their old containers had; the e2e suite
 * runs the browser build only (there the card stays a <div>). This repo's
 * Vitest renders no React (see vitest.config.ts), so this reads the source
 * the way appName.test.ts does: the TypeScript compiler API over
 * SettingsView.tsx.
 */
import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import ts from 'typescript';

const ROOT = fileURLToPath(new URL('../..', import.meta.url));
const FILE = join(ROOT, 'src', 'components', 'SettingsView.tsx');

const sf = ts.createSourceFile(FILE, readFileSync(FILE, 'utf8'), ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX);

/** The `WeeklyStatsCard` function declaration. */
const card = (() => {
  let found: ts.FunctionDeclaration | undefined;
  const visit = (node: ts.Node): void => {
    if (ts.isFunctionDeclaration(node) && node.name?.text === 'WeeklyStatsCard') found = node;
    if (!found) ts.forEachChild(node, visit);
  };
  ts.forEachChild(sf, visit);
  return found;
})();

/** Lowercase tag names (DOM elements, not components) and string-literal className values under `node`. */
function scan(node: ts.Node): { tags: string[]; classes: string[] } {
  const out: { tags: string[]; classes: string[] } = { tags: [], classes: [] };
  const visit = (n: ts.Node): void => {
    if (ts.isJsxElement(n) || ts.isJsxSelfClosingElement(n)) {
      const tag = ts.isJsxSelfClosingElement(n) ? n.tagName : n.openingElement.tagName;
      if (ts.isIdentifier(tag) && /^[a-z]/.test(tag.escapedText.toString())) out.tags.push(tag.escapedText.toString());
    }
    if (ts.isJsxAttribute(n) && n.name.getText() === 'className' && n.initializer && ts.isStringLiteral(n.initializer)) {
      out.classes.push(n.initializer.text);
    }
    ts.forEachChild(n, visit);
  };
  ts.forEachChild(node, visit);
  return out;
}

describe('the "This Week" card (WeeklyStatsCard)', () => {
  it('is where the review left it, one function in SettingsView.tsx', () => {
    expect(card, 'WeeklyStatsCard in SettingsView.tsx').toBeDefined();
  });

  it('wraps phrasing content only — spans inside, with the classes that keep the look', () => {
    const body = card!.body!;
    const { tags, classes } = scan(body);
    // DOM elements under the card: the spans of the shared content, the browser-only card <div>, and the device card's <button> (type="button").
    expect(new Set(tags), 'DOM tags in WeeklyStatsCard').toEqual(new Set(['span', 'div', 'button']));
    expect(tags.filter(t => t === 'div'), 'the browser card container').toHaveLength(1);
    expect(tags.filter(t => t === 'button'), 'the device card, the report opener').toHaveLength(1);
    // The classes the spans carry: the containers' layout, the day columns, the bars, and the two card shells (same look in <div> and <button>).
    for (const expected of [
      'flex items-end gap-2 h-24',
      'flex-1 flex flex-col items-center gap-1.5 h-full justify-end',
      'block w-full rounded-md transition-all duration-500',
      'grid grid-cols-3 gap-2 mt-4 pt-3 border-t border-white/5',
      'rounded-2xl border border-white/[0.07] bg-[#141417] p-4',
      'w-full text-left rounded-2xl border border-white/[0.07] bg-[#141417] p-4 active:scale-[0.98] transition-transform',
    ]) {
      expect(classes, `className ${expected}`).toContain(expected);
    }
  });
});
