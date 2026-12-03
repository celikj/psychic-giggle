import type { CapacitorConfig } from '@capacitor/cli';
import { APP_DISPLAY_NAME } from './src/lib/appName';

const config: CapacitorConfig = {
  appId: 'com.celikj.tasklock',
  appName: APP_DISPLAY_NAME,
  webDir: 'dist',
  ios: {
    contentInset: 'always',
  },
  backgroundColor: '#0a0a0f',
};

export default config;
