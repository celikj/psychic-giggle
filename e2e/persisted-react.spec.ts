/**
 * usePersisted's write rules on real React 18 in Chromium, with StrictMode on
 * and off (P2-02c): no write is lost when a second web edit arrives while the
 * first one's write is pending (#69 review, B1), and a native change is never
 * written back (N1). The unit suite checks the same on a stand-in for React;
 * this runs React's own scheduler and effect order.
 *
 * The harness (e2e/harness/) is bundled here with esbuild, which Vite ships,
 * with the store module swapped for an in-memory one. It needs no server.
 */
import { test, expect, type Page } from '@playwright/test';
import { build } from 'esbuild';
import { fileURLToPath } from 'node:url';
import { dirname, join } from 'node:path';

const here = dirname(fileURLToPath(import.meta.url));
let bundle = '';

test.beforeAll(async () => {
  const result = await build({
    entryPoints: [join(here, 'harness/persistedHarness.tsx')],
    bundle: true,
    write: false,
    format: 'iife',
    jsx: 'automatic',
    define: { 'process.env.NODE_ENV': '"development"' },
    logLevel: 'silent',
    plugins: [{
      name: 'fake-store',
      setup(b) {
        b.onResolve({ filter: /\/lib\/store$/ }, () => ({ path: join(here, 'harness/fakeStore.ts') }));
      },
    }],
  });
  bundle = result.outputFiles[0].text;
});

type Win = {
  __mount: (strict: boolean, withChild: boolean) => void;
  __set: (v: string) => void;
  __store: { writes: [string, string][]; data: Map<string, string>; emit: (key: string, value: string) => void };
};

async function open(page: Page, strict: boolean, withChild: boolean) {
  await page.setContent('<div id="root"></div>');
  await page.evaluate(() => { (window as unknown as { __initial: Record<string, string> }).__initial = { tl_probe: '"v0"' }; });
  await page.addScriptTag({ content: bundle });
  await page.evaluate(([s, c]) => (window as unknown as Win).__mount(s, c), [strict, withChild] as const);
  await expect(page.locator('#hydrated')).toHaveText('true');
}

const writes = (page: Page) => page.evaluate(() => (window as unknown as Win).__store.writes.map(([, v]) => v));
const stored = (page: Page) => page.evaluate(() => (window as unknown as Win).__store.data.get('tl_probe'));

for (const strict of [false, true]) {
  const mode = strict ? 'StrictMode' : 'no StrictMode';

  test(`a child's edit made while the parent's write is pending is written (${mode})`, async ({ page }) => {
    await open(page, strict, true);
    await page.evaluate(() => (window as unknown as Win).__set('v1'));
    await expect(page.locator('#value')).toHaveText('v2');
    await expect.poll(() => stored(page)).toBe('"v2"');
    expect(await writes(page)).toEqual(['"v1"', '"v2"']);
  });

  test(`native changes are shown and never written back, in one task or two (${mode})`, async ({ page }) => {
    await open(page, strict, false);
    await page.evaluate(() => {
      const store = (window as unknown as Win).__store;
      store.emit('tl_probe', '"A"');
      store.emit('tl_probe', '"B"');
    });
    await expect(page.locator('#value')).toHaveText('B');
    await page.evaluate(() => new Promise<void>(resolve => {
      const store = (window as unknown as Win).__store;
      store.emit('tl_probe', '"C"');
      setTimeout(() => { store.emit('tl_probe', '"D"'); setTimeout(resolve, 50); }, 0);
    }));
    await expect(page.locator('#value')).toHaveText('D');
    await page.waitForTimeout(100);
    expect(await writes(page)).toEqual([]);
    expect(await stored(page)).toBe('"D"');
  });

  test(`a web edit after a native change is written (${mode})`, async ({ page }) => {
    await open(page, strict, false);
    await page.evaluate(() => (window as unknown as Win).__store.emit('tl_probe', '"A"'));
    await expect(page.locator('#value')).toHaveText('A');
    await page.evaluate(() => (window as unknown as Win).__set('v9'));
    await expect.poll(() => stored(page)).toBe('"v9"');
    expect(await writes(page)).toEqual(['"v9"']);
  });
}
