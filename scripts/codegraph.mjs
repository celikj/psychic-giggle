import { execFileSync, spawnSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import { homedir } from 'node:os';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const PACKAGE = '@colbymchenry/codegraph';
const VERSION = '1.6.7';
const COMMANDS = ['explore', 'callers', 'callees', 'impact', 'implementations', 'node', 'query', 'status'];

const ROOT = fileURLToPath(new URL('..', import.meta.url));
const CACHE = join(homedir(), '.cache', 'steadlock');
const HOME = join(CACHE, `codegraph-${VERSION}`);
const BIN = join(HOME, 'node_modules', '.bin', 'codegraph');
const INDEX = join(ROOT, '.codegraph');
const COMPLETE = join(INDEX, 'complete');
const LOCK = join(CACHE, 'codegraph.lock');

const env = {
  ...process.env,
  CODEGRAPH_TELEMETRY: '0',
  CODEGRAPH_NO_DOWNLOAD: '1',
  CODEGRAPH_NO_UPDATE_CHECK: '1',
  NO_COLOR: '1',
};
const quiet = { cwd: ROOT, env, stdio: ['ignore', 'ignore', 'pipe'], timeout: 120_000 };

function lockIsAbandoned() {
  try {
    process.kill(Number(readFileSync(LOCK, 'utf8')), 0);
    return false;
  } catch (error) {
    return error.code === 'ESRCH';
  }
}

function oneAtATime(work) {
  mkdirSync(CACHE, { recursive: true });
  for (;;) {
    try {
      writeFileSync(LOCK, String(process.pid), { flag: 'wx' });
      break;
    } catch (error) {
      if (error.code !== 'EEXIST') throw error;
      if (lockIsAbandoned()) rmSync(LOCK, { force: true });
      else Atomics.wait(new Int32Array(new SharedArrayBuffer(4)), 0, 0, 200);
    }
  }
  try {
    work();
  } finally {
    rmSync(LOCK, { force: true });
  }
}

function install() {
  if (existsSync(BIN)) return;
  const staging = mkdtempSync(join(CACHE, 'staging-'));
  try {
    execFileSync(
      'npm',
      ['install', '--prefix', staging, '--ignore-scripts', '--no-audit', '--no-fund', `${PACKAGE}@${VERSION}`],
      quiet,
    );
    renameSync(staging, HOME);
  } finally {
    rmSync(staging, { recursive: true, force: true });
  }
}

function refreshIndex() {
  if (existsSync(COMPLETE)) {
    try {
      execFileSync(BIN, ['sync', '--quiet'], quiet);
      return;
    } catch {}
  }
  rmSync(INDEX, { recursive: true, force: true });
  execFileSync(BIN, ['init', '--local-only', '--yes'], quiet);
  writeFileSync(COMPLETE, '');
}

const [command, ...args] = process.argv.slice(2);
if (!COMMANDS.includes(command)) {
  console.error(`Usage: node scripts/codegraph.mjs <${COMMANDS.join('|')}> ...`);
  process.exit(2);
}

try {
  oneAtATime(() => {
    install();
    refreshIndex();
  });
} catch (error) {
  console.error(`Codegraph is not available here, search with grep instead. (${error.message.split('\n')[0]})`);
  process.exit(1);
}
process.exit(spawnSync(BIN, [command, ...args], { cwd: ROOT, env, stdio: 'inherit' }).status ?? 1);
