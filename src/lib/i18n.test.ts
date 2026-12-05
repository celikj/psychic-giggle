import { readFileSync, readdirSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import ts from 'typescript';
import en from './messages/en';
import tr from './messages/tr';
import de from './messages/de';
import es from './messages/es';
import fr from './messages/fr';
import { getDeviceLocale, msg, pluralMessage } from './i18n';

describe('app localization', () => {
  it('selects supported regional variants and falls back to English', () => {
    expect(['tr-TR', 'de-AT', 'es-MX', 'fr-CA', 'ja-JP'].map(getDeviceLocale))
      .toEqual(['tr', 'de', 'es', 'fr', 'en']);
  });

  it('keeps every translated key and its named arguments', () => {
    const keys = Object.keys(en) as (keyof typeof en)[];
    const args = (text: string) => Array.from(text.matchAll(/\{(\w+)\}/g), match => match[1]).sort();
    for (const [locale, catalog] of Object.entries({ tr, de, es, fr })) {
      expect(Object.keys(catalog).sort(), locale).toEqual([...keys].sort());
      for (const key of keys) {
        expect(catalog[key].trim(), locale + ' ' + key).not.toBe('');
        expect(args(catalog[key]), locale + ' ' + key).toEqual(args(en[key]));
      }
    }
  });

  it('formats numbers and leaves user data as provided', () => {
    expect(msg('edit', { title: '{appName}' }, 'de')).toContain('{appName}');
    expect(pluralMessage('finish.item.to.unlock', 1, { lockingLeft: 1 }, 'en')).toContain('1 item to');
    expect(pluralMessage('finish.item.to.unlock', 2500, { lockingLeft: 2500 }, 'de')).toContain('2.500');
  });

  it('keeps visible JSX literals and accessibility labels in the catalog', () => {
    const components = new URL('../components/', import.meta.url);
    const copyAttributes = new Set(['aria-label', 'alt', 'placeholder', 'title', 'text', 'detail', 'label']);
    const violations: string[] = [];
    for (const name of readdirSync(components).filter(name => name.endsWith('.tsx'))) {
      const path = new URL(name, components);
      const source = ts.createSourceFile(name, readFileSync(path, 'utf8'), ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX);

      const visit = (node: ts.Node) => {
        const hardcodedText = ts.isJsxText(node) && /\p{L}/u.test(node.text);
        const hardcodedAttribute = ts.isJsxAttribute(node)
          && copyAttributes.has(node.name.getText(source))
          && node.initializer && ts.isStringLiteral(node.initializer);
        if (hardcodedText || hardcodedAttribute) {
          const { line } = source.getLineAndCharacterOfPosition(node.getStart(source));
          violations.push(name + ':' + (line + 1) + ' ' + node.getText(source).trim());
        }
        ts.forEachChild(node, visit);
      };
      visit(source);
    }
    expect(violations).toEqual([]);
  });
});
