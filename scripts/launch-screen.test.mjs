import { describe, it, expect } from 'vitest';
import { existsSync, readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { parsePropertyList } from './property-list.mjs';

const ROOT = fileURLToPath(new URL('..', import.meta.url));
const ASSETS = ROOT + 'ios/App/App/Assets.xcassets/';
const readJSON = (path) => JSON.parse(readFileSync(path, 'utf8'));
const plist = parsePropertyList(readFileSync(ROOT + 'ios/App/App/Info.plist', 'utf8'));
const storyboard = readFileSync(ROOT + `ios/App/App/Base.lproj/${plist.UILaunchStoryboardName}.storyboard`, 'utf8');

const isDark = (entry) =>
  (entry.appearances ?? []).some((a) => a.appearance === 'luminosity' && a.value === 'dark');
const isAny = (entry) => !entry.appearances || entry.appearances.length === 0;

function pngSize(path) {
  const bytes = readFileSync(path);
  expect(bytes.subarray(1, 4).toString('latin1'), path).toBe('PNG');
  return [bytes.readUInt32BE(16), bytes.readUInt32BE(20)];
}

function channel(text) {
  if (/^0x/i.test(text)) return parseInt(text, 16);
  const value = Number(text);
  return value <= 1 && text.includes('.') ? Math.round(value * 255) : value;
}

function hex(color) {
  const { red, green, blue } = color.components;
  return '#' + [red, green, blue].map((c) => channel(c).toString(16).padStart(2, '0').toUpperCase()).join('');
}

describe('the launch screen', () => {
  it('is the storyboard Info.plist names', () => {
    expect(plist.UILaunchStoryboardName).toBe('LaunchScreen');
    expect(storyboard).toContain('launchScreen="YES"');
  });

  it('draws the named background colour and the logo, and nothing else from the catalog', () => {
    expect(storyboard).toContain('<color key="backgroundColor" name="LaunchBackground"/>');
    expect(storyboard).toContain('image="LaunchLogo"');
    const images = [...storyboard.matchAll(/image="([^"]+)"/g)].map((m) => m[1]);
    expect(images).toEqual(['LaunchLogo']);
    expect(storyboard).not.toMatch(/Splash/);
    expect(existsSync(ASSETS + 'Splash.imageset')).toBe(false);
  });

  it('has a background colour with a light and a dark appearance: the light page and the dark page', () => {
    const colors = readJSON(ASSETS + 'LaunchBackground.colorset/Contents.json').colors;
    const any = colors.filter(isAny);
    const dark = colors.filter(isDark);
    expect(any).toHaveLength(1);
    expect(dark).toHaveLength(1);
    const palette = readFileSync(ROOT + 'ios/App/TaskLockKit/Sources/TaskLockKit/Palette.swift', 'utf8');
    expect(palette).toMatch(/case \.page, [^\n]*return PaletteRGB\(0xE8E5E3\)/);
    expect(hex(any[0].color)).toBe('#E8E5E3');
    expect(hex(dark[0].color)).toBe('#12100F');
  });

  it('has a logo with a light and a dark appearance at every scale, each file present and the same size', () => {
    const dir = ASSETS + 'LaunchLogo.imageset/';
    const images = readJSON(dir + 'Contents.json').images;
    for (const scale of ['1x', '2x', '3x']) {
      const atScale = images.filter((entry) => entry.scale === scale);
      const any = atScale.filter(isAny);
      const dark = atScale.filter(isDark);
      expect(any, scale).toHaveLength(1);
      expect(dark, scale).toHaveLength(1);
      const side = 640 * Number(scale[0]);
      for (const entry of [...any, ...dark]) {
        expect(existsSync(dir + entry.filename), entry.filename).toBe(true);
        expect(pngSize(dir + entry.filename), entry.filename).toEqual([side, side]);
      }
    }
    expect(storyboard).toContain('<image name="LaunchLogo" width="640" height="640"/>');
  });
});
