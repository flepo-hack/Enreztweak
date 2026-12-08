// Headless WebUI test. Uses the system Chromium and a stubbed root bridge.
import { chromium } from 'playwright-core';
import path from 'node:path';
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '..');
const shots = path.join(root, 'screenshots');
fs.mkdirSync(shots, { recursive: true });

const status = {
  ok: true,
  version: '1.3.7',
  soc: 'SM8550',
  soc_family: 'qcom',
  gpu: 'adreno',
  rom: 'OxygenOS 14',
  root: 'Magisk',
  sdk: 34,
  temp: 39,
  battery: 82,
  ram_kb: 8388608,
  free_kb: 3221225,
  profile: 'smart',
  effective: 'normal',
  cap: 85,
  enabled: true,
  daemon_running: true,
  gpu_mode: 'auto',
  thermal_guard: true,
  auto_switch: true,
  vulkan: false,
  font: 'none',
  emoji: 'none',
  island: 'yes',
  display: 'oled',
  device_profile: 'oneplus-nord-ce3-lite',
  panel: 'IPS LCD 120Hz',
  debloat: 'catalog=130 installed=4 disabled=2',
  demand: true,
  thermal_relax: false,
  ram_profile: 'auto',
  battery_profile: 'auto',
  update_auto: true,
  update_install_auto: false,
  clusters: [
    { name: 'cluster1', cpus: '0,1,2,3', governor: 'schedutil', min: 300000, max: 1800000, cur: 1300000 },
    { name: 'cluster2', cpus: '4,5,6,7', governor: 'schedutil', min: 500000, max: 2800000, cur: 2000000 },
  ],
};

const packages = [
  { package: 'com.android.printspooler', risk: 'safe', category: 'printing', note: 'Print spooler' },
  { package: 'com.oplus.obrain', risk: 'safe', category: 'telemetry', note: 'Oplus telemetry/AI data' },
  { package: 'com.google.android.apps.photos', risk: 'caution', category: 'media', note: 'Google Photos; gallery backup' },
  { package: 'com.oneplus.gallery', risk: 'caution', category: 'media', note: 'OnePlus Gallery' },
];

function stub({ status, packages }) {
  const responses = {
    status,
    update: { ok: true, message: 'Update available: 9.9.9' },
    optimize: { ok: true, message: 'Recommended tuning applied: Smart profile, auto switch, auto GPU and auto display.' },
    report: { ok: true, report: 'EnreZ Tweaks 1.3.7 — compatibility report\nDevice: SM8550\nVerdict: READY' },
    log: { ok: true, message: '2026-12-07 [INFO] daemon started\n2026-12-07 [INFO] cpu: profile=smart state=normal cap=85%' },
    'debloat-list': { ok: true, packages },
    'debloat-apply': { ok: true, message: 'Disabled 2 package(s).' },
    'debloat-apply-pkgs': { ok: true, message: 'Disabled 1 package(s).' },
    'debloat-restore': { ok: true, message: 'Enabled 2 package(s).' },
    'debloat-bgstop': { ok: true, message: 'Stopped background bloat: 4 package(s).' },
    'ram-status': { ok: true, message: 'MemTotal=8.0 GB MemAvailable=3.1 GB\nswappiness=60' },
    'ram-free': { ok: true, message: 'Freed about 412 MB' },
    'ram-trim': { ok: true, message: 'trim requested' },
    profile: { ok: true, message: 'Profile set to smart (85% normal cap). Daemon is running.' },
    custom: { ok: true, message: 'Profile set to custom.' },
    font: { ok: true, message: 'Applied inter to 2 font file(s). Reboot to see it.' },
    emoji: { ok: true, message: 'Applied twemoji emoji to 1 file(s). Reboot to see it.' },
    island: { ok: true, message: 'Built-in island installed and started.' },
    'island-open': { ok: true, message: 'opened' },
    'island-stop': { ok: true, message: 'EnreZ Island service stop requested' },
    'island-uninstall': { ok: true, message: 'EnreZ Island removed.' },
    display: { ok: true, message: 'OLED-like mode on: dark UI, warm night light, reduced white point, 0.5x animations, 120 Hz peak / 60 Hz minimum.' },
    'device-check': { ok: true, message: 'EnreZ device check: OnePlus Nord CE 3 Lite 5G\nPASS root\nPASS profile=oneplus-nord-ce3-lite\nsummary: 0 failure(s), 0 warning(s)' },
    'iris-status': { ok: true, message: 'provider=custom\nmodel=mock\napi_key=set' },
    'iris-ask': { ok: true, message: 'Hello from Iris. This is a test answer.' },
    panic: { ok: true, message: 'Panic restore done.' },
    restore: { ok: true, message: 'Restored stock values and stopped the daemon.' },
    vulkan: { ok: true, message: 'Vulkan HWUI enabled. Reboot to apply.' },
    thermal: { ok: true, message: 'thermal guard on' },
    autoswitch: { ok: true, message: 'auto switch on' },
    'gpu-mode': { ok: true, message: 'gpu mode auto' },
    demand: { ok: true, message: 'Demand detection on.' },
    'ram-profile': { ok: true, message: 'RAM profile set to battery.' },
    'battery-profile': { ok: true, message: 'Battery profile set to aggressive.' },
    'thermal-relax': { ok: true, message: 'Thermal relax on: backoff 85 C, emergency 92 C. Vendor trips untouched.' },
  };
  window.ksu = {
    exec: async (cmd) => {
      const m = String(cmd).match(/api\s+'([^']*)'/);
      const c = m ? m[1] : 'status';
      const r = responses[c] || { ok: true, message: 'ok' };
      return 'shell: ok\n' + JSON.stringify(r, null, 2);
    },
  };
  window.__testErrors = [];
  window.addEventListener('error', (e) => window.__testErrors.push(String(e.message)));
}

