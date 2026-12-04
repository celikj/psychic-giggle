import { registerPlugin, Capacitor } from '@capacitor/core';
import { parseNativeLoadInfo, type NativeLoadInfo } from '../lib/webviewReload';

interface WebViewLifecyclePlugin {
  /**
   * Counts this page load and hands over (and clears) the web content process
   * termination recorded since the last call, if any. Call once per page load.
   */
  getLoadInfo(): Promise<unknown>;
}

// Native impl: WebViewLifecyclePlugin in ios/App/App/MainViewController.swift.
const WebViewLifecycle = registerPlugin<WebViewLifecyclePlugin>('WebViewLifecycle');

/** null in a browser, or with a native build that predates the plugin. */
export async function getNativeLoadInfo(): Promise<NativeLoadInfo | null> {
  if (Capacitor.getPlatform() !== 'ios') return null;
  try {
    return parseNativeLoadInfo(await WebViewLifecycle.getLoadInfo());
  } catch {
    return null;
  }
}
