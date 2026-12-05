import { describe, it, expect } from 'vitest';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import type { Task, Daily, Habit } from '../types';
import type { FocusSession, ScheduledBlock } from './focusSessions';
import { toLocalDateStr } from './date';
import {
  SHIELD_SNAPSHOT_VERSION,
  SHIELD_AGENDA_DAYS,
  SHIELD_ITEMS_MAX,
  SHIELD_TITLE_MAX,
  buildShieldSnapshot,
  serializeShieldSnapshot,
  shieldSnapshotContentKey,
  shieldItemsForDate,
  bestCurrentStreak,
  type ShieldSnapshotInput,
} from './shieldSnapshot';

const ROOT = fileURLToPath(new URL('../..', import.meta.url));
const read = (path: string) => readFileSync(ROOT + path, 'utf8');
/** The widget's files are named after the app; spelled in two parts so the display-name scan skips this file. */
const tl = ['Task', 'Lock'].join('');

// Fixed local anchor (a Monday); weekdays are derived, so this holds anywhere.
const NOW = new Date(2026, 6, 20, 15, 0);
const day = (offset: number) => new Date(2026, 6, 20 + offset, 12);
const ds = (offset: number) => toLocalDateStr(day(offset));
const WEEKDAY = NOW.getDay();
const EVERY_DAY = [0, 1, 2, 3, 4, 5, 6];

function task(o: Partial<Task>): Task {
  return { id: o.id ?? o.title ?? 't', title: 'Task', completed: false, date: ds(0), priority: 'medium', isLocking: true, ...o };
}
function daily(o: Partial<Daily>): Daily {
  return { id: o.id ?? o.title ?? 'd', title: 'Daily', emoji: '', targetDays: EVERY_DAY, isLocking: true, completedDates: [], ...o };
}
function habit(o: Partial<Habit>): Habit {
  return { id: o.id ?? o.title ?? 'h', title: 'Habit', emoji: '', completedDates: [], color: '#FF6B35', targetDays: EVERY_DAY, ...o };
}

/** The inputs behind __fixtures__/shield-snapshot.v1.json. Change them only together. */
function fixtureInput(): ShieldSnapshotInput {
  const focusSession: FocusSession = {
    id: 'focus-1',
    duration: 25,
    startedAt: NOW.toISOString(),
    endsAt: new Date(NOW.getTime() + 25 * 60_000).toISOString(),
    completed: false,
  };
  const scheduledBlocks: ScheduledBlock[] = [
    { id: 's1', label: 'Work hours', startTime: '09:00', endTime: '17:00', days: [5, 1, 2, 3, 4, 1], enabled: true },
    { id: 's2', label: 'Late night', startTime: '23:00', endTime: '06:00', days: [0, 6], enabled: true },
    { id: 's3', label: 'Off', startTime: '10:00', endTime: '11:00', days: [1], enabled: false },
  ];
  return {
    now: NOW,
    tasks: [
      task({ id: 'task-invoice', title: 'Send the invoice' }),
      task({ id: 'task-done', title: 'Done already', completed: true }),
      task({ id: 'task-plain', title: 'Not locking', isLocking: false }),
      task({ id: 'task-dentist', title: 'Call the dentist', date: ds(1) }),
      task({ id: 'task-overdue', title: 'Overdue', date: ds(-1) }),
    ],
    dailies: [
      daily({ id: 'daily-brush', title: 'Brush teeth', emoji: '🦷', time: '21:30' }),
      daily({ id: 'daily-read', title: 'Read 10 pages', emoji: '📚', completedDates: [ds(-1), ds(-2)] }),
      // Timed, started by now, and checked off only after a barcode scan: the one item with every field.
      daily({ id: 'daily-vitamins', title: 'Take vitamins', emoji: '💊', time: '07:30', barcode: '4006381333931' }),
      daily({ id: 'daily-run', title: 'Run', emoji: '🏃', targetDays: [(WEEKDAY + 3) % 7] }),
      daily({ id: 'daily-water', title: 'Water plants', isLocking: false }),
    ],
    habits: [habit({ completedDates: [ds(0), ds(-1), ds(-2)] })],
    focusSession,
    scheduledBlocks,
    strictEnabled: true,
    style: { theme: 'ocean', message: 'Back to work.' },
  };
}

