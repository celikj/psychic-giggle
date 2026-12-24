import { describe, it, expect } from 'vitest';
import { spawnSync } from 'node:child_process';
import { mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';
import { pickSimulator } from './pick-ios-simulator.mjs';

// The shape of `xcrun simctl list -j devices available`: runtimes keyed by
// identifier, each with its devices. [name, udid] pairs, plus the odd ones.
function simulatorList(runtimes) {
  const devices = {};
  for (const [version, names] of Object.entries(runtimes)) {
    devices[`com.apple.CoreSimulator.SimRuntime.iOS-${version}`] = names.map((name, i) => {
      const extra = typeof name === 'string' ? {} : name;
      return { name: typeof name === 'string' ? name : name.name, udid: `00000000-0000-0000-0000-${String(i).padStart(12, '0')}`, state: 'Shutdown', isAvailable: true, ...extra };
    });
  }
  return { devices };
}

describe('pickSimulator', () => {
  it('takes an iPhone on the newest runtime the tests support', () => {
    const pick = pickSimulator(simulatorList({
      '16-4': ['iPhone 8'],
      '18-5': ['iPhone 15', 'iPhone 16 Pro'],
      '26-0': ['iPhone 17', 'iPhone Air'],
    }));
    expect(pick).toMatchObject({ name: 'iPhone 17', version: '26.0' });
  });

  it('compares version numbers, not strings: iOS 18 is newer than iOS 9', () => {
    const pick = pickSimulator(simulatorList({ '9-3': ['iPhone 6s'], '18-5': ['iPhone 15'] }));
    expect(pick).toMatchObject({ name: 'iPhone 15', version: '18.5' });
  });

  it('breaks a tie on the name, alphabetically', () => {
    const pick = pickSimulator(simulatorList({ '26-4': ['iPhone 17 Pro Max', 'iPhone 17 Pro', 'iPhone 17'] }));
    expect(pick).toMatchObject({ name: 'iPhone 17', version: '26.4' });
  });

  it('ignores runtimes below the minimum, and a higher minimum narrows the choice', () => {
    const list = simulatorList({ '16-7': ['iPhone SE (3rd generation)'], '18-2': ['iPhone 16'] });
    expect(pickSimulator(list)).toMatchObject({ version: '18.2' });
    expect(pickSimulator(list, { minMajor: 26 })).toBeNull();
  });

  it('a maximum keeps newer runtimes out', () => {
    const list = simulatorList({ '18-6': ['iPhone 16'], '26-2': ['iPhone 17'] });
    expect(pickSimulator(list, { maxMajor: 18 })).toMatchObject({ version: '18.6' });
    expect(pickSimulator(list, { minMajor: 19, maxMajor: 25 })).toBeNull();
  });

  it('wants an iPhone: no iPad, no Vision, no watch, no non-iOS runtime', () => {
    const list = simulatorList({ '26-0': ['iPad Pro 13-inch (M4)', 'Apple Vision Pro', 'iPhone 17'] });
    list.devices['com.apple.CoreSimulator.SimRuntime.watchOS-26-0'] = [{ name: 'Apple Watch Series 10', udid: 'w', isAvailable: true }];
    list.devices['com.apple.CoreSimulator.SimRuntime.xrOS-2-0'] = [{ name: 'Apple Vision Pro', udid: 'v', isAvailable: true }];
    expect(pickSimulator(list)).toMatchObject({ name: 'iPhone 17' });
    expect(pickSimulator(simulatorList({ '26-0': ['iPad mini', 'Apple Vision Pro'] }))).toBeNull();
  });

  it('skips what cannot be run: unavailable devices, and ones without a UDID', () => {
    const pick = pickSimulator(simulatorList({
      '26-0': [
        { name: 'iPhone 17 Pro', isAvailable: false },
        { name: 'iPhone 17', udid: '' },
        { name: 'iPhone Air', udid: undefined },
        'iPhone 16e',
      ],
    }));
    expect(pick).toMatchObject({ name: 'iPhone 16e' });
  });

  it('says null, and never throws, when there is nothing to pick from', () => {
    expect(pickSimulator(simulatorList({}))).toBeNull();
    expect(pickSimulator({ devices: {} })).toBeNull();
    expect(pickSimulator({})).toBeNull();
    expect(pickSimulator(null)).toBeNull();
    expect(pickSimulator(simulatorList({ '16-7': ['iPhone SE (3rd generation)'] }))).toBeNull();
  });
});

describe('pick-ios-simulator.mjs on the command line', () => {
  const script = fileURLToPath(new URL('./pick-ios-simulator.mjs', import.meta.url));

  function run(args) {
    return spawnSync(process.execPath, [script, ...args], { encoding: 'utf8' });
  }

  function withList(runtimes, ...args) {
    const dir = mkdtempSync(join(tmpdir(), 'simulators-'));
    try {
      const file = join(dir, 'list.json');
      writeFileSync(file, JSON.stringify(simulatorList(runtimes)));
      return run(['--json', file, ...args]);
    } finally {
      rmSync(dir, { recursive: true, force: true });
    }
  }

  it('prints the UDID, and the simulator it took on stderr', () => {
    const result = withList({ '26-0': ['iPhone 17'] });
    expect(result.status).toBe(0);
    expect(result.stdout).toBe('00000000-0000-0000-0000-000000000000\n');
    expect(result.stderr).toBe('iPhone 17 (iOS 26.0)\n');
  });

  it('fails with a list of what it saw when nothing qualifies', () => {
    const result = withList({ '16-7': ['iPhone SE (3rd generation)'] });
    expect(result.status).toBe(1);
    expect(result.stdout).toBe('');
    expect(result.stderr).toContain('No available iPhone simulator with iOS 17 or later.');
    expect(result.stderr).toContain('iOS-16-7: iPhone SE (3rd generation)');
  });

  it('accepts a minimum version and refuses anything else', () => {
    expect(withList({ '18-5': ['iPhone 15'] }, '--min-ios', '18').status).toBe(0);
    expect(withList({ '18-5': ['iPhone 15'] }, '--min-ios', '26').status).toBe(1);
    expect(run(['--min-ios', 'seventeen']).status).toBe(2);
    expect(run(['--json']).status).toBe(2);
    expect(run(['--nonsense']).status).toBe(2);
  });
});
