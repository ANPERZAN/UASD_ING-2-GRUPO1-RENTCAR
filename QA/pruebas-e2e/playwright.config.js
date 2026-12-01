// @ts-check
const fs = require('fs');
const path = require('path');
const { defineConfig, devices } = require('@playwright/test');

// Carga simple de .env (sin dependencias).
const envFile = path.join(__dirname, '.env');
if (fs.existsSync(envFile)) {
  for (const linea of fs.readFileSync(envFile, 'utf8').split(/\r?\n/)) {
    const m = linea.match(/^\s*([A-Z0-9_]+)\s*=\s*(.*)\s*$/);
    if (m && !process.env[m[1]]) process.env[m[1]] = m[2].replace(/^["']|["']$/g, '');
  }
}

// Desfase de fechas fijo para toda la corrida (lo heredan los workers).
if (!process.env.DESFASE_DIAS) process.env.DESFASE_DIAS = String(30 + Math.floor(Math.random() * 40));

module.exports = defineConfig({
  testDir: './tests',
  workers: 1,              // la base es compartida: un caso a la vez
  timeout: 60_000,
  expect: { timeout: 15_000 },
  reporter: [['html', { open: 'never', outputFolder: 'reporte' }], ['list']],
  use: {
    baseURL: process.env.BASE_URL || 'https://autogofrontend.z9.web.core.windows.net',
    locale: 'es-DO',
    timezoneId: 'America/Santo_Domingo',
    screenshot: 'on',
    video: 'on',
    trace: 'retain-on-failure',
  },
  projects: [
    { name: 'chromium', use: { ...devices['Desktop Chrome'] } },
    { name: 'movil', use: { ...devices['Pixel 7'] } },
  ],
});