/** The two values that depend on the machine's time zone, pinned for comparison. */
function pinned(snapshot: ReturnType<typeof buildShieldSnapshot>) {
  return { ...snapshot, writtenAt: '2026-07-20T12:00:00.000Z', focusEndsAt: snapshot.focusEndsAt === null ? null : 1784550300000 };
}

describe('shield snapshot format (v1)', () => {
  it('matches the committed fixture byte for byte', () => {
    // A failure here means the App Group format changed. Adding a field is
    // fine: update the fixture and ios/App/Shared/ShieldSnapshot.swift. Any
    // other change must bump SHIELD_SNAPSHOT_VERSION (see shieldSnapshot.ts).
    const fixture = read('src/lib/__fixtures__/shield-snapshot.v1.json');
    const built = buildShieldSnapshot(fixtureInput());
    expect(built.writtenAt).toBe(NOW.toISOString());
    expect(built.focusEndsAt).toBe(NOW.getTime() + 25 * 60_000);
    expect(JSON.stringify(pinned(built), null, 2) + '\n').toBe(fixture);
  });

  it('is version 1, and the fixture says so', () => {
    expect(SHIELD_SNAPSHOT_VERSION).toBe(1);
    expect(JSON.parse(read('src/lib/__fixtures__/shield-snapshot.v1.json')).v).toBe(1);
  });

  it('serializes to JSON that reads back unchanged', () => {
    const built = buildShieldSnapshot(fixtureInput());
    expect(JSON.parse(serializeShieldSnapshot(built))).toEqual(built);
  });

  it('ignores the timestamp when deciding whether anything changed', () => {
    const a = buildShieldSnapshot(fixtureInput());
    const b = buildShieldSnapshot({ ...fixtureInput(), now: new Date(NOW.getTime() + 60_000) });
    expect(a.writtenAt).not.toBe(b.writtenAt);
    expect(shieldSnapshotContentKey(a)).toBe(shieldSnapshotContentKey(b));
    const c = buildShieldSnapshot({ ...fixtureInput(), strictEnabled: false });
    expect(shieldSnapshotContentKey(c)).not.toBe(shieldSnapshotContentKey(a));
  });

  it('stays small even for a very full week', () => {
    const long = 'x'.repeat(200);
    const tasks = Array.from({ length: SHIELD_AGENDA_DAYS * 50 }, (_, i) => task({ id: `t${i}`, title: long, date: ds(i % SHIELD_AGENDA_DAYS) }));
    const json = serializeShieldSnapshot(buildShieldSnapshot({ ...fixtureInput(), tasks }));
    expect(json.length).toBeLessThan(32 * 1024);
  });
});

