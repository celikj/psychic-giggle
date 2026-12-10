// Ported from src/lib/telemetryDoc.test.ts (P3-08, the web tree deleted; the
// web-layer halves of it died with their subjects): docs/telemetry.md stays in
// step with the code. The event names come from the shared fixture both test
// layers are held to, and the doc rows the older tasks pinned stay pinned.
import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = fileURLToPath(new URL('..', import.meta.url));
const read = (...parts) => readFileSync(join(ROOT, ...parts), 'utf8');

describe('docs/telemetry.md stays in step with the code', () => {
  const doc = read('docs', 'telemetry.md');

  /** Every string of the events fixture, whichever group lists it. */
  function names(value) {
    if (Array.isArray(value)) return value.flatMap(names);
    if (value && typeof value === 'object') return Object.values(value).flatMap(names);
    return typeof value === 'string' ? [value] : [];
  }

  it('has a row for every event the app can send', () => {
    const events = names(JSON.parse(read('src', 'lib', '__fixtures__', 'telemetry-events.json')));
    expect(events.length).toBeGreaterThan(40);
    for (const name of events) {
      // A family shares a row, its later members by the words after a shared head:
      // `screen_time_apps_selected` / `_apps_picker_dismissed`.
      const parts = name.split('_');
      const inARow = doc.split('\n').some(line => parts.slice(1).some((_, i) =>
        line.includes(parts.slice(0, i + 1).join('_')) && line.includes('`_' + parts.slice(i + 1).join('_') + '`')));
      expect(doc.includes(`\`${name}\``) || inARow, name).toBe(true);
    }
  });

  it("writes down notification_permission_result.source = trial_reminder, the paywall's ask", () => {
    const row = doc.split('\n').find(line => line.startsWith('| `notification_permission_result`'));
    expect(row).toBeDefined();
    expect(row).toContain('`trial_reminder`');
    expect(row).toContain('Only `prior = prompt` means the system dialog was shown');
    expect(doc).toMatch(/trial_reminder[\s\S]{0,200}P2-05b/);
  });

  it('writes down the three codes of offerings_unavailable.reason, and that they are codes since P2-05b', () => {
    const row = doc.split('\n').find(line => line.startsWith('| `offerings_unavailable`'));
    expect(row).toBeDefined();
    for (const code of ['`empty_offering`', '`no_offering`', '`error`']) expect(row).toContain(code);
    expect(doc).toMatch(/`offerings_unavailable\.reason`[\s\S]{0,300}P2-05b/);
  });

  it('says which layer sends each paywall event since P2-05b', () => {
    for (const name of [
      'paywall_viewed', 'paywall_dismissed', 'purchase_started', 'trial_started', 'purchase_completed',
      'purchase_cancelled', 'purchase_pending', 'purchase_failed', 'restore_started', 'restore_completed', 'restore_failed',
    ]) {
      expect(doc, name).toMatch(new RegExp(`^\\| \`${name}\` \\| native \\|`, 'm'));
    }
    // P3-08's fix round ported the question natively; the row says so.
    expect(doc).toMatch(/^\| `paywall_dismiss_reason` \| native \|/m);
  });

  it("writes down weekly_report_viewed's three properties and the new paywall source, since P2-06b", () => {
    const row = doc.split('\n').find(line => line.startsWith('| `weekly_report_viewed`'));
    expect(row).toBeDefined();
    for (const prop of ['`trigger`', '`attempts`', '`offer`']) expect(row).toContain(prop);
    expect(row).toContain('P2-06b');
    // The buckets, both trigger values and the four offer values, each where the event is explained.
    const section = doc.slice(doc.indexOf('| `weekly_report_viewed`'), doc.indexOf('## Two layers'));
    for (const value of ['`day7`', '`user`', '`0`', '`1-2`', '`3-5`', '`6-10`', '`11-20`', '`21+`', '`free_trial`', '`plans`', '`teaser`', '`none`']) {
      expect(section, value).toContain(value);
    }
    expect(section).toMatch(/Never sent: the raw count/);
    // The paywall the report opens keeps paywall_viewed, with the report as its source.
    expect(doc).toMatch(/`source`: [\s\S]{0,400}`weekly_report`/);
    expect(doc).toMatch(/never after a `proactive` paywall/);
  });
});
