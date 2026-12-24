// Writes the app's icon set into the kit: Phosphor Icons (MIT) as custom
// symbol images, so they take a font's size, a tint and hierarchical
// rendering as SF Symbols do. Reads scripts/icons/map.json.
//
//   npm pack @phosphor-icons/core@2.1.1 && tar xzf phosphor-icons-core-2.1.1.tgz
//   node scripts/build-icons.mjs package
//
// The icons are fills on a 256-point square. Each is scaled into Apple's
// symbol template (100 points, cap height 70.459) and centred on the capitals;
// a duotone icon's pale layer becomes the tertiary level.
import { cpSync, mkdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ARGUMENTS = { M: 2, L: 2, H: 1, V: 1, C: 6, S: 4, Q: 4, T: 2, A: 7, Z: 0 };

/** Scales a path's data about its origin and moves it by (dx, dy). */
export function scalePath(data, k, dx, dy) {
  let i = 0;
  const skip = () => { while (i < data.length && /[\s,]/.test(data[i])) i += 1; };
  const number = () => {
    skip();
    const found = /^[+-]?(\d+\.?\d*|\.\d+)(e[+-]?\d+)?/i.exec(data.slice(i));
    if (!found) throw new Error(`Not a number at ${i}: ${data.slice(i, i + 20)}`);
    i += found[0].length;
    return Number(found[0]);
  };
  // An arc's flags are one digit each and may stand with no separator.
  const flag = () => { skip(); const f = data[i]; if (f !== '0' && f !== '1') throw new Error(`Not a flag: ${f}`); i += 1; return Number(f); };
  const round = (n) => String(Math.round(n * 1000) / 1000);
  let out = '';
  let command = '';
  let first = true;
  for (skip(); i < data.length; skip()) {
    if (/[a-z]/i.test(data[i])) { command = data[i]; i += 1; } else if (command === 'M') command = 'L'; else if (command === 'm') command = 'l';
    const upper = command.toUpperCase();
    if (!(upper in ARGUMENTS)) throw new Error(`Unknown command ${command}`);
    // A leading lowercase m is absolute.
    const absolute = command === upper || first;
    first = false;
    const x = (n) => round(n * k + (absolute ? dx : 0));
    const y = (n) => round(n * k + (absolute ? dy : 0));
    let args = [];
    if (upper === 'A') {
      args = [round(number() * k), round(number() * k), round(number()), flag(), flag()];
      args.push(x(number()), y(number()));
    } else if (upper === 'H') args = [x(number())];
    else if (upper === 'V') args = [y(number())];
    else for (let n = 0; n < ARGUMENTS[upper]; n += 1) args.push(n % 2 === 0 ? x(number()) : y(number()));
    out += command + args.join(' ');
  }
  return out;
}

// The three sizes of the template (Xcode asks for the medium one): icon scale and baseline. A 208-point circle comes out as wide as SF Symbols' at each.
const SIZES = [['S', 0.41, 696], ['M', 0.52, 1126], ['L', 0.67, 1556]];
const CAP = 70.459;

export function symbolSvg(svg) {
  const paths = [...svg.matchAll(/<path\b([^>]*)\/>/g)].map(([, attributes]) => ({
    d: / d="([^"]+)"/.exec(` ${attributes}`)[1],
    pale: /opacity="0?\.2"/.test(attributes),
  }));
  const drawn = (svg.match(/<(path|rect|circle|polygon|polyline|line|ellipse)\b/g) ?? []).length;
  if (paths.length === 0 || paths.length !== drawn) throw new Error('Only <path> shapes are handled');
  const left = 1450;
  const glyph = ([size, scale, baseline]) => {
    const body = paths.map(({ d, pale }) => {
      const level = pale ? 'hierarchical-1:tertiary' : 'hierarchical-0:primary';
      return `<path class="monochrome-0 multicolor-0:tintColor ${level}" d="${scalePath(d, scale, 0, -128 * scale - CAP / 2)}"/>`;
    });
    return `<g id="Regular-${size}" transform="matrix(1 0 0 1 ${left} ${baseline})">\n${body.join('\n')}\n</g>`;
  };
  // The icon's own side room, less a little.
  const margins = ([size, scale, baseline]) => margin(`left-margin-Regular-${size}`, left + 14 * scale, baseline) + margin(`right-margin-Regular-${size}`, left + 242 * scale, baseline);
  const guide = (id, y) => `<line id="${id}" style="fill:none;stroke:#27AAE1;stroke-width:0.5;" x1="263" x2="3036" y1="${y}" y2="${y}"/>`;
  const margin = (id, x, baseline) => `<line id="${id}" style="fill:none;stroke:#00AEEF;stroke-width:0.5;" x1="${x.toFixed(3)}" x2="${x.toFixed(3)}" y1="${baseline - 95.215}" y2="${baseline + 24.121}"/>`;
  return `<?xml version="1.0" encoding="UTF-8"?>
<svg version="1.1" xmlns="http://www.w3.org/2000/svg" width="3300" height="2200">
<g id="Notes"><rect id="artboard" style="fill:white;opacity:1" width="3300" height="2200" x="0" y="0"/><text id="template-version" style="stroke:none;fill:black;font-family:sans-serif;font-size:13;text-anchor:end;" transform="matrix(1 0 0 1 3036 1933)">Template v.3.0</text></g>
<g id="Guides">
${guide('Baseline-S', 696)}${guide('Capline-S', 625.541)}
${guide('Baseline-M', 1126)}${guide('Capline-M', 1055.54)}
${guide('Baseline-L', 1556)}${guide('Capline-L', 1485.54)}
${SIZES.map(margins).join('')}
</g>
<g id="Symbols">
${SIZES.map(glyph).join('\n')}
</g>
</svg>
`;
}

