// The site hero's gate (docs/design/site-sky.md, "What I check at the gate"): serves site/ at /starhop/, drives the
// live Star Map in headless Chrome over CDP (pointer, touch, scroll, Reduce Motion, no script) and shoots each state.
// Headless and offscreen: it never brings a window forward.
//   node Tools/site/gate-map.mjs site build/site/gate desktop    (also: phone, reduced, nojs)
// Prints any console errors and the frame times while the pointer crosses the map.
import { spawn } from 'node:child_process';
import fs from 'node:fs'; import http from 'node:http'; import os from 'node:os'; import path from 'node:path';
const [siteDir, outDir, scenario] = process.argv.slice(2);
fs.mkdirSync(outDir, { recursive: true });
const types = { '.html': 'text/html; charset=utf-8', '.css': 'text/css', '.js': 'text/javascript', '.svg': 'image/svg+xml', '.png': 'image/png', '.webp': 'image/webp', '.json': 'application/json', '.woff2': 'font/woff2' };
const server = http.createServer((req, res) => {
  let url = decodeURIComponent(new URL(req.url, 'http://x').pathname);
  if (!url.startsWith('/starhop/')) { res.writeHead(404).end(); return; }
  let file = path.join(siteDir, url.slice(9)); if (fs.existsSync(file) && fs.statSync(file).isDirectory()) file = path.join(file, 'index.html');
  if (!fs.existsSync(file)) { res.writeHead(404).end(); return; }
  res.writeHead(200, { 'content-type': types[path.extname(file)] ?? 'application/octet-stream' }); fs.createReadStream(file).pipe(res);
});
await new Promise((r) => server.listen(0, '127.0.0.1', r));
const origin = `http://127.0.0.1:${server.address().port}`;
const profile = fs.mkdtempSync(path.join(os.tmpdir(), 'starhop-gate-'));
const port = 9800 + Math.floor(Math.random() * 150);
const chrome = spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', ['--headless=new', `--remote-debugging-port=${port}`, `--user-data-dir=${profile}`, '--hide-scrollbars', '--no-first-run', '--no-default-browser-check', '--disable-extensions', 'about:blank'], { stdio: 'ignore' });
let ws; for (let i = 0; i < 80 && !ws; i++) { try { ws = (await (await fetch(`http://127.0.0.1:${port}/json/version`)).json()).webSocketDebuggerUrl; } catch { await new Promise((r) => setTimeout(r, 150)); } }
const socket = new WebSocket(ws); await new Promise((r, j) => { socket.onopen = r; socket.onerror = j; });
let id = 0; const pending = new Map(); const listeners = [];
socket.onmessage = (e) => { const m = JSON.parse(e.data); if (m.id && pending.has(m.id)) { const p = pending.get(m.id); pending.delete(m.id); m.error ? p.j(new Error(m.error.message)) : p.r(m.result); } else listeners.forEach((f) => f(m)); };
const send = (method, params = {}, sessionId) => new Promise((r, j) => { const i = ++id; pending.set(i, { r, j }); socket.send(JSON.stringify({ id: i, method, params, sessionId })); });
const { targetId } = await send('Target.createTarget', { url: 'about:blank' });
const { sessionId } = await send('Target.attachToTarget', { targetId, flatten: true });
const cmd = (m, p) => send(m, p, sessionId);
await cmd('Page.enable'); await cmd('Runtime.enable'); await cmd('Log.enable');
const problems = [];
listeners.push((m) => { if (m.sessionId !== sessionId) return;
  if (m.method === 'Runtime.exceptionThrown') problems.push('exception: ' + (m.params.exceptionDetails.exception?.description ?? m.params.exceptionDetails.text));
  if (m.method === 'Runtime.consoleAPICalled' && ['error', 'warning'].includes(m.params.type)) problems.push('console: ' + m.params.args.map((a) => a.value ?? a.description).join(' '));
  if (m.method === 'Log.entryAdded' && ['error', 'warning'].includes(m.params.entry.level)) problems.push('log: ' + m.params.entry.text); });
