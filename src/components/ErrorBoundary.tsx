import { Component, type ReactNode } from 'react';
import { Preferences } from '@capacitor/preferences';
import { telemetry } from '../lib/telemetry';
import { APP_DISPLAY_NAME } from '../lib/appName';
import { markPageBroken, reloadApp } from '../lib/pageSession';

interface Props { children: ReactNode }
interface State { hasError: boolean }

/**
 * Removes every TaskLock key from Capacitor Preferences — where all app data
 * actually lives (UserDefaults on iOS). The old reset cleared `localStorage`,
 * which TaskLock never writes to, so "Clear data" silently did nothing and a
 * user stuck on corrupted data stayed stuck.
 */
export async function clearAppData(): Promise<void> {
  const { keys } = await Preferences.keys();
  await Promise.all(keys.filter(k => k.startsWith('tl_')).map(key => Preferences.remove({ key })));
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
  }

  handleReset = async () => {
    if (!window.confirm(`Clear all ${APP_DISPLAY_NAME} data and reload? Your tasks and habits will be lost.`)) return;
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
        <h1 className="text-xl font-bold text-white mb-2">Something went wrong</h1>
        <p className="text-white/40 text-sm leading-relaxed mb-8">
          {APP_DISPLAY_NAME} hit an unexpected error. Reloading usually fixes it — your data is saved on this device.
        </p>
        <button
          onClick={() => { void reloadApp('error_reload'); }}
          className="w-full py-4 rounded-2xl bg-[#FF6B35] text-white font-semibold text-sm active:scale-95 transition-transform"
        >
          Reload App
        </button>
        <button
          onClick={this.handleReset}
          className="mt-3 py-3 px-4 text-xs text-white/40 hover:text-white/60"
        >
          Still broken? Clear data &amp; reload
        </button>
      </div>
    );
  }
}
