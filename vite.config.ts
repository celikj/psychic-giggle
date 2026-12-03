import { defineConfig, type Plugin } from 'vite'
import react from '@vitejs/plugin-react'
import { APP_DISPLAY_NAME } from './src/lib/appName'

const APP_NAME_PLACEHOLDER = /%APP_DISPLAY_NAME%/g

/**
 * index.html writes the app's name as %APP_DISPLAY_NAME% so it, too, reads
 * from the single source in src/lib/appName.ts (roadmap P1-07). Runs before
 * Vite's own %ENV_VAR% substitution, which would otherwise leave it as is.
 */
function appDisplayName(): Plugin {
  const escaped = APP_DISPLAY_NAME
    .replace(/&/g, '&amp;')
    .replace(/"/g, '&quot;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;')
  return {
    name: 'app-display-name',
    transformIndexHtml: {
      order: 'pre',
      handler: (html) => html.replace(APP_NAME_PLACEHOLDER, escaped),
    },
  }
}

export default defineConfig({
  base: './',
  plugins: [react(), appDisplayName()],
  build: {
    outDir: 'dist',
  },
})
