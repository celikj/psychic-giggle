import { expect, test } from '@playwright/test';
import { APP_DISPLAY_NAME } from '../src/lib/appName';

test.use({ locale: 'de-DE', viewport: { width: 320, height: 700 } });

test('German onboarding and navigation fit on a narrow phone', async ({ page }) => {
  await page.goto('/');
  await expect(page.locator('html')).toHaveAttribute('lang', 'de-DE');
  await expect(page.getByText(`Willkommen bei ${APP_DISPLAY_NAME}`)).toBeVisible();
  await page.getByRole('button', { name: 'Überspringen', exact: true }).click();
  await page.getByRole('button', { name: 'Loslegen', exact: true }).click();
  await page.getByRole('button', { name: 'Jetzt nicht', exact: true }).click();
  await page.getByRole('button', { name: 'Vorerst überspringen', exact: true }).click();
  await expect(page.getByText('Noch keine Aufgaben')).toBeVisible();
  await page.getByRole('button', { name: 'Einstellungen', exact: true }).click();
  await expect(page.getByRole('heading', { name: 'Einstellungen' })).toBeVisible();
  const clipped = await page.locator('nav button span').evaluateAll(labels =>
    labels.some(label => label.scrollWidth > label.clientWidth + 1),
  );
  expect(clipped).toBe(false);
  expect(await page.locator('html').evaluate(el => el.scrollWidth <= el.clientWidth)).toBe(true);
});
