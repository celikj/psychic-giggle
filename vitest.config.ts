import { defineConfig } from 'vitest/config';

// Separate from vite.config.ts on purpose: unit tests here are pure-function
// tests over src/lib (no React rendering, no build-mode toggles to inherit),
// plus the Node scripts under scripts/, which are tested where they live.
export default defineConfig({
  test: {
    environment: 'node',
    setupFiles: ['src/lib/testLocale.setup.ts'],
    include: ['src/**/*.test.ts', 'scripts/**/*.test.mjs'],
  },
});
