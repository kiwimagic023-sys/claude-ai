// Monta dist/web (PWA, sem ROM). Com ROM=caminho também gera dist/pessoal/jogo.html (arquivo único).
import { readFileSync, writeFileSync, mkdirSync, copyFileSync, existsSync } from 'node:fs';
import { createHash } from 'node:crypto';
const root = new URL('..', import.meta.url).pathname;
const read = (p) => readFileSync(root + p, 'utf8');
const web = root + 'dist/web/';
mkdirSync(web, { recursive: true });
if (!existsSync(root + 'build/core/core.js')) throw new Error('rode scripts/build-core.sh antes');

const html = read('web/index.html');
const app = read('web/app.js'), css = read('web/style.css'), core = read('build/core/core.js');
writeFileSync(web + 'index.html', html
  .replace('<!--HEAD-->', '<link rel="manifest" href="manifest.webmanifest">\n<link rel="apple-touch-icon" href="icon-192.png">')
  .replace('<!--SCRIPTS-->', '<script src="core.js"></script>\n<script src="app.js"></script>'));
writeFileSync(web + 'app.js', app);
writeFileSync(web + 'style.css', css);
writeFileSync(web + 'core.js', core);
const version = createHash('sha1').update(html + app + css + core).digest('hex').slice(0, 8);
writeFileSync(web + 'sw.js', read('web/sw.js').replace('__VERSION__', version));
copyFileSync(root + 'web/manifest.webmanifest', web + 'manifest.webmanifest');
for (const s of [192, 512]) copyFileSync(`${root}build/icons/icon-${s}.png`, `${web}icon-${s}.png`);

if (process.env.ROM) {
  const rom = readFileSync(process.env.ROM).toString('base64');
  mkdirSync(root + 'dist/pessoal', { recursive: true });
  const inline = (js) => `<script>${js.replaceAll('</script', '<\\/script')}</script>`;
  writeFileSync(root + 'dist/pessoal/jogo.html', html
    .replace('<!--HEAD-->', '')
    .replace('<link rel="stylesheet" href="style.css">', () => `<style>${css}</style>`)
    .replace('<!--SCRIPTS-->', () => [inline(`window.NO_SW=true;window.EMBEDDED_ROM="${rom}";`), inline(core), inline(app)].join('\n')));
}
console.log('ok', version);
