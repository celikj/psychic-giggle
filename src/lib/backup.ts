import { msg } from './i18n';
import { Store } from './store';
import type { Task, Habit, Daily } from '../types';
import { APP_DISPLAY_NAME } from './appName';

// The browser build's backup (roadmap P3-06): a download, a picked file, and
// no automatic backup. On a device the backup is native's (`BackupArchive`,
// `AutoBackup` and `FirstRunBackupCheck` in ios/App/TaskLockKit, the share
// sheet and the document picker in `SettingsBackup`, in the App target), over
// the same file and the same keys; the Filesystem and Share plugins are gone.

export interface BackupData {
  version: 1;
  exportedAt: string;
  tasks: Task[];
  habits: Habit[];
  dailies: Daily[];
}

const KEYS = { tasks: 'tl_tasks', habits: 'tl_habits', dailies: 'tl_dailies' } as const;

async function readArray<T>(key: string): Promise<T[]> {
  const { value } = await Store.get({ key });
  if (!value) return [];
  try {
    const parsed = JSON.parse(value);
    return Array.isArray(parsed) ? parsed : [];
  } catch {
    return [];
  }
}

export async function buildBackup(): Promise<BackupData> {
  const [tasks, habits, dailies] = await Promise.all([
    readArray<Task>(KEYS.tasks),
    readArray<Habit>(KEYS.habits),
    readArray<Daily>(KEYS.dailies),
  ]);
  return { version: 1, exportedAt: new Date().toISOString(), tasks, habits, dailies };
}

export function isBackupData(data: unknown): data is BackupData {
  if (!data || typeof data !== 'object') return false;
  const d = data as Record<string, unknown>;
  return Array.isArray(d.tasks) && Array.isArray(d.habits) && Array.isArray(d.dailies);
}

/** Writes a backup straight to the store (`Store`). Callers must reload the app afterward — the running useStore state won't pick this up on its own. */
export async function restoreBackup(data: unknown): Promise<void> {
  if (!isBackupData(data)) {
    throw new Error(msg('that.file.doesn.t.look.like.a', { appName: APP_DISPLAY_NAME }));
  }
  await Promise.all([
    Store.set({ key: KEYS.tasks, value: JSON.stringify(data.tasks) }),
    Store.set({ key: KEYS.habits, value: JSON.stringify(data.habits) }),
    Store.set({ key: KEYS.dailies, value: JSON.stringify(data.dailies) }),
  ]);
}

function backupFilename(data: BackupData): string {
  return `tasklock-backup-${data.exportedAt.slice(0, 10)}.json`;
}

/** The browser build: a normal download. On a device the share sheet is native's (P3-06, `SettingsBackup.share`). */
export async function shareBackup(): Promise<void> {
  const data = await buildBackup();
  const json = JSON.stringify(data, null, 2);
  const filename = backupFilename(data);

  const blob = new Blob([json], { type: 'application/json' });
  const url = URL.createObjectURL(blob);
  const a = document.createElement('a');
  a.href = url;
  a.download = filename;
  document.body.appendChild(a);
  a.click();
  a.remove();
  URL.revokeObjectURL(url);
}

/** Opens the system file picker, reads the chosen JSON file, and restores it to the store. Resolves once written — the caller should reload the app. */
export function pickAndRestoreBackup(): Promise<void> {
  return new Promise((resolve, reject) => {
    const input = document.createElement('input');
    input.type = 'file';
    input.accept = 'application/json,.json';
    input.onchange = async () => {
      const file = input.files?.[0];
      if (!file) { reject(new Error(msg('no.file.selected'))); return; }
      try {
        const text = await file.text();
        await restoreBackup(JSON.parse(text));
        resolve();
      } catch (e) {
        reject(e instanceof Error ? e : new Error(msg('could.not.read.that.file')));
      }
    };
    input.click();
  });
}

/**
 * The automatic backup in the app's Documents directory is native's from P3-06
 * (`AutoBackup` over `LocalBackupFiles`); a browser has no Documents directory,
 * so this is never a written backup, and `tl_last_backup` is never stored from
 * the web layer.
 */
export async function autoBackupToDocuments(_data: BackupData): Promise<boolean> {
  return false;
}

/** The first run's check is native's from P3-06 (`FirstRunBackupCheck`): a browser has no backup file to find. */
export async function checkForExistingBackup(): Promise<BackupData | null> {
  return null;
}
