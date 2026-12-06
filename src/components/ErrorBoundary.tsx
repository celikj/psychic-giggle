import { msg } from '../lib/i18n';
import { Component, type ReactNode } from 'react';
import { Store } from '../lib/store';
import { telemetry } from '../lib/telemetry';
import { APP_DISPLAY_NAME } from '../lib/appName';
import { markPageBroken, reloadApp } from '../lib/pageSession';
import { Capacitor } from '@capacitor/core';
import { Shell } from '../native/shell';

interface Props { children: ReactNode }
interface State { hasError: boolean }

/**
 * Removes every `tl_` key — where all app data actually lives (UserDefaults
 * on iOS) — and nothing else. On iOS the native PersistedStore does it in one step
 * (P2-02b); on the web, Preferences key by key. The old reset cleared
 * `localStorage`, which TaskLock never writes to, so "Clear data" silently
 * did nothing and a user stuck on corrupted data stayed stuck.
 */
export async function clearAppData(): Promise<void> {
  await Store.clear();
}

export default class ErrorBoundary extends Component<Props, State> {
  state: State = { hasError: false };

  static getDerivedStateFromError(): State {
    return { hasError: true };
  }

  componentDidCatch(error: unknown) {
    console.error(`${APP_DISPLAY_NAME} crashed:`, error);
    // The screen that failed must not come back on the next web view reload
    // (P1-13), so this page is marked before anything else can go wrong.
    markPageBroken();
    telemetry.trackError('boundary', error);
    // A native tab covers the web view on a device (P3-01b, P3-02): the shell is told to bring it in
    // front, so this screen and its Clear data are reachable from every tab (review 6211264528).
    // The next page starts with its own first value.
    if (Capacitor.getPlatform() === 'ios') void Shell.setWebFront({ front: true }).catch(() => undefined);
  }

  handleReset = async () => {
    if (!window.confirm(msg('clear.all.data.and.reload.your.tasks', { appName: APP_DISPLAY_NAME }))) return;
    try {
      await clearAppData();
    } catch { /* reload anyway */ }
    await reloadApp('error_reset');
  };

  render() {
    if (!this.state.hasError) return this.props.children;
    return (
      <div className="min-h-screen max-w-md mx-auto flex flex-col items-center justify-center px-8 text-center" style={{ background: '#0a0a0f' }}>
        <div className="text-5xl mb-4" aria-hidden="true">😵</div>
        <h1 className="text-xl font-bold text-white mb-2">{msg('something.went.wrong')}</h1>
        <p className="text-white/40 text-sm leading-relaxed mb-8">{msg('hit.an.unexpected.error.reloading.usually.fixes', { appName: APP_DISPLAY_NAME })}</p>
        <button
          onClick={() => { void reloadApp('error_reload'); }}
          className="w-full py-4 rounded-2xl bg-[#FF6B35] text-white font-semibold text-sm active:scale-95 transition-transform"
        >{msg('reload.app')}</button>
        <button
          onClick={this.handleReset}
          className="mt-3 py-3 px-4 text-xs text-white/40 hover:text-white/60"
        >{msg('still.broken.clear.data.reload')}</button>
      </div>
    );
  }
}
