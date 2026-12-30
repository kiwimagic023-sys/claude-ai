// Versão web sem ROM: escolha do arquivo, reabertura offline e layout. ROM=caminho node tests/web.mjs <saida>
import { createRequire } from 'node:module';
import http from 'node:http';
import { readFileSync, existsSync } from 'node:fs';
const { chromium, devices } = createRequire(import.meta.url)('playwright');
const root = new URL('../dist/web', import.meta.url).pathname;
const server = http.createServer((q, r) => {
  let p = new URL(q.url, 'http://x').pathname;
  if (p === '/') p = '/index.html';
  if (!existsSync(root + p)) { r.statusCode = 404; return r.end(); }
  r.setHeader('content-type', { html: 'text/html', js: 'text/javascript', css: 'text/css', png: 'image/png' }[p.split('.').pop()] || 'application/octet-stream');
  r.end(readFileSync(root + p));
}).listen(8899);
const browser = await chromium.launch();
const context = await browser.newContext({ ...devices['iPhone 13'] });
const page = await context.newPage();
const errors = [];
page.on('pageerror', (e) => errors.push(e.message));
await page.goto('http://localhost:8899/');
await page.locator('#setup').waitFor({ state: 'visible' });
await page.locator('#romFile').setInputFiles({ name: 'errado.gba', mimeType: 'application/octet-stream', buffer: Buffer.alloc(5000) });
await page.waitForTimeout(300);
console.log('arquivo inválido:', await page.locator('#setupError').textContent());
await page.locator('#romFile').setInputFiles(process.env.ROM);
await page.locator('#startBtn').waitFor({ state: 'visible' });
await page.evaluate(() => navigator.serviceWorker.ready);
await context.setOffline(true);
server.close();
await page.reload();
await page.locator('#startBtn').tap();
await page.waitForTimeout(3000);
console.log('offline, quadros:', await page.evaluate(() => __gba.frames));
for (const [name, vp] of [['deitado-largo', { width: 844, height: 390 }], ['deitado-16x9', { width: 667, height: 375 }], ['em-pe-pequeno', { width: 360, height: 640 }]]) {
  await page.setViewportSize(vp);
  await page.waitForTimeout(400);
  await page.screenshot({ path: `${process.argv[2]}/${name}.png`, scale: 'css' });
  // nenhum controle fora da tela nem sobre outro
  console.log(name, await page.evaluate(() => {
    const els = [...document.querySelectorAll('.btn,#dpad,#bMenu,#bFast')].map((e) => [e.id, e.getBoundingClientRect()]);
    const bad = els.filter(([, r]) => r.left < 0 || r.top < 0 || r.right > innerWidth || r.bottom > innerHeight).map(([i]) => i + ' fora');
    els.forEach(([a, r], i) => els.slice(i + 1).forEach(([b, s]) => {
      if (r.left < s.right && s.left < r.right && r.top < s.bottom && s.top < r.bottom) bad.push(a + '×' + b);
    }));
    return bad.join(', ') || 'ok';
  }));
}
console.log('erros:', errors);
await browser.close();
