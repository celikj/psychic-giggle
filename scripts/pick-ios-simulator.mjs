#!/usr/bin/env node
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { resolve } from 'node:path';

function describe(list) {
  const lines = [];
  for (const [runtime, devices] of Object.entries(list?.devices ?? {})) {
    const names = (devices ?? []).map((d) => d.name ?? '?').join(', ') || 'no devices';
    lines.push(`  ${runtime.replace(/^com\.apple\.CoreSimulator\.SimRuntime\./, '')}: ${names}`);
  }
  return lines.length > 0 ? `Available:\n${lines.join('\n')}` : 'No simulator runtime is installed.';
}

export function pickSimulator(list, { minMajor = 17, maxMajor = Infinity } = {}) {
  const candidates = [];
  for (const [runtime, devices] of Object.entries(list?.devices ?? {})) {
    const match = /SimRuntime\.iOS-(\d+)(?:-(\d+))?/.exec(runtime);
    if (!match) continue;
    const major = Number(match[1]);
    const minor = Number(match[2] ?? 0);
    if (major < minMajor || major > maxMajor) continue;
    for (const device of devices ?? []) {
      if (device.isAvailable === false) continue;
      if (!/^iPhone\b/.test(device.name ?? '')) continue;
      if (typeof device.udid !== 'string' || device.udid === '') continue;
      candidates.push({ udid: device.udid, name: device.name, major, minor });
    }
  }
  if (candidates.length === 0) return null;
  candidates.sort((a, b) => b.major - a.major || b.minor - a.minor || a.name.localeCompare(b.name));
  const best = candidates[0];
  return { udid: best.udid, name: best.name, version: `${best.major}.${best.minor}` };
}

function main(argv) {
  let minMajor = 17;
  let maxMajor = Infinity;
  let list = null;
  for (let i = 0; i < argv.length; i++) {
    if (argv[i] === '--min-ios' && argv[i + 1] !== undefined) {
      minMajor = Number(argv[++i]);
    } else if (argv[i] === '--max-ios' && argv[i + 1] !== undefined) {
      maxMajor = Number(argv[++i]);
    } else if (argv[i] === '--json' && argv[i + 1] !== undefined) {
      list = JSON.parse(readFileSync(argv[++i], 'utf8'));
    } else {
      console.error(`Unknown or incomplete argument: ${argv[i]}`);
      return 2;
    }
  }
  if (!Number.isInteger(minMajor) || minMajor < 1) {
    console.error('--min-ios needs a whole iOS major version, e.g. 17');
    return 2;
  }
  if (maxMajor !== Infinity && !(Number.isInteger(maxMajor) && maxMajor >= minMajor)) {
    console.error('--max-ios needs a whole iOS major version, not below --min-ios, e.g. 18');
    return 2;
  }
  if (!list) {
    list = JSON.parse(execFileSync('xcrun', ['simctl', 'list', '-j', 'devices', 'available'], { encoding: 'utf8' }));
  }
  const pick = pickSimulator(list, { minMajor, maxMajor });
  if (!pick) {
    console.error(`No available iPhone simulator with iOS ${minMajor} or later.\n${describe(list)}`);
    return 1;
  }
  console.error(`${pick.name} (iOS ${pick.version})`);
  console.log(pick.udid);
  return 0;
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  process.exit(main(process.argv.slice(2)));
}
