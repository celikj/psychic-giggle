import { test, expect, type Page } from '@playwright/test';
import { DENIED_PROPERTIES } from '../src/lib/telemetryPostHog';

// Roadmap P1-18: PostHog gets exactly what Aptabase gets (read from the
// web-only recorder provider), and nothing ever reaches PostHog's servers
// from a test or from the screenshot build.
//
// In the browser, PostHog runs only when a test sets
// `window.__tlPostHogTestHost` to a mock host (src/lib/telemetry.ts
// `postHogGate`); this spec routes that host and answers it here.

const PINNED_NOW = new Date(2026, 6, 15, 12, 0, 0); // Wed 15 Jul 2026, 12:00 local
const MOCK_HOST = 'https://ph-mock.test';
// The screenshot-mode bundle served by the second webServer in playwright.config.ts.
const SCREENSHOT_BASE_URL = process.env.PW_SCREENSHOT_BASE_URL ?? 'http://localhost:4175';

type Props = Record<string, unknown>;
type Recorded = { event: string; props: Record<string, string | number | boolean> };
type Captured = { event: string; properties: Props; $set?: Props; $set_once?: Props };

/** Routes the mock host and records every batch; aborts and counts anything sent to PostHog itself. */
async function mockPostHog(page: Page) {
  const captured: Captured[] = [];
  const mockRequests: string[] = [];
  const realPostHog: string[] = [];
  await page.context().route(/posthog\.com/i, async route => {
    realPostHog.push(route.request().url());
    await route.abort();
  });
  await page.context().route(`${MOCK_HOST}/**`, async route => {
    const req = route.request();
    const origin = req.headers()['origin'] ?? '*';
    const cors = {
      'access-control-allow-origin': origin,
      'access-control-allow-credentials': 'true',
      'access-control-allow-headers': '*',
      'access-control-allow-methods': 'POST, GET, OPTIONS',
    };
    if (req.method() === 'OPTIONS') {
      await route.fulfill({ status: 204, headers: cors });
      return;
    }
    mockRequests.push(req.url());
    const body = req.postData();
    if (body) {
      const parsed = JSON.parse(body) as { batch?: Captured[] } | Captured[];
      const batch = Array.isArray(parsed) ? parsed : parsed.batch ?? [parsed as unknown as Captured];
      captured.push(...batch);
    }
    await route.fulfill({ status: 200, headers: { ...cors, 'content-type': 'application/json' }, body: '{"status":1}' });
  });
  return { captured, mockRequests, realPostHog };
}

async function recorded(page: Page): Promise<Recorded[]> {
  return page.evaluate(() => (window as unknown as { __tlTelemetryEvents?: Recorded[] }).__tlTelemetryEvents ?? []);
}

/** The app's own props: PostHog's `$…` properties, `token` and `distinct_id` left out. */
function appProps(properties: Props): Props {
  return Object.fromEntries(Object.entries(properties).filter(([k]) => !k.startsWith('$') && k !== 'token' && k !== 'distinct_id'));
}

/** Lets the SDK load (after the first paint) and flush its 3 s batch. */
async function flushPostHog(page: Page) {
  await page.clock.runFor(4000);
}

async function skipOnboarding(page: Page) {
  await page.getByRole('button', { name: 'Skip', exact: true }).click();
  await page.getByRole('button', { name: 'Get Started' }).click();
  await page.getByRole('button', { name: 'Not now' }).click();
  await page.getByRole('button', { name: 'Skip for now' }).click();
  await page.getByRole('button', { name: 'Close' }).click({ timeout: 2000 }).catch(() => { /* no paywall */ });
}

test.beforeEach(async ({ page }) => {
  await page.clock.install({ time: PINNED_NOW });
  await page.addInitScript(host => {
    const w = window as unknown as { __tlRecordTelemetry: boolean; __tlPostHogTestHost: string };
    w.__tlRecordTelemetry = true;
    w.__tlPostHogTestHost = host;
  }, MOCK_HOST);
});

test('PostHog gets the same event names and props as Aptabase, and nothing else of the page', async ({ page }) => {
  const ph = await mockPostHog(page);
  await page.goto('/');
  await skipOnboarding(page);
  await flushPostHog(page);

  const fromRecorder = await recorded(page);
  expect(fromRecorder.length).toBeGreaterThan(5);
  await expect.poll(() => ph.captured.length).toBe(fromRecorder.length);

  const fromPostHog = ph.captured.map(c => ({ event: c.event, props: appProps(c.properties) }));
  expect(fromPostHog).toEqual(fromRecorder);
  // The P1-17 cohort and plan props are on every event, as for Aptabase.
  for (const e of fromPostHog) {
    expect(e.props).toMatchObject({ install_week: '2026-W29', days_since_install: '0', build: 'web', distribution: 'web' });
    expect(['unknown', 'free']).toContain(e.props.plan);
  }

  for (const c of ph.captured) {
    // No URL, referrer or page properties, and no automatic events.
    for (const denied of DENIED_PROPERTIES) expect(c.properties).not.toHaveProperty(denied);
    expect(c.event.startsWith('$')).toBe(false);
    // Anonymous (no RevenueCat in the browser): no person properties.
    expect(c.$set ?? c.properties.$set).toBeUndefined();
    expect(c.properties.$process_person_profile).toBe(false);
  }
  // Only event batches: no flags, remote config or script requests.
  for (const url of ph.mockRequests) expect(new URL(url).pathname).toMatch(/^\/(e|i\/v0\/e|batch)\/?$/);
  expect(ph.realPostHog).toEqual([]);
});

test('the anonymous id survives a web view reload (localStorage)', async ({ page }) => {
  const ph = await mockPostHog(page);
  await page.goto('/');
  await expect(page.getByRole('button', { name: 'Skip', exact: true })).toBeVisible();
  await flushPostHog(page);
  await expect.poll(() => ph.captured.length).toBeGreaterThan(0);
  const before = ph.captured[0].properties.distinct_id;
  expect(typeof before).toBe('string');

  const seen = ph.captured.length;
  await page.reload();
  await expect(page.getByRole('button', { name: 'Skip', exact: true })).toBeVisible();
  await flushPostHog(page);
  // The reloaded page's own launch: the second open of the day.
  await expect.poll(() => ph.captured.slice(seen).some(c => c.event === 'appLaunched' && c.properties.session_index === '2')).toBe(true);
  for (const c of ph.captured) expect(c.properties.distinct_id).toBe(before);
  expect(ph.realPostHog).toEqual([]);
});

test('the screenshot build never loads or sends PostHog, even when a test asks for it', async ({ page }) => {
  const ph = await mockPostHog(page);
  await page.goto(SCREENSHOT_BASE_URL);
  await expect(page.locator('#root')).not.toBeEmpty();
  await flushPostHog(page);
  await page.clock.runFor(10_000);
  expect(ph.mockRequests).toEqual([]);
  expect(ph.realPostHog).toEqual([]);
  const keys = await page.evaluate(() => Object.keys(localStorage));
  expect(keys.filter(k => k.startsWith('ph_'))).toEqual([]);
});
