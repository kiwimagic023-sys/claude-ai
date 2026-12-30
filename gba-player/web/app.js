'use strict';
(() => {
const $ = (id) => document.getElementById(id);
const FPS = 16777216 / 280896;            // taxa de quadros do GBA (~59,73 Hz)
const FRAME = 1000 / FPS;
const Native = window.Android || null;     // ponte do app Android (ver MainActivity)

/* ---------- configurações ---------- */
const defaults = { volume: 80, size: 100, opacity: 75, vibrate: true, integer: false, resume: true };
let cfg = { ...defaults };
try { Object.assign(cfg, JSON.parse(localStorage.getItem('cfg') || '{}')); } catch {}
const saveCfg = () => { try { localStorage.setItem('cfg', JSON.stringify(cfg)); } catch {} };

/* ---------- armazenamento ---------- */
let db = null;
const memory = new Map();
function openDB() {
  return new Promise((resolve) => {
    try {
      const rq = indexedDB.open('gba-de-bolso', 1);
      rq.onupgradeneeded = () => rq.result.createObjectStore('kv');
      rq.onsuccess = () => resolve(rq.result);
      rq.onerror = () => resolve(null);
      rq.onblocked = () => resolve(null);
    } catch { resolve(null); }
  });
}
function idb(mode, fn) {
  return new Promise((resolve, reject) => {
    const tx = db.transaction('kv', mode);
    const rq = fn(tx.objectStore('kv'));
    tx.oncomplete = () => resolve(rq.result);
    tx.onerror = tx.onabort = () => reject(tx.error);
  });
}
const get = async (k) => db ? idb('readonly', (s) => s.get(k)) : memory.get(k);
const put = async (k, v) => db ? idb('readwrite', (s) => s.put(v, k)) : void memory.set(k, v);
const del = async (k) => db ? idb('readwrite', (s) => s.delete(k)) : void memory.delete(k);

/* ---------- utilidades ---------- */
let toastTimer;
function toast(text) {
  const t = $('toast');
  t.textContent = text;
  t.classList.add('show');
  clearTimeout(toastTimer);
  toastTimer = setTimeout(() => t.classList.remove('show'), 1800);
}
const fromB64 = (s) => Uint8Array.from(atob(s), (c) => c.charCodeAt(0));
function toB64(bytes) {
  let s = '';
  for (let i = 0; i < bytes.length; i += 0x8000) s += String.fromCharCode.apply(null, bytes.subarray(i, i + 0x8000));
  return btoa(s);
}
function hash(bytes) {
  let h = 2166136261;
  for (let i = 0; i < bytes.length; i++) h = Math.imul(h ^ bytes[i], 16777619);
  return h >>> 0;
}

/* ---------- emulador ---------- */
let core, romId = '', running = false, started = false;
const ctx = $('screen').getContext('2d', { alpha: false });
const image = ctx.createImageData(240, 160);

function copyIn(bytes) {
  const p = core._malloc(bytes.length || 1);
  core.HEAPU8.set(bytes, p);
  return p;
}
function readSave() {
  const n = core._gba_save_clone();
  if (!n) return null;
  const p = core._gba_save_ptr();
  return core.HEAPU8.slice(p, p + n);
}
function draw() {
  const p = core._gba_video();
  image.data.set(core.HEAPU8.subarray(p, p + 240 * 160 * 4));
  ctx.putImageData(image, 0, 0);
}
function takeState() {
  const n = core._gba_state_size();
  const p = core._malloc(n);
  const ok = core._gba_state_save(p);
  const data = ok ? core.HEAPU8.slice(p, p + n) : null;
  core._free(p);
  return data;
}
function applyState(data) {
  if (data.length !== core._gba_state_size()) return false;
  const p = copyIn(data);
  const ok = core._gba_state_load(p);
  core._free(p);
  return !!ok;
}

/* ---------- save do cartucho ---------- */
let savedHash = 0, pendingHash = 0, saveQueue = Promise.resolve();
function checkSave(force) {
  const data = readSave();
  // Flash apagada (tudo 0xFF) não é um save
  if (!data || data.every((b) => b === 255)) return saveQueue;
  const h = hash(data);
  if (h === savedHash) return saveQueue;
  if (!force && h !== pendingHash) { pendingHash = h; return saveQueue; }  // espera o jogo terminar de gravar
  savedHash = h;
  saveQueue = saveQueue.then(async () => {
    await put('sav:' + romId, data);
    await del('auto:' + romId);             // um estado anterior ao save ficaria desatualizado
    toast('Progresso salvo no aparelho');
  }).catch(() => { savedHash = 0; toast('Não foi possível salvar! Exporte o .sav pelo menu'); });
  return saveQueue;
}
async function persist() {
  if (!started) return;
  await checkSave(true);
  if (cfg.resume) {
    const state = takeState();
    if (state) await put('auto:' + romId, state).catch(() => {});
  }
}

/* ---------- áudio ---------- */
let audio = null, gain = null, node = null, queued = 0, underruns = 0, ring = [];
const TARGET = () => audio.sampleRate * 0.06;
const WORKLET = `class P extends AudioWorkletProcessor{
constructor(){super();this.q=[];this.o=0;this.n=0;this.u=0;this.t=0;
this.port.onmessage=(e)=>{if(!e.data){this.q=[];this.o=0;this.n=0}else{this.q.push(e.data);this.n+=e.data.length/2}}}
process(i,out){const L=out[0][0],R=out[0][1]||L;for(let s=0;s<L.length;s++){const c=this.q[0];if(!c){L[s]=R[s]=0;this.u++;continue}
L[s]=c[this.o]/32768;R[s]=c[this.o+1]/32768;this.o+=2;this.n--;if(this.o>=c.length){this.q.shift();this.o=0}}
if(++this.t%4==0)this.port.postMessage([this.n,this.u]);return true}}registerProcessor('gba',P)`;

function createAudio() {
  const AC = window.AudioContext || window.webkitAudioContext;
  if (!AC) return;
  try { audio = new AC({ latencyHint: 'interactive' }); } catch { try { audio = new AC(); } catch { return; } }
  gain = audio.createGain();
  gain.gain.value = cfg.volume / 100;
  gain.connect(audio.destination);
}
async function connectAudio() {
  if (!audio) return;
  if (audio.audioWorklet) {
    try {
      const url = URL.createObjectURL(new Blob([WORKLET], { type: 'application/javascript' }));
      await audio.audioWorklet.addModule(url);
      node = new AudioWorkletNode(audio, 'gba', { numberOfInputs: 0, outputChannelCount: [2] });
      node.port.onmessage = (e) => { [queued, underruns] = e.data; };
      node.connect(gain);
      return;
    } catch { node = null; }
  }
  const sp = audio.createScriptProcessor(1024, 0, 2);
  let offset = 0;
  sp.onaudioprocess = (e) => {
    const L = e.outputBuffer.getChannelData(0), R = e.outputBuffer.getChannelData(1);
    for (let s = 0; s < L.length; s++) {
      const c = ring[0];
      if (!c) { L[s] = R[s] = 0; continue; }
      L[s] = c[offset] / 32768; R[s] = c[offset + 1] / 32768;
      offset += 2; queued--;
      if (offset >= c.length) { ring.shift(); offset = 0; }
    }
  };
  sp.connect(gain);
  node = sp;
}
function resumeAudio() {
  // no iPhone, toca mesmo com a chave de silencioso ligada
  try { if (navigator.audioSession) navigator.audioSession.type = 'playback'; } catch {}
  if (audio && audio.state !== 'running') audio.resume().catch(() => {});
}
function clearAudio() {
  queued = 0; ring = [];
  if (node && node.port) node.port.postMessage(null);
}
function pushAudio(n) {
  if (!node || audio.state !== 'running' || !n || queued > TARGET() * 3) return;
  const p = core._gba_audio() >> 1;
  if (queued <= 0) sendAudio(new Int16Array(Math.round(TARGET()) * 2));  // margem inicial contra estalos
  sendAudio(core.HEAP16.slice(p, p + n * 2));
}
function sendAudio(chunk) {
  queued += chunk.length / 2;
  if (node.port) node.port.postMessage(chunk, [chunk.buffer]); else ring.push(chunk);
}

/* ---------- controles ---------- */
const pointers = new Map();
let keys = 0, latched = 0;
const KEYBOARD = { KeyX: 0, KeyZ: 1, ShiftRight: 2, Backspace: 2, Enter: 3, ArrowRight: 4, ArrowLeft: 5, ArrowUp: 6, ArrowDown: 7, KeyS: 8, KeyA: 9 };
const kb = new Set();
const buttons = [...document.querySelectorAll('.btn')];
const dirs = { 4: '.right', 5: '.left', 6: '.up', 7: '.down' };

function dpadKeys(p) {
  const r = $('dpad').getBoundingClientRect();
  const dx = p.x - (r.left + r.width / 2), dy = p.y - (r.top + r.height / 2);
  if (Math.hypot(dx, dy) < r.width * 0.11) return 0;
  // o jogo só anda em 4 direções: vale o eixo dominante, com folga para não oscilar
  const bias = p.axis === 'x' ? 1.25 : p.axis === 'y' ? 0.8 : 1;
  p.axis = Math.abs(dx) * bias >= Math.abs(dy) ? 'x' : 'y';
  return p.axis === 'x' ? 1 << (dx > 0 ? 4 : 5) : 1 << (dy > 0 ? 7 : 6);
}
function buttonKeys(x, y) {
  let mask = 0;
  for (const b of buttons) {
    const r = b.getBoundingClientRect(), pad = b.classList.contains('round') ? r.width * 0.12 : 8;
    if (x >= r.left - pad && x <= r.right + pad && y >= r.top - pad && y <= r.bottom + pad) mask |= 1 << b.dataset.key;
  }
  return mask;
}
function updateKeys() {
  let mask = 0;
  for (const p of pointers.values()) mask |= p.dpad ? dpadKeys(p) : buttonKeys(p.x, p.y);
  for (const k of kb) mask |= 1 << k;
  const fresh = mask & ~keys;
  if (fresh && cfg.vibrate && pointers.size && navigator.vibrate) { try { navigator.vibrate(12); } catch {} }
  latched |= fresh;   // um toque muito rápido ainda vale por pelo menos um quadro
  keys = mask;
  for (const b of buttons) b.classList.toggle('on', !!(mask & (1 << b.dataset.key)));
  for (const k in dirs) $('dpad').querySelector(dirs[k]).classList.toggle('on', !!(mask & (1 << k)));
}
function releaseAll() { pointers.clear(); kb.clear(); latched = 0; updateKeys(); }

const pad = $('pad');
pad.addEventListener('pointerdown', (e) => {
  e.preventDefault();
  resumeAudio();
  const r = $('dpad').getBoundingClientRect(), m = r.width * 0.2;
  const dpad = e.clientX >= r.left - m && e.clientX <= r.right + m && e.clientY >= r.top - m && e.clientY <= r.bottom + m
    && !buttonKeys(e.clientX, e.clientY);
  pointers.set(e.pointerId, { x: e.clientX, y: e.clientY, dpad });
  try { pad.setPointerCapture(e.pointerId); } catch {}
  updateKeys();
});
pad.addEventListener('pointermove', (e) => {
  const p = pointers.get(e.pointerId);
  if (p) { p.x = e.clientX; p.y = e.clientY; updateKeys(); }
});
for (const type of ['pointerup', 'pointercancel', 'lostpointercapture']) {
  pad.addEventListener(type, (e) => { if (pointers.delete(e.pointerId)) updateKeys(); });
}
document.addEventListener('keydown', (e) => {
  if (e.code === 'Escape') return void toggleMenu();
  if (e.code in KEYBOARD && running) { e.preventDefault(); kb.add(KEYBOARD[e.code]); updateKeys(); }
});
document.addEventListener('keyup', (e) => { if (e.code in KEYBOARD) { kb.delete(KEYBOARD[e.code]); updateKeys(); } });
document.addEventListener('contextmenu', (e) => e.preventDefault());
document.addEventListener('gesturestart', (e) => e.preventDefault());

/* ---------- laço principal ---------- */
let last = 0, acc = 0, frames = 0, speed = 1, raf = 0;
function step() {
  const mask = keys | latched;
  latched = 0;
  const n = core._gba_frame(mask);
  if (speed === 1) pushAudio(n);
  if (++frames % 30 === 0) checkSave(false);
}
function loop(now) {
  if (!running) return;
  raf = requestAnimationFrame(loop);
  acc += Math.min(now - last, 100) * speed;
  last = now;
  let n = 0;
  while (acc >= FRAME && n < 4 * speed) { step(); acc -= FRAME; n++; }
  if (acc >= FRAME) acc = 0;              // aparelho lento: não acumula atraso
  if (!n) return;
  draw();
  if (node && speed === 1) {
    // ajuste fino (±0,5%) para o áudio não estalar nem atrasar
    const err = Math.max(-1, Math.min(1, (TARGET() - queued) / TARGET()));
    core._gba_set_rate(audio.sampleRate * (1 + err * 0.005));
  }
}
function play() {
  if (running || !started) return;
  running = true;
  acc = FRAME;
  last = performance.now();
  resumeAudio();
  raf = requestAnimationFrame(loop);
  wake(true);
}
function pause() {
  running = false;
  cancelAnimationFrame(raf);
  releaseAll();
  clearAudio();
  wake(false);
}
let wakeLock = null;
async function wake(on) {
  try {
    if (on && navigator.wakeLock) wakeLock = await navigator.wakeLock.request('screen');
    else if (!on && wakeLock) { await wakeLock.release(); wakeLock = null; }
  } catch {}
}

/* ---------- tela ---------- */
function fit() {
  const box = $('game').getBoundingClientRect();
  let k = Math.min(box.width / 240, box.height / 160);
  if (cfg.integer) {
    const dpr = window.devicePixelRatio || 1;
    k = Math.max(1, Math.floor(k * dpr)) / dpr;
  }
  $('screen').style.width = 240 * k + 'px';
  $('screen').style.height = 160 * k + 'px';
}
function applyCfg() {
  document.body.style.setProperty('--s', cfg.size / 100);
  document.body.style.setProperty('--o', cfg.opacity / 100);
  if (gain) gain.gain.value = cfg.volume / 100;
  fit();
}
addEventListener('resize', () => { releaseAll(); fit(); });

/* ---------- menu ---------- */
const SLOTS = 3;
async function renderSlots() {
  const box = $('slots');
  box.textContent = '';
  for (let i = 1; i <= SLOTS; i++) {
    const slot = await get(`state:${romId}:${i}`);
    const row = document.createElement('div');
    row.className = 'slot';
    const label = document.createElement('span');
    label.textContent = `Espaço ${i} — ` + (slot ? new Date(slot.time).toLocaleString('pt-BR') : 'vazio');
    const saveBtn = document.createElement('button');
    saveBtn.textContent = 'Gravar';
    saveBtn.onclick = async () => {
      if (slot && !confirm(`Substituir o espaço ${i}?`)) return;
      await put(`state:${romId}:${i}`, { time: Date.now(), data: takeState() });
      toast('Estado gravado');
      renderSlots();
    };
    const loadBtn = document.createElement('button');
    loadBtn.textContent = 'Carregar';
    loadBtn.disabled = !slot;
    loadBtn.onclick = () => {
      if (!confirm('Voltar para este momento? O que não foi salvo depois dele será perdido.')) return;
      if (applyState(slot.data)) { draw(); closeMenu(); toast('Estado carregado'); }
      else toast('Estado incompatível');
    };
    row.append(label, saveBtn, loadBtn);
    box.append(row);
  }
}
async function openMenu() {
  if (!started || !$('menu').hidden) return;
  pause();
  $('menu').hidden = false;
  await persist();
  await renderSlots();
}
function closeMenu() {
  $('menu').hidden = true;
  play();
}
function toggleMenu() { if ($('menu').hidden) openMenu(); else closeMenu(); }
$('bMenu').onclick = openMenu;
$('closeMenu').onclick = closeMenu;
$('bFast').onclick = () => {
  speed = speed === 1 ? 2 : speed === 2 ? 4 : 1;
  $('bFast').textContent = speed + '×';
  clearAudio();
  toast(speed === 1 ? 'Velocidade normal' : `Avanço rápido ${speed}× (sem som)`);
};

for (const [id, key] of [['sVolume', 'volume'], ['sSize', 'size'], ['sOpacity', 'opacity']]) {
  $(id).value = cfg[key];
  $(id).oninput = () => { cfg[key] = +$(id).value; saveCfg(); applyCfg(); };
}
for (const [id, key] of [['sVibrate', 'vibrate'], ['sInteger', 'integer'], ['sResume', 'resume']]) {
  $(id).checked = cfg[key];
  $(id).onchange = () => { cfg[key] = $(id).checked; saveCfg(); applyCfg(); if (key === 'resume' && !cfg.resume) del('auto:' + romId); };
}

$('exportSave').onclick = async () => {
  await checkSave(true);
  const data = await get('sav:' + romId);
  if (!data) return toast('Ainda não há save: use SAVE no menu START');
  const name = 'pokemon-firered.sav';
  if (Native) return Native.exportFile(name, toB64(data));
  const file = new File([data], name, { type: 'application/octet-stream' });
  if (/iP(hone|ad|od)/.test(navigator.userAgent) && navigator.canShare && navigator.canShare({ files: [file] })) {
    return navigator.share({ files: [file] }).catch(() => {});
  }
  const a = document.createElement('a');
  a.href = URL.createObjectURL(file);
  a.download = name;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 5000);
};
$('importSave').onchange = async (e) => {
  const f = e.target.files[0];
  e.target.value = '';
  if (!f) return;
  // 128 KB (Flash 1M); alguns emuladores acrescentam 16 bytes de relógio no fim
  if (f.size !== 131072 && f.size !== 131088) return toast('Arquivo .sav inválido (esperado 128 KB)');
  if (!confirm('Substituir o save atual e reiniciar o jogo?')) return;
  const data = new Uint8Array(await f.arrayBuffer()).slice(0, 131072);
  started = false;
  pause();
  await saveQueue;
  await put('sav:' + romId, data);
  await del('auto:' + romId);
  location.reload();
};
$('restart').onclick = async () => {
  if (!confirm('Reiniciar o jogo? O que não foi salvo será perdido.')) return;
  await checkSave(true);
  started = false;
  await del('auto:' + romId);
  location.reload();
};
$('changeRom').onclick = async () => {
  if (!confirm('Escolher outro arquivo de jogo? O save atual continua guardado.')) return;
  await persist();
  started = false;
  await del('rom');
  await put('forcePick', true);
  location.reload();
};
$('fullscreen').onclick = () => {
  const el = document.documentElement;
  if (document.fullscreenElement) document.exitFullscreen();
  else if (el.requestFullscreen) el.requestFullscreen().catch(() => toast('Tela cheia indisponível'));
  else toast('No iPhone: Compartilhar → Adicionar à Tela de Início');
};
if (Native) $('fullscreen').hidden = true;

/* ---------- ciclo de vida ---------- */
function suspend() {
  if (!started) return;
  pause();
  persist();
  if (audio && audio.state === 'running') audio.suspend().catch(() => {});  // poupa bateria em segundo plano
}
function wakeUp() { if (started && $('menu').hidden && $('start').hidden && !document.hidden) play(); }
document.addEventListener('visibilitychange', () => { if (document.hidden) suspend(); else wakeUp(); });
addEventListener('pagehide', suspend);
addEventListener('pageshow', wakeUp);
window.appPause = suspend;                 // chamados pelo app Android
window.appResume = wakeUp;
window.appBack = () => { if (started) toggleMenu(); };

/* ---------- inicialização ---------- */
const isRom = (b) => b && b.length >= 0x1000 && b.length <= 0x2000000 && b[0xB2] === 0x96;

async function findRom() {
  const forced = await get('forcePick');
  if (!forced) {
    if (window.EMBEDDED_ROM) return fromB64(window.EMBEDDED_ROM);
    if (window.BUNDLED_ROM) {
      const r = await fetch(window.BUNDLED_ROM);
      if (r.ok) return new Uint8Array(await r.arrayBuffer());
    }
    const stored = await get('rom');
    if (stored) return stored;
  }
  $('setup').hidden = false;
  return new Promise((resolve) => {
    $('romFile').onchange = async (e) => {
      const f = e.target.files[0];
      if (!f) return;
      const bytes = new Uint8Array(await f.arrayBuffer());
      if (!isRom(bytes)) { $('setupError').textContent = 'Esse arquivo não é um jogo de GBA (.gba sem compactação).'; return; }
      await put('rom', bytes).catch(() => {});
      await del('forcePick');
      $('setup').hidden = true;
      resolve(bytes);
    };
  });
}

async function boot() {
  applyCfg();
  db = await openDB();
  if (!db) toast('Aviso: este navegador não permite salvar');
  if (navigator.storage && navigator.storage.persist) navigator.storage.persist().catch(() => {});
  const rom = await findRom();
  const title = String.fromCharCode(...rom.subarray(0xA0, 0xAC)).replace(/\0/g, '').trim();
  romId = String.fromCharCode(...rom.subarray(0xAC, 0xB0)) + rom[0xBC];
  if (title) document.title = title;
  $('info').textContent = `${title} (${romId.slice(0, 4)} rev ${rom[0xBC]}) · núcleo mGBA 0.10.5`;
  core = await createCore();
  createAudio();
  const sav = (await get('sav:' + romId)) || new Uint8Array(0);
  const romPtr = copyIn(rom), savPtr = copyIn(sav);
  const ok = core._gba_load(romPtr, rom.length, audio ? audio.sampleRate : 48000, savPtr, sav.length);
  core._free(romPtr); core._free(savPtr);
  if (!ok) { await del('rom'); await put('forcePick', true); $('setup').hidden = false; $('setupError').textContent = 'Não foi possível abrir esse jogo. Recarregue a página.'; return; }
  if (sav.length) savedHash = hash(sav);
  await connectAudio();
  const auto = cfg.resume && await get('auto:' + romId);
  if (auto && applyState(auto)) core._gba_frame(0);
  draw();
  $('startTitle').textContent = title || 'Pronto';
  $('startBtn').textContent = auto ? 'Continuar de onde parei' : 'Toque para jogar';
  $('start').hidden = false;
  $('startBtn').onclick = () => { $('start').hidden = true; started = true; resumeAudio(); play(); };
  window.__gba = { get frames() { return frames; }, get keys() { return keys; }, get audioState() { return audio && audio.state; }, get queued() { return queued; }, get underruns() { return underruns; }, readSave };
}

if (!window.NO_SW && 'serviceWorker' in navigator && location.protocol.startsWith('http')) {
  navigator.serviceWorker.register('sw.js').catch(() => {});
}
boot().catch((e) => { $('setup').hidden = false; $('setupError').textContent = 'Erro ao iniciar: ' + e.message; });
})();