const root = fileURLToPath(new URL('..', import.meta.url));
export const readMap = () => Object.entries(JSON.parse(readFileSync(join(root, 'scripts/icons/map.json'), 'utf8'))).filter(([name]) => name !== '_comment');
export const assetName = (file) => `icon.${file.split('/')[1]}`;

export function swiftTable(map) {
  return `// Written by scripts/build-icons.mjs from scripts/icons/map.json. Do not edit by hand.

extension AppIcon {
    /// SF Symbols name -> the kit's symbol image.
    static let drawn: [String: String] = [
${map.map(([name, file]) => `        "${name}": "${assetName(file)}",`).join('\n')}
    ]
}
`;
}

if (process.argv[1] && fileURLToPath(import.meta.url) === process.argv[1]) {
  const source = process.argv[2];
  if (!source) throw new Error('Usage: node scripts/build-icons.mjs <folder of @phosphor-icons/core>');
  const kit = join(root, 'ios/App/TaskLockKit/Sources/TaskLockKit');
  const catalog = join(kit, 'Resources/Icons.xcassets');
  const info = { author: 'xcode', version: 1 };
  const json = (value) => `${JSON.stringify(value, null, 2)}\n`;
  rmSync(catalog, { recursive: true, force: true });
  mkdirSync(catalog, { recursive: true });
  writeFileSync(join(catalog, 'Contents.json'), json({ info }));
  const map = readMap();
  for (const file of new Set(map.map(([, f]) => f))) {
    const folder = join(catalog, `${assetName(file)}.symbolset`);
    const name = `${file.split('/')[1]}.svg`;
    mkdirSync(folder);
    writeFileSync(join(folder, name), symbolSvg(readFileSync(join(source, 'assets', `${file}.svg`), 'utf8')));
    writeFileSync(join(folder, 'Contents.json'), json({ info, symbols: [{ filename: name, idiom: 'universal' }] }));
  }
  cpSync(join(source, 'LICENSE'), join(kit, 'Resources/Phosphor-LICENSE.txt'));
  writeFileSync(join(kit, 'AppIconNames.swift'), swiftTable(map));
}
