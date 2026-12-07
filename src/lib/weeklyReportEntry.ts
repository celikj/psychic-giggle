import { Capacitor } from '@capacitor/core';
import { Shell, type WeeklyReportPayload, type WeeklyReportResolution } from '../native/shell';

/**
 * The web layer's one way to the native weekly report (roadmap P2-06b, plan
 * item 5): the Settings "This Week" card. On a device the card is a button
 * that asks the shell for the cover, opened as by the user (`trigger: user`,
 * which makes its paywall's, and leaves no flag behind); in the browser
 * build there is no such screen and nothing changes. The day-7 report is the
 * app's own (`WeeklyReportPresenter` in ios/App/App/ShellPlugin.swift) and
 * never goes through here.
 */

/** How the entry reaches the shell. A test hands in a stand-in. */
export interface WeeklyReportBridge {
  isNative: () => boolean;
  present: (payload: WeeklyReportPayload) => Promise<WeeklyReportResolution>;
}

const defaultBridge: WeeklyReportBridge = {
  isNative: () => Capacitor.isNativePlatform(),
  present: payload => Shell.present({ screen: 'weeklyReport', payload }),
};

/** Whether the Settings card has a way to the report: on a device only. In the browser build the card stays what it was. */
export function canOpenWeeklyReport(isNativeIOS: boolean): boolean {
  return isNativeIOS;
}

/**
 * Opens the report from Settings. Resolves with how the cover ended:
 * `dismissed` when it closed, `failed` when none appeared (another cover was
 * up, or there is no shell to ask). A bridge that throws is a cover that
 * never appeared. Nothing is persisted and no event is sent here: the cover
 * sends `weekly_report_viewed` with `trigger: user` as it appears.
 */
export async function openWeeklyReport(bridge: WeeklyReportBridge = defaultBridge): Promise<WeeklyReportResolution> {
  if (!bridge.isNative()) return { outcome: 'failed' };
  try {
    return await bridge.present({ trigger: 'user' });
  } catch {
    return { outcome: 'failed' };
  }
}
