import { vi } from 'vitest';

// Some tests import catalog-backed labels before their test bodies run.
vi.stubGlobal('navigator', { language: 'en-US', languages: ['en-US'] });
