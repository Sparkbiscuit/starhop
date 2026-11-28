// Full-page screenshots of the site in headless Chrome, plus the checks that go with them. No dependencies:
// it drives Chrome over the DevTools protocol with Node's own WebSocket, and serves site/ itself under /starhop/
// (the path it has on christoforakis.com), so links and relative paths behave as they will live.
//
//   node Tools/site/shoot.mjs [outDir] [--widths 390,820,1440] [--dpr 1] [--no-js] [--reduced] [--pages /starhop/,...]
//
// Prints, per shot: the page width and whether anything sticks out sideways, every request that left for a
// host other than the local one, console errors, and failed requests. Writes <outDir>/<page>-<width>.png.
import { spawn } from 'node:child_process';
import fs from 'node:fs';
import http from 'node:http';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const siteDir = path.resolve(here, '..', '..', 'site');

const args = process.argv.slice(2);
const flag = (name) => args.includes(name);
const option = (name, fallback) => {
  const at = args.indexOf(name);
  return at >= 0 ? args[at + 1] : fallback;
};
const outDir = path.resolve(args.find((a, i) => !a.startsWith('--') && !args[i - 1]?.startsWith('--')) ?? 'shots/site');
const widths = option('--widths', '390,820,1440').split(',').map(Number);
const dpr = Number(option('--dpr', '1'));
const noJS = flag('--no-js');
const reduced = flag('--reduced');
const suffix = option('--suffix', '');
const evalExpr = option('--eval', ''); // JS to run on each page after it settles; its result goes in the report
const tile = Number(option('--tile', '0')); // also write slices this many CSS pixels tall, for looking closely
const pages = option('--pages', '/starhop/,/starhop/support/,/starhop/privacy/,/starhop/terms/').split(',');
const chromePath = process.env.CHROME ?? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';

const types = {
  '.html': 'text/html; charset=utf-8', '.css': 'text/css', '.js': 'text/javascript', '.svg': 'image/svg+xml',
  '.png': 'image/png', '.webp': 'image/webp', '.xml': 'application/xml', '.txt': 'text/plain',
};

const server = http.createServer((req, res) => {
  let url = decodeURIComponent(new URL(req.url, 'http://x').pathname);
  if (!url.startsWith('/starhop/')) { res.writeHead(404).end('not found'); return; }
  let file = path.join(siteDir, url.slice('/starhop/'.length));
  if (!file.startsWith(siteDir)) { res.writeHead(403).end(); return; }
  if (fs.existsSync(file) && fs.statSync(file).isDirectory()) file = path.join(file, 'index.html');
  if (!fs.existsSync(file)) { res.writeHead(404).end('not found'); return; }
  res.writeHead(200, { 'content-type': types[path.extname(file)] ?? 'application/octet-stream' });
  fs.createReadStream(file).pipe(res);
});
await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
const origin = `http://127.0.0.1:${server.address().port}`;

const profile = fs.mkdtempSync(path.join(os.tmpdir(), 'starhop-shoot-'));
const debugPort = 9300 + Math.floor(Math.random() * 500);
const chrome = spawn(chromePath, [
  '--headless=new', `--remote-debugging-port=${debugPort}`, `--user-data-dir=${profile}`, '--hide-scrollbars',
  '--no-first-run', '--no-default-browser-check', '--disable-extensions', 'about:blank',
], { stdio: 'ignore' });

async function connect() {
  for (let i = 0; i < 80; i++) {
    try {
      const info = await (await fetch(`http://127.0.0.1:${debugPort}/json/version`)).json();
      return info.webSocketDebuggerUrl;
    } catch { await new Promise((r) => setTimeout(r, 150)); }
  }
  throw new Error('Chrome did not start');
}

const socket = new WebSocket(await connect());
await new Promise((resolve, reject) => { socket.onopen = resolve; socket.onerror = reject; });
let nextId = 0;
const pending = new Map();
const listeners = [];
socket.onmessage = (event) => {
  const message = JSON.parse(event.data);
  if (message.id && pending.has(message.id)) {
    const { resolve, reject } = pending.get(message.id);
    pending.delete(message.id);
    message.error ? reject(new Error(message.error.message)) : resolve(message.result);
  } else if (message.method) {
    listeners.forEach((fn) => fn(message));
  }
};
const send = (method, params = {}, sessionId) => new Promise((resolve, reject) => {
  const id = ++nextId;
  pending.set(id, { resolve, reject });
  socket.send(JSON.stringify({ id, method, params, sessionId }));
});

const { targetId } = await send('Target.createTarget', { url: 'about:blank' });
const { sessionId } = await send('Target.attachToTarget', { targetId, flatten: true });
const cmd = (method, params) => send(method, params, sessionId);
await cmd('Page.enable');
await cmd('Network.enable');
await cmd('Runtime.enable');
await cmd('Log.enable');
if (noJS) await cmd('Emulation.setScriptExecutionDisabled', { value: true });
if (reduced) await cmd('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-reduced-motion', value: 'reduce' }] });

