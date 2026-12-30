// Ícone original (um direcional e dois botões), renderizado com o Chromium do Playwright.
import { createRequire } from 'node:module';
import { mkdirSync } from 'node:fs';
const { chromium } = createRequire(import.meta.url)('playwright');
const out = new URL('../build/icons/', import.meta.url).pathname;
mkdirSync(out, { recursive: true });
const svg = (s) => `<svg xmlns="http://www.w3.org/2000/svg" width="${s}" height="${s}" viewBox="0 0 100 100"><rect width="100" height="100" fill="#1b2030"/>
<path d="M27 36h10v10h10v10H37v10H27V56H17V46h10z" fill="#e8ebf4"/><circle cx="74" cy="44" r="9" fill="#d85c80"/><circle cx="60" cy="60" r="9" fill="#8d79e0"/></svg>`;
const browser = await chromium.launch();
const page = await browser.newPage();
for (const s of [192, 512]) {
  await page.setViewportSize({ width: s, height: s });
  await page.setContent(`<style>body{margin:0}</style>${svg(s)}`);
  await page.screenshot({ path: `${out}icon-${s}.png` });
}
await browser.close();