const errors = [];
const candidates = [
  process.env.CHROMIUM_PATH,
  '/usr/bin/chromium',
  '/usr/bin/chromium-browser',
  '/usr/bin/google-chrome',
  '/usr/bin/google-chrome-stable',
].filter(Boolean);
const executablePath = candidates.find((p) => fs.existsSync(p));
if (!executablePath) {
  console.error('Chromium not found. Set CHROMIUM_PATH or install chromium.');
  process.exit(2);
}

const browser = await chromium.launch({
  executablePath,
  args: ['--no-sandbox', '--disable-dev-shm-usage', '--allow-file-access-from-files'],
});
const context = await browser.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2 });
const page = await context.newPage();
page.on('console', (m) => { if (m.type() === 'error') errors.push(m.text()); });
page.on('pageerror', (e) => errors.push(String(e)));
await page.addInitScript(stub, { status, packages });

const url = 'file://' + path.join(root, 'module', 'webroot', 'index.html');
await page.goto(url, { waitUntil: 'load' });
await page.waitForFunction(() => document.querySelector('#stat-cap')?.textContent !== '—', null, { timeout: 5000 });

const checks = [];
function check(name, cond) {
  checks.push({ name, ok: !!cond });
  console.log((cond ? 'ok   ' : 'FAIL ') + name);
}

check('device line', (await page.textContent('#device')).includes('SM8550'));
check('cpu cap rendered', (await page.textContent('#stat-cap')) === '85%');
check('five profiles', (await page.locator('.profile').count()) === 5);
check('smart active', await page.locator('.profile[data-profile="smart"]').evaluate((el) => el.classList.contains('active')));
check('cluster rows', (await page.locator('.cluster').count()) === 2);

await page.screenshot({ path: path.join(shots, 'webui-home.png') });
await page.screenshot({ path: path.join(shots, 'webui-home-full.png'), fullPage: true });

check('optimize button', (await page.locator('[data-action="optimize"]').count()) === 1);
await page.locator('[data-action="optimize"]').click();
await page.waitForTimeout(300);
check('optimize toast', (await page.textContent('#toast')).includes('Recommended'));
check('last action recorded', (await page.textContent('#last-action')).includes('Optimize now'));

