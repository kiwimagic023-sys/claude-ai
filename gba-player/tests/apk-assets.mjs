// Serve os assets do APK como o MainActivity faz: node tests/apk-assets.mjs <pasta-assets>
import { createRequire } from 'node:module';
import { readFileSync, existsSync } from 'node:fs';
const { chromium, devices } = createRequire(import.meta.url)('playwright');
const dir = process.argv[2];
const browser = await chromium.launch();
const page = await (await browser.newContext({ ...devices['Galaxy S9+'] })).newPage();
const errors = [];
page.on('pageerror', (e) => errors.push(e.message));
await page.route('https://appassets.local/**', (route) => {
  const path = dir + new URL(route.request().url()).pathname;
  if (!existsSync(path)) return route.fulfill({ status: 404 });
  const type = { html: 'text/html', js: 'text/javascript', css: 'text/css' }[path.split('.').pop()] || 'application/octet-stream';
  route.fulfill({ body: readFileSync(path), contentType: type });
});
await page.goto('https://appassets.local/index.html');
await page.locator('#startBtn').tap({ timeout: 15000 });
await page.waitForTimeout(3000);
console.log(await page.evaluate(() => ({ frames: __gba.frames, underruns: __gba.underruns, idb: !!indexedDB })));
const u1 = await page.evaluate(() => __gba.underruns);
await page.waitForTimeout(3000);
console.log('falhas de áudio em 3 s de jogo:', (await page.evaluate(() => __gba.underruns)) - u1);
await page.evaluate(() => appPause());
await page.waitForTimeout(1500);
console.log('guardado:', await page.evaluate(() => new Promise((res) => {
  const r = indexedDB.open('gba-de-bolso');
  r.onsuccess = () => { const q = r.result.transaction('kv').objectStore('kv').getAllKeys(); q.onsuccess = () => res(q.result); };
})));
await page.reload();
await page.locator('#startBtn').waitFor({ state: 'visible' });
console.log('ao reabrir:', await page.locator('#startBtn').textContent());
console.log('erros:', errors);
await browser.close();