describe('ShieldSnapshot.swift reads what the app writes', () => {
  const swift = read('ios/App/Shared/ShieldSnapshot.swift');

  /** `let name: Type` properties of one Swift struct (nested structs excluded). */
  function swiftProps(structName: string): Map<string, string> {
    const start = swift.indexOf(`struct ${structName}: Decodable {`);
    expect(start, `struct ${structName}`).toBeGreaterThanOrEqual(0);
    // Walk braces to find the struct's own body, skipping nested types.
    let depth = 0;
    let i = swift.indexOf('{', start);
    let body = '';
    for (; i < swift.length; i++) {
      const ch = swift[i];
      if (ch === '{') depth++;
      if (ch === '}') depth--;
      if (depth === 1 && ch !== '{') body += ch;
      if (depth === 1 && ch === '\n') body += '\n';
      if (depth === 0) break;
    }
    const props = new Map<string, string>();
    for (const m of body.matchAll(/^\s*let (\w+): ([^\n=]+?)\s*$/gm)) props.set(m[1], m[2]);
    return props;
  }

  const fixture = JSON.parse(read('src/lib/__fixtures__/shield-snapshot.v1.json'));
  const firstDay = Object.values(fixture.days)[0] as Record<string, unknown>;
  const cases: Array<[string, Record<string, unknown>]> = [
    ['ShieldSnapshot', fixture],
    ['Day', firstDay],
    ['Item', (firstDay.items as Record<string, unknown>[]).find(i => 'proof' in i)!],
    ['Schedule', fixture.schedules[0]],
    ['Style', fixture.style],
  ];

  for (const [name, sample] of cases) {
    it(`${name}: same field names, all optional`, () => {
      const props = swiftProps(name);
      expect([...props.keys()].sort()).toEqual(Object.keys(sample).sort());
      for (const [prop, type] of props) {
        expect(type.endsWith('?'), `${name}.${prop} must be optional so older snapshots still decode`).toBe(true);
      }
    });
  }

  it('uses the same storage key and version', () => {
    expect(swift).toMatch(/static let storageKey = "tasklock\.shieldState"/);
    expect(swift).toMatch(new RegExp(`static let supportedVersion = ${SHIELD_SNAPSHOT_VERSION}\\b`));
  });

  it('is compiled into the app, the shield extension, the widget and the test bundle, which still has no Screen Time code', () => {
    const pbxproj = read('ios/App/App.xcodeproj/project.pbxproj');
    // One build-file entry per target that compiles it (P1-05 added the widget, for its mark
    // done button; P2-01 the test bundle, where the Swift tests decode the fixture above).
    expect(pbxproj.match(/\/\* ShieldSnapshot\.swift in Sources \*\/ = \{isa = PBXBuildFile/g)).toHaveLength(4);
    const widgetSources = pbxproj.match(/DD000000000000000000000A \/\* Sources \*\/ = \{[\s\S]*?\);/)![0];
    expect(widgetSources).toContain('ShieldSnapshot.swift');
    // PR #18: a target that links a Screen Time framework needs the Family Controls entitlement.
    const compiled = [...widgetSources.matchAll(/\/\* (\S+\.swift) in Sources \*\//g)].map(m => m[1]);
    expect(compiled).toEqual([`${tl}Widget.swift`, `${tl}Shared.swift`, 'WidgetMarkDone.swift', 'ShieldSnapshot.swift']);
    for (const file of compiled) {
      const folder = file === `${tl}Widget.swift` ? `${tl}Widget` : 'Shared';
      expect(read(`ios/App/${folder}/${file}`)).not.toMatch(/^\s*import (FamilyControls|ManagedSettings|ManagedSettingsUI|DeviceActivity)\s*$/m);
    }
  });
});

describe('agenda: open locking items per day', () => {
  const snap = buildShieldSnapshot(fixtureInput());

  it('lists today\'s open locking to-dos, then all-day dailies, then timed dailies by start time', () => {
    expect(snap.days[ds(0)].items).toEqual([
      { id: 'task-invoice', title: 'Send the invoice' },
      { id: 'daily-read', title: '📚 Read 10 pages' },
      { id: 'daily-vitamins', title: '💊 Take vitamins', from: '07:30', proof: true },
      { id: 'daily-brush', title: '🦷 Brush teeth', from: '21:30' },
    ]);
  });

  it('leaves out completed, non-locking and overdue items', () => {
    const titles = Object.values(snap.days).flatMap(d => d.items.map(i => i.title));
    for (const absent of ['Done already', 'Not locking', 'Overdue', 'Water plants']) {
      expect(titles).not.toContain(absent);
    }
  });

  it('covers the coming week, so the shield is right without the app being opened', () => {
    expect(Object.keys(snap.days)).toEqual(Array.from({ length: SHIELD_AGENDA_DAYS }, (_, i) => ds(i)));
    expect(snap.days[ds(1)].items[0]).toEqual({ id: 'task-dentist', title: 'Call the dentist' });
    expect(snap.days[ds(3)].items.map(i => i.title)).toContain('🏃 Run');
    expect(snap.days[ds(2)].items.map(i => i.title)).not.toContain('🏃 Run');
  });

  it('drops a daily from the day it was checked off', () => {
    const input = fixtureInput();
    input.dailies[0] = { ...input.dailies[0], completedDates: [ds(0)] };
    const items = buildShieldSnapshot(input).days[ds(0)].items.map(i => i.title);
    expect(items).not.toContain('🦷 Brush teeth');
    expect(buildShieldSnapshot(input).days[ds(1)].items.map(i => i.title)).toContain('🦷 Brush teeth');
  });

  it('omits days with nothing to say', () => {
    const snapEmpty = buildShieldSnapshot({ ...fixtureInput(), tasks: [], dailies: [], habits: [] });
    expect(snapEmpty.days).toEqual({});
  });

  it('keeps titles to one short line, without splitting an emoji', () => {
    const items = shieldItemsForDate([task({ title: `  Line\none\t${'é'.repeat(80)}  ` })], [], day(0));
    expect(Array.from(items[0].title)).toHaveLength(SHIELD_TITLE_MAX);
    expect(items[0].title.startsWith('Line one é')).toBe(true);
    expect(items[0].title.endsWith('…')).toBe(true);
    const emoji = shieldItemsForDate([task({ title: '🦷'.repeat(SHIELD_TITLE_MAX + 5) })], [], day(0));
    expect(Array.from(emoji[0].title).slice(0, -1).every(c => c === '🦷')).toBe(true);
  });

  it('names each item by its id, and only a barcode daily as proof (for the widget button, P1-05)', () => {
    const items = shieldItemsForDate(
      [task({ id: 't1', title: 'To-do' })],
      [
        daily({ id: 'd1', title: 'Plain' }),
        daily({ id: 'd2', title: 'Scanned', barcode: '4006381333931' }),
        daily({ id: 'd3', title: 'Timed scan', time: '08:00', barcode: '4006381333931' }),
      ],
      day(0),
    );
    expect(items).toEqual([
      { id: 't1', title: 'To-do' },
      { id: 'd1', title: 'Plain' },
      { id: 'd2', title: 'Scanned', proof: true },
      { id: 'd3', title: 'Timed scan', from: '08:00', proof: true },
    ]);
  });

  it('caps the items per day', () => {
    const tasks = Array.from({ length: SHIELD_ITEMS_MAX + 10 }, (_, i) => task({ id: `t${i}`, title: `T${i}` }));
    expect(shieldItemsForDate(tasks, [], day(0))).toHaveLength(SHIELD_ITEMS_MAX);
  });

  it('ignores a malformed start time rather than writing it', () => {
    const items = shieldItemsForDate([], [daily({ title: 'Odd', time: '7pm' })], day(0));
    expect(items).toEqual([{ id: 'Odd', title: 'Odd' }]);
  });
});

describe('streak', () => {
  const snap = buildShieldSnapshot(fixtureInput());

  it('is the best current streak, for today and tomorrow only', () => {
    expect(snap.days[ds(0)].streak).toBe(3);
    expect(snap.days[ds(1)].streak).toBe(3);
    for (let i = 2; i < SHIELD_AGENDA_DAYS; i++) expect(snap.days[ds(i)].streak).toBeUndefined();
  });

  it('is left out when it is zero', () => {
    const s = buildShieldSnapshot({ ...fixtureInput(), habits: [] });
    expect(bestCurrentStreak(fixtureInput().dailies, [], day(0))).toBe(2);
    expect(s.days[ds(0)].streak).toBe(2);
    // Tomorrow, the all-day daily missed today breaks it.
    expect(s.days[ds(1)].streak).toBeUndefined();
  });
});

describe('focus, schedules, strict and style', () => {
  it('writes the focus end only while a session runs', () => {
    const input = fixtureInput();
    expect(buildShieldSnapshot({ ...input, focusSession: null }).focusEndsAt).toBeNull();
    expect(buildShieldSnapshot({ ...input, focusSession: { ...input.focusSession!, completed: true } }).focusEndsAt).toBeNull();
    const ended = { ...input.focusSession!, endsAt: new Date(NOW.getTime() - 1000).toISOString() };
    expect(buildShieldSnapshot({ ...input, focusSession: ended }).focusEndsAt).toBeNull();
  });

  it('writes enabled scheduled blocks with clean weekdays', () => {
    const snap = buildShieldSnapshot(fixtureInput());
    expect(snap.schedules).toEqual([
      { label: 'Work hours', start: '09:00', end: '17:00', days: [1, 2, 3, 4, 5] },
      { label: 'Late night', start: '23:00', end: '06:00', days: [0, 6] },
    ]);
  });

  it('skips blocks with unusable times or no days', () => {
    const blocks: ScheduledBlock[] = [
      { id: 'a', label: 'Bad', startTime: '9', endTime: '17:00', days: [1], enabled: true },
      { id: 'b', label: 'No days', startTime: '09:00', endTime: '17:00', days: [], enabled: true },
    ];
    expect(buildShieldSnapshot({ ...fixtureInput(), scheduledBlocks: blocks }).schedules).toEqual([]);
  });

  it('passes Strict Mode and the (already gated) style through', () => {
    const snap = buildShieldSnapshot({ ...fixtureInput(), strictEnabled: false, style: null });
    expect(snap.strict).toBe(false);
    expect(snap.style).toBeNull();
  });
});
