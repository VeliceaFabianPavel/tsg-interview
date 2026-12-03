import { defineConfig, devices } from '@playwright/test';
import { fileURLToPath } from 'node:url';

/**
 * End-to-end tests: the real web build, served by the real account server,
 * in Chromium. Only the Hacker News API is replaced, by fixed synthetic
 * data (fixtures/hn.ts), so runs are repeatable and work offline.
 *
 *   make e2e            # builds the web app, then runs everything
 *   npx playwright test # when app/build/web is already built
 */
const port = 8799;
const here = fileURLToPath(new URL('.', import.meta.url));
const database = `${here}.tmp/e2e.db`;

export default defineConfig({
  testDir: './tests',
  outputDir: './test-results',
  // Every test registers its own account, so tests run side by side.
  fullyParallel: true,
  workers: process.env.CI ? 2 : 4,
  retries: process.env.CI ? 1 : 0,
  forbidOnly: !!process.env.CI,
  timeout: 60_000,
  expect: { timeout: 10_000 },
  reporter: process.env.CI ? [['github'], ['html', { open: 'never' }]] : [['list'], ['html', { open: 'never' }]],
  globalSetup: './support/global-setup.ts',

  use: {
    baseURL: `http://localhost:${port}`,
    timezoneId: 'Europe/Bucharest',
    locale: 'en-GB',
    trace: 'off',
    screenshot: 'only-on-failure',
  },

  projects: [
    {
      name: 'desktop',
      testIgnore: /docs\.spec\.ts/,
      use: { ...devices['Desktop Chrome'], viewport: { width: 1280, height: 860 } },
    },
    {
      name: 'phone',
      testMatch: /(front-page|favourites|layout)\.spec\.ts/,
      use: { ...devices['Pixel 7'] },
    },
    {
      // Not tests as such: the screenshots of the user manual and README.
      name: 'docs',
      testMatch: /docs\.spec\.ts/,
      fullyParallel: false,
      use: { ...devices['Desktop Chrome'], viewport: { width: 1280, height: 820 }, deviceScaleFactor: 2 },
    },
  ],

  webServer: {
    // A fresh database each run; generous rate limits, since every test
    // registers an account from the same address.
    command: `rm -f "${database}" "${database}-wal" "${database}-shm" && dart run bin/server.dart`,
    cwd: '../server',
    url: `http://localhost:${port}/api/v1/health`,
    reuseExistingServer: false,
    timeout: 180_000,
    stdout: 'ignore',
    stderr: 'pipe',
    env: {
      DISPATCH_PORT: String(port),
      DISPATCH_DB: database,
      DISPATCH_ORIGINS: `http://localhost:${port}`,
      DISPATCH_WEB_ROOT: `${here}../app/build/web`,
      DISPATCH_SIGN_IN_PER_MINUTE: '1000',
      DISPATCH_REGISTRATIONS_PER_HOUR: '1000',
    },
  },
});
