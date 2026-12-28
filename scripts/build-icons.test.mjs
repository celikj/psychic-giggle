import { existsSync, readFileSync } from 'node:fs';
import { describe, expect, it } from 'vitest';
import { assetName, readMap, scalePath, swiftTable, symbolSvg } from './build-icons.mjs';

const kit = new URL('../ios/App/TaskLockKit/Sources/TaskLockKit/', import.meta.url);

describe('the icon set', () => {
  it('scales a path, compact arc flags and relative commands included', () => {
    expect(scalePath('M10,20a8,8,0,0110,10H40V50h-10Z', 0.5, 1, 2)).toBe('M6 12a4 4 0 0 1 5 5H21V27h-5Z');
  });

  it('keeps a duotone icon in two levels', () => {
    const svg = symbolSvg('<svg><path d="M0,0H8" opacity="0.2"/><path d="M0,0V8"/></svg>');
    expect(svg).toContain('hierarchical-1:tertiary');
    expect(svg).toContain('hierarchical-0:primary');
  });

  it('refuses a shape it cannot scale', () => {
    expect(() => symbolSvg('<svg><path d="M0,0H8"/><circle r="4"/></svg>')).toThrow();
  });

  it('has the table and a symbol for every name of the map', () => {
    const map = readMap();
    expect(readFileSync(new URL('AppIconNames.swift', kit), 'utf8').replaceAll('\r\n', '\n')).toBe(swiftTable(map));
    for (const [, file] of map) {
      expect(existsSync(new URL(`Resources/Icons.xcassets/${assetName(file)}.symbolset/${file.split('/')[1]}.svg`, kit)), file).toBe(true);
    }
  });
});