const wait = (ms) => new Promise((r) => setTimeout(r, ms));
const ev = async (expression) => (await cmd('Runtime.evaluate', { returnByValue: true, awaitPromise: true, expression })).result.value;
async function open(width, height, dpr, { mobile = false, reduced = false, noJS = false } = {}) {
  await cmd('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: dpr, mobile });
  await cmd('Emulation.setTouchEmulationEnabled', { enabled: mobile, maxTouchPoints: mobile ? 5 : 1 });
  await cmd('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-reduced-motion', value: reduced ? 'reduce' : 'no-preference' }] });
  await cmd('Emulation.setScriptExecutionDisabled', { value: noJS });
  await cmd('Page.navigate', { url: origin + '/starhop/' });
  await new Promise((r) => { const f = (m) => { if (m.sessionId === sessionId && m.method === 'Page.loadEventFired') { listeners.splice(listeners.indexOf(f), 1); r(); } }; listeners.push(f); });
  await wait(2500);
}
// Star positions on screen, from the same box rule starmap.js uses.
const starsJS = `(async () => { const d = await (await fetch('starmap.json')).json(); const c = document.querySelector('.sky-map') || document.querySelector('.sky'); const b = c.getBoundingClientRect();
  const phone = matchMedia('(max-width: 700px)').matches; const cs = getComputedStyle(c); const mt = parseFloat(cs.getPropertyValue('--map-top')) || (phone ? 0.05 : 0.06), mh = parseFloat(cs.getPropertyValue('--map-height')) || (phone ? 0.51 : 0.46);
  const w = Math.min(b.width * (phone ? 0.9 : 1), b.height * mh * d.aspect);
  const bx = b.left + (b.width - w) / 2, by = b.top + b.height * mt, bh = w / d.aspect;
  return { sky: { top: b.top, height: b.height, width: b.width }, box: { x: bx, y: by, w, h: bh }, stars: d.stars.map((s) => ({ id: s.id, t: s.title, x: bx + s.position.x * w, y: by + s.position.y * bh })) }; })()`;