let requests = [];
let problems = [];
listeners.push((m) => {
  if (m.sessionId !== sessionId) return;
  if (m.method === 'Network.requestWillBeSent') requests.push(m.params.request.url);
  if (m.method === 'Network.loadingFailed') problems.push(`failed: ${m.params.errorText} ${m.params.canceled ? '(canceled)' : ''}`);
  if (m.method === 'Network.responseReceived' && m.params.response.status >= 400) problems.push(`${m.params.response.status} ${m.params.response.url}`);
  if (m.method === 'Runtime.exceptionThrown') problems.push('exception: ' + (m.params.exceptionDetails.exception?.description ?? m.params.exceptionDetails.text));
  if (m.method === 'Runtime.consoleAPICalled' && ['error', 'warning'].includes(m.params.type)) problems.push(`console.${m.params.type}: ` + m.params.args.map((a) => a.value ?? a.description).join(' '));
  if (m.method === 'Log.entryAdded' && ['error', 'warning'].includes(m.params.entry.level)) problems.push(`log.${m.params.entry.level}: ${m.params.entry.text} ${m.params.entry.url ?? ''}`);
});

fs.mkdirSync(outDir, { recursive: true });
const report = [];
for (const page of pages) {
  for (const width of widths) {
    requests = [];
    problems = [];
    const mobile = width < 500;
    await cmd('Emulation.setDeviceMetricsOverride', { width, height: 900, deviceScaleFactor: dpr, mobile });
    await cmd('Page.navigate', { url: origin + page });
    await new Promise((resolve) => {
      const fn = (m) => { if (m.sessionId === sessionId && m.method === 'Page.loadEventFired') { listeners.splice(listeners.indexOf(fn), 1); resolve(); } };
      listeners.push(fn);
    });
    await new Promise((r) => setTimeout(r, 2200)); // the hop draws in 900ms
    const metrics = await cmd('Page.getLayoutMetrics');
    const height = Math.ceil(metrics.cssContentSize.height);
    await cmd('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: dpr, mobile });
    await cmd('Runtime.evaluate', { awaitPromise: true, expression: 'Promise.all([...document.images].map((i) => i.decode().catch(() => {})))' });
    await new Promise((r) => setTimeout(r, 900));
    const probe = await cmd('Runtime.evaluate', {
      returnByValue: true,
      expression: `(() => {
        const vw = document.documentElement.clientWidth;
        const wide = [];
        for (const el of document.querySelectorAll('body *')) {
          const r = el.getBoundingClientRect();
          if (r.width && (r.right > vw + 1 || r.left < -1) && !el.closest('.sr-only') && getComputedStyle(el).position !== 'fixed') {
            wide.push(el.tagName.toLowerCase() + (el.className && typeof el.className === 'string' ? '.' + el.className.split(' ')[0] : '') + ' ' + Math.round(r.left) + '..' + Math.round(r.right));
          }
        }
        const images = [...document.images].filter((i) => !i.complete || i.naturalWidth === 0).map((i) => i.currentSrc || i.src);
        return { vw, scrollWidth: document.documentElement.scrollWidth, wide: wide.slice(0, 8), title: document.title, images };
      })()`,
    });
    const extra = evalExpr ? (await cmd('Runtime.evaluate', { returnByValue: true, expression: evalExpr })).result.value : undefined;
    const shot = await cmd('Page.captureScreenshot', { format: 'png', captureBeyondViewport: false });
    const name = (page.replace(/^\/starhop\/?/, '').replace(/\/$/, '') || 'home').replace(/\//g, '-');
    const file = path.join(outDir, `${name}-${width}${suffix}.png`);
    fs.writeFileSync(file, Buffer.from(shot.data, 'base64'));
    if (tile) {
      for (let y = 0, n = 1; y < height; y += tile, n++) {
        const part = await cmd('Page.captureScreenshot', { format: 'png', captureBeyondViewport: true, clip: { x: 0, y, width, height: Math.min(tile, height - y), scale: 1 } });
        fs.writeFileSync(file.replace(/\.png$/, `-t${n}.png`), Buffer.from(part.data, 'base64'));
      }
    }
    const outside = [...new Set(requests.filter((u) => !u.startsWith(origin) && !u.startsWith('data:') && !u.startsWith('about:')))];
    const info = probe.result.value;
    report.push({ file: path.relative(process.cwd(), file), width, height, overflowX: info.scrollWidth > info.vw, scrollWidth: info.scrollWidth, clientWidth: info.vw, sticking: info.wide, brokenImages: info.images, eval: extra, outside, problems: [...new Set(problems)], title: info.title });
  }
}
console.log(JSON.stringify(report, null, 1));
socket.close();
await new Promise((resolve) => { chrome.once('exit', resolve); chrome.kill(); setTimeout(resolve, 3000); });
server.close();
fs.rmSync(profile, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 });
process.exit(0);
