import { readFileSync, readdirSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import ts from 'typescript';
import en from './messages/en';
import tr from './messages/tr';
import de from './messages/de';
import es from './messages/es';
import fr from './messages/fr';
import { formatTime, getDeviceLanguageTag, getDeviceLocale, msg, pluralMessage } from './i18n';

function findHardcodedCopy(name: string, content: string): string[] {
  const source = ts.createSourceFile(name, content, ts.ScriptTarget.Latest, true, ts.ScriptKind.TSX);
  const technicalProps = new Set([
    'accent', 'aria-current', 'aria-describedby', 'aria-hidden', 'aria-labelledby', 'aria-live', 'aria-modal', 'className', 'color',
    'cx', 'cy', 'd', 'fill', 'height', 'htmlFor', 'id', 'inputMode', 'key', 'r', 'role',
    'stroke', 'strokeLinecap', 'strokeLinejoin', 'strokeWidth', 'style', 'type', 'viewBox',
    'width', 'xmlns',
  ]);
  const violations: string[] = [];

  function checkValue(node: ts.Node): void {
    if (ts.isStringLiteralLike(node) || ts.isJsxText(node) ||
        ts.isTemplateHead(node) || ts.isTemplateMiddle(node) || ts.isTemplateTail(node)) {
      if (/\p{L}/u.test(node.text)) {
        const { line } = source.getLineAndCharacterOfPosition(node.getStart(source));
        violations.push(name + ':' + (line + 1) + ' ' + node.text.trim());
      }
    } else if (ts.isConditionalExpression(node)) {
      checkValue(node.whenTrue);
      checkValue(node.whenFalse);
    } else if (ts.isBinaryExpression(node)) {
      if (node.operatorToken.kind === ts.SyntaxKind.AmpersandAmpersandToken) checkValue(node.right);
      if (node.operatorToken.kind === ts.SyntaxKind.BarBarToken ||
          node.operatorToken.kind === ts.SyntaxKind.QuestionQuestionToken ||
          node.operatorToken.kind === ts.SyntaxKind.PlusToken) {
        checkValue(node.left);
        checkValue(node.right);
      }
    } else if (ts.isCallExpression(node)) {
      const callee = node.expression.getText(source);
      const values = callee === 'msg' ? node.arguments[1] : callee === 'pluralMessage' ? node.arguments[2] : undefined;
      if (values) checkValue(values);
    } else if (ts.isPropertyAssignment(node)) {
      checkValue(node.initializer);
    } else if (ts.isJsxExpression(node) || ts.isParenthesizedExpression(node) ||
               ts.isObjectLiteralExpression(node) || ts.isTemplateExpression(node) ||
               ts.isTemplateSpan(node) || ts.isArrayLiteralExpression(node)) {
      ts.forEachChild(node, checkValue);
    }
  }

  function visit(node: ts.Node): void {
    if (ts.isJsxAttribute(node)) {
      const prop = node.name.getText(source);
      if (node.initializer && !technicalProps.has(prop) && !prop.startsWith('data-') && !/^on[A-Z]/.test(prop)) {
        checkValue(node.initializer);
      }
    } else if (ts.isJsxText(node) || (ts.isJsxExpression(node) && !ts.isJsxAttribute(node.parent))) {
      checkValue(node);
    }
    ts.forEachChild(node, visit);
  }
  visit(source);
  return violations;
}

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

  it('keeps native widget and app catalog entries in all five languages', () => {
    interface NativeEntry {
      localizations: Record<string, { stringUnit: { value: string } }>;
    }
    const catalogs = ['App', 'TaskLockWidget'];
    for (const target of catalogs) {
      const path = new URL('../../ios/App/' + target + '/Localizable.xcstrings', import.meta.url);
      const catalog = JSON.parse(readFileSync(path, 'utf8')) as { strings: Record<string, NativeEntry> };
      for (const [key, entry] of Object.entries(catalog.strings)) {
        const placeholders = (text: string) => text.match(/%lld|%@/g) ?? [];
        for (const locale of ['en', 'tr', 'de', 'es', 'fr']) {
          const value = entry.localizations[locale]?.stringUnit.value;
          expect(value?.trim(), target + ' ' + key + ' ' + locale).toBeTruthy();
          expect(placeholders(value)).toEqual(placeholders(key));
        }
      }
    }
  });

  it('catches fallback copy inside a catalog call and an expression', () => {
    expect(findHardcodedCopy('example.tsx', '<div aria-label={msg("edit", { title: value || "Item" })}>{name ?? "Block"}</div>'))
      .toEqual(['example.tsx:1 Item', 'example.tsx:1 Block']);
  });

  it('keeps visible JSX text and attributes in the catalog', () => {
    const components = readdirSync(new URL('../components/', import.meta.url))
      .filter(name => name.endsWith('.tsx'))
      .map(name => '../components/' + name);
    const violations = ['../App.tsx', ...components].flatMap(name =>
      findHardcodedCopy(name, readFileSync(new URL(name, import.meta.url), 'utf8')),
    );
    expect(violations).toEqual([]);
  });

  it('keeps cleared or malformed times from throwing during render', () => {
    expect(formatTime('', 'en-US')).toBe('Invalid Date');
    expect(formatTime('corrupt', 'de-DE')).toBe('Invalid Date');
  });

  it('uses the first supported preference and keeps its full formatting tag', () => {
    expect(getDeviceLanguageTag(['nl-NL', 'de-CH', 'en-GB'], 'nl-NL')).toBe('de-CH');
    expect(getDeviceLanguageTag(['nl-NL'], 'nl-NL')).toBe('en-US');
    expect(getDeviceLocale(getDeviceLanguageTag(['nl-NL', 'es-MX'], 'nl-NL'))).toBe('es');
    expect(formatTime('21:00', 'en-US-u-hc-h23')).toBe('21:00');
    expect(formatTime('21:00', 'de-DE-u-hc-h12')).toMatch(/9:00/);
  });
});