const shot = async (name, clipH) => { const s = await cmd('Page.captureScreenshot', { format: 'png', clip: clipH ? { x: 0, y: 0, width: clipH.w, height: clipH.h, scale: 1 } : undefined }); fs.writeFileSync(path.join(outDir, name + '.png'), Buffer.from(s.data, 'base64')); };
const mouse = (x, y) => cmd('Input.dispatchMouseEvent', { type: 'mouseMoved', x, y, pointerType: 'mouse' });
const report = {};
const find = (map, t) => map.stars.find((s) => s.t === t);
if (scenario === 'desktop') {
  for (const [W, H, dpr] of [[1440, 900, 2], [1920, 1080, 1], [1024, 768, 2], [820, 1180, 2], [701, 900, 2]]) {
    await open(W, H, dpr); const map = await ev(starsJS); const tag = `d${W}`;
    report[tag] = { sky: map.sky, box: map.box };
    await shot(`${tag}-0-rest`);
    if (W !== 1440) continue;
    report.titles = map.stars.map((s) => s.t);
    // a slow sweep onto a star in the warm cluster (the leftmost star), then the right edge, then a lower star, then off the map
    const left = map.stars.reduce((a, s) => (s.x < a.x ? s : a)); const right = map.stars.reduce((a, s) => (s.x > a.x ? s : a));
    const low = map.stars.reduce((a, s) => (s.y > a.y ? s : a));
    for (const [n, s] of [['1-left', left], ['2-right', right], ['3-low', low]]) {
      for (let k = 1; k <= 10; k++) { await mouse(s.x + 3 + (10 - k) * 6, s.y + 2); await wait(16); }
      await wait(700); await shot(`${tag}-${n}`, { w: W, h: 620 });
    }
    await mouse(map.box.x + map.box.w + 120, map.box.y + map.box.h * 0.3); await wait(700); await shot(`${tag}-4-offmap`, { w: W, h: 620 });
    // the words: the pointer reading the headline
    const title = await ev(`(() => { const r = document.querySelector('.hero-title').getBoundingClientRect(); return { x: r.left + r.width / 2, y: r.top + r.height / 2 }; })()`);
    await mouse(title.x, title.y); await wait(700); await shot(`${tag}-5-words`, { w: W, h: 900 }); await wait(1800); await shot(`${tag}-5b-words-2.5s`, { w: W, h: 900 });
    // a crossing at speed, timing frames
    await ev(`window.__f = []; (function loop(t){ window.__f.push(t); if (window.__f.length < 200) requestAnimationFrame(loop); })(performance.now()); 0`);
    for (let k = 0; k <= 60; k++) { await mouse(map.box.x + map.box.w * k / 60, map.box.y + map.box.h * (0.3 + 0.4 * Math.sin(k / 9))); await wait(16); }
    report.frames = await ev(`(() => { const f = window.__f, d = f.slice(1).map((t, i) => t - f[i]).sort((a, b) => a - b); return { n: d.length, median: d[d.length >> 1], p95: d[Math.floor(d.length * 0.95)], max: d[d.length - 1] }; })()`);
    // leaving the hero for the bar, and the return home
    await mouse(left.x, left.y); await wait(500);
    await mouse(W / 2, 20); await wait(900); await shot(`${tag}-6-left-0.9s`, { w: W, h: 620 });
    await wait(1400); await shot(`${tag}-7-home-2.3s`, { w: W, h: 620 });
  }
}
if (scenario === 'phone') {
  for (const [W, H, dpr] of [[390, 844, 3], [700, 900, 2]]) {
    await open(W, H, dpr, { mobile: true }); const map = await ev(starsJS); const tag = `p${W}`;
    report[tag] = { sky: map.sky, box: map.box };
    await shot(`${tag}-0-rest`);
    if (W !== 390) continue;
    const left = map.stars.reduce((a, s) => (s.x < a.x ? s : a));
    const tap = async (x, y) => { await cmd('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x, y }] }); await wait(60); await cmd('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] }); };
    await tap(left.x + 4, left.y + 3); await wait(700); await shot(`${tag}-1-tap-left`, { w: W, h: 560 });
    // a sideways drag across the map
    const y = map.box.y + map.box.h * 0.5; await cmd('Input.dispatchTouchEvent', { type: 'touchStart', touchPoints: [{ x: map.box.x + 20, y }] });
    for (let k = 1; k <= 20; k++) { await cmd('Input.dispatchTouchEvent', { type: 'touchMove', touchPoints: [{ x: map.box.x + 20 + k * (map.box.w - 40) / 20, y }] }); await wait(20); }
    await wait(500); await shot(`${tag}-2-drag-mid`, { w: W, h: 560 });
    await cmd('Input.dispatchTouchEvent', { type: 'touchEnd', touchPoints: [] }); await wait(600); await shot(`${tag}-3-drag-end`, { w: W, h: 560 });
    report.scrollBefore = await ev('scrollY');
    await cmd('Input.synthesizeScrollGesture', { x: map.box.x + map.box.w / 2, y: map.box.y + map.box.h / 2, yDistance: -300, gestureSourceType: 'touch', speed: 800 });
    await wait(600); report.scrollAfterVerticalDragOnMap = await ev('scrollY');
    await ev('scrollTo(0,0)'); await wait(300);
    await tap(W - 8, map.box.y + map.box.h * 0.1); await wait(600); await shot(`${tag}-4-tap-empty`, { w: W, h: 560 });
  }
}
if (scenario === 'reduced') {
  await open(1440, 900, 2, { reduced: true }); const map = await ev(starsJS);
  await shot('r1440-0-rest', { w: 1440, h: 620 });
  const s = map.stars.reduce((a, s) => (s.x < a.x ? s : a)); await mouse(s.x + 3, s.y + 2); await wait(120); await shot('r1440-1-hover-120ms', { w: 1440, h: 620 });
  await mouse(720, 20); await wait(2600); await shot('r1440-2-left-2.6s', { w: 1440, h: 620 });
  await open(390, 844, 3, { mobile: true, reduced: true }); await shot('r390-0-rest', { w: 390, h: 560 });
}
if (scenario === 'nojs') {
  await open(1440, 900, 2, { noJS: true }); await shot('n1440-0'); await open(390, 844, 3, { mobile: true, noJS: true }); await shot('n390-0');
}
report.problems = [...new Set(problems)];
console.log(JSON.stringify(report, null, 1));
socket.close(); chrome.kill(); server.close(); await wait(500); fs.rmSync(profile, { recursive: true, force: true }); process.exit(0);
