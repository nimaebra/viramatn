#!/usr/bin/env node
// Renders motion.html to docs/assets/demo.mp4 and demo.gif. Needs Google Chrome and ffmpeg.
// Usage: node scripts/demo/render.mjs            renders the film
//        node scripts/demo/render.mjs 1.5 4.2    saves single moments as PNG files in build/motion/
import { spawn, execFileSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, resolve } from 'node:path';

const root = resolve(import.meta.dirname, '../..');
const chrome = process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const FPS = 60, WORKERS = 5;
const moments = process.argv.slice(2).map(Number);
const out = moments.length ? join(root, 'build/motion') : mkdtempSync(join(tmpdir(), 'viramatn-motion-'));
mkdirSync(out, { recursive: true });

async function openPage() {
  const profile = mkdtempSync(join(tmpdir(), 'viramatn-chrome-'));
  const browser = spawn(chrome, ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${profile}`, '--no-first-run', '--hide-scrollbars', '--allow-file-access-from-files', 'about:blank'], { stdio: ['ignore', 'ignore', 'pipe'] });
  const address = await new Promise((done) => { let text = ''; browser.stderr.on('data', (d) => { text += d; const m = text.match(/ws:\/\/\S+/); if (m) done(m[0]); }); });
  const pages = await (await fetch(`http://127.0.0.1:${new URL(address).port}/json`)).json();
  const socket = new WebSocket(pages.find((p) => p.type === 'page').webSocketDebuggerUrl);
  await new Promise((done) => { socket.onopen = done; });
  let id = 0; const waiting = new Map();
  socket.onmessage = ({ data }) => { const m = JSON.parse(data); if (m.id) { waiting.get(m.id)(m); waiting.delete(m.id); } };
  const send = (method, params = {}) => new Promise((done, fail) => { waiting.set(++id, (m) => m.error ? fail(new Error(m.error.message)) : done(m.result)); socket.send(JSON.stringify({ id, method, params })); });
  const run = async (expression) => { const r = await send('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true }); if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description); return r.result.value; };
  await send('Page.enable');
  await send('Emulation.setDeviceMetricsOverride', { width: 960, height: 600, deviceScaleFactor: 2, mobile: false });
  await send('Page.navigate', { url: `file://${join(root, 'scripts/demo/motion.html')}#render` });
  const duration = await run('new Promise((r) => { const wait = () => window.film ? r(film.duration) : setTimeout(wait, 30); wait(); })');
  return {
    duration,
    async shoot(time, file) {
      await run(`film.render(${time})`);
      writeFileSync(file, Buffer.from((await send('Page.captureScreenshot', { format: 'png', optimizeForSpeed: true })).data, 'base64'));
    },
    close: () => new Promise((done) => { browser.once('exit', () => { rmSync(profile, { recursive: true, force: true, maxRetries: 5 }); done(); }); socket.close(); browser.kill(); })
  };
}

const pages = await Promise.all(Array.from({ length: moments.length ? 1 : WORKERS }, openPage));
const times = moments.length ? moments : Array.from({ length: Math.round(pages[0].duration * FPS) }, (_, i) => i / FPS);
let next = 0;
await Promise.all(pages.map(async (page) => {
  while (next < times.length) { const i = next++; await page.shoot(times[i], join(out, `${String(i).padStart(5, '0')}.png`)); }
  await page.close();
}));
if (moments.length) { console.log(out); process.exit(); }

const ffmpeg = (...args) => execFileSync('ffmpeg', ['-v', 'error', '-y', '-framerate', String(FPS), '-i', join(out, '%05d.png'), ...args]);
const assets = join(root, 'docs/assets');
ffmpeg('-c:v', 'libx264', '-preset', 'slow', '-crf', '17', '-pix_fmt', 'yuv420p', '-movflags', '+faststart', join(assets, 'demo.mp4'));
ffmpeg('-vf', 'fps=30,scale=960:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=160:stats_mode=full[p];[b][p]paletteuse=dither=none:diff_mode=rectangle', '-loop', '0', join(assets, 'demo.gif'));
rmSync(out, { recursive: true });
for (const name of ['demo.mp4', 'demo.gif']) console.log(name, (statSync(join(assets, name)).size / 1e6).toFixed(1), 'MB');