await page.locator('.profile[data-profile="performance"]').click();
await page.waitForTimeout(300);
check('profile click toast', (await page.textContent('#toast')).includes('Full power'));

await page.locator('.tab[data-tab="tune"]').click();
await page.waitForTimeout(200);
check('screen state', (await page.textContent('#display-state')) === 'oled');
await page.locator('[data-action="oled-on"]').click();
await page.waitForTimeout(300);
check('screen toast', (await page.textContent('#toast')).includes('OLED-like'));
check('auto button', (await page.locator('[data-action="auto-on"]').count()) === 1);
await page.selectOption('#color-mode', 'vivid');
await page.waitForTimeout(300);
check('colour select', (await page.textContent('#toast')).length > 0);
await page.selectOption('#night-mode', 'on');
await page.waitForTimeout(300);
await page.fill('#brightness-pct', '50');
await page.locator('[data-action="brightness-apply"]').click();
await page.waitForTimeout(300);
check('brightness action', (await page.textContent('#toast')).length > 0);

await page.locator('.tab[data-tab="debloat"]').click();
await page.waitForFunction(() => document.querySelectorAll('#deb-list .deb-row').length > 0, null, { timeout: 5000 });
check('debloat rows', (await page.locator('#deb-list .deb-row').count()) === 4);
check('debloat badge', (await page.textContent('#deb-list')).includes('safe'));

await page.locator('#deb-list input[type=checkbox]').first().check();
await page.locator('[data-action="deb-selected"]').click();
await page.waitForSelector('#modal:not([hidden])');
await page.locator('#modal-ok').click();
await page.waitForTimeout(300);
check('confirm modal closes', await page.locator('#modal').evaluate((el) => el.hidden));

await page.screenshot({ path: path.join(shots, 'webui-debloat.png') });

await page.locator('.tab[data-tab="look"]').click();
await page.waitForTimeout(200);
check('font card visible', (await page.textContent('#font-state')) === 'none');
await page.screenshot({ path: path.join(shots, 'webui-look.png') });

await page.locator('.tab[data-tab="home"]').click();
await page.waitForTimeout(200);
await page.locator('.action[data-action="report"]').click();
await page.waitForTimeout(300);
check('update check button', (await page.locator('[data-action="update-check"]').count()) === 1);
await page.locator('[data-action="update-check"]').click();
await page.waitForTimeout(300);
check('update toast', (await page.textContent('#toast')).includes('Update available'));

await page.locator('.tab[data-tab="iris"]').click();
await page.fill('#iris-q', 'What is new?');
await page.locator('[data-action="iris-ask"]').click();
await page.waitForFunction(() => document.querySelector('#iris-a')?.textContent.includes('Hello from Iris'), null, { timeout: 5000 });
check('iris answer', (await page.textContent('#iris-a')).includes('Hello from Iris'));

await page.locator('.tab[data-tab="advanced"]').click();
await page.waitForTimeout(200);
check('advanced tab', !(await page.locator('[data-view="advanced"]').evaluate((el) => el.hidden)));
check('demand switch on', await page.locator('#sw-demand').isChecked());
await page.selectOption('#ram-profile', 'battery');
await page.waitForTimeout(300);
check('ram profile toast', (await page.textContent('#toast')).includes('RAM profile'));
await page.fill('#gpu-custom', '80');
await page.locator('[data-action="gpu-custom"]').click();
await page.waitForTimeout(300);
check('gpu custom toast', (await page.textContent('#toast')).includes('GPU cap'));
await page.screenshot({ path: path.join(shots, 'webui-advanced.png'), fullPage: true });

const pageErrors = await page.evaluate(() => window.__testErrors || []);
check('no page errors', pageErrors.length === 0 && errors.length === 0);

await browser.close();

const failed = checks.filter((c) => !c.ok);
console.log(`\n${checks.length - failed.length} passed, ${failed.length} failed`);
if (failed.length) {
  console.error('failed:', failed.map((f) => f.name).join(', '));
  process.exit(1);
}
