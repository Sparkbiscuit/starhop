// Loads the production build, drops a Segue backup onto the window, waits for analysis, screenshots.
import puppeteer from 'puppeteer-core';
import fs from 'fs';
const [base, out, seedPath] = process.argv.slice(2);
fs.mkdirSync(out, { recursive: true });
const seed = fs.readFileSync(seedPath, 'utf8');
const browser = await puppeteer.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: 'new', userDataDir: out + '/.p', args: ['--autoplay-policy=no-user-gesture-required'] });
const page = await browser.newPage();
const logs = [];
page.on('console', m => { if (['error', 'warning'].includes(m.type())) logs.push(m.type() + ': ' + m.text()); });
page.on('pageerror', e => logs.push('pageerror: ' + e.message));
await page.setViewport({ width: 1440, height: 900 });
await page.goto(base, { waitUntil: 'networkidle2' });
await new Promise(r => setTimeout(r, 1500));
await page.screenshot({ path: out + '/p-onboard.png' });
await page.evaluate(json => {
  const f = new File([json], 'DJ notes.segue.json', { type: 'application/json' });
  const dt = new DataTransfer(); dt.items.add(f);
  window.dispatchEvent(new DragEvent('dragenter', { dataTransfer: dt, bubbles: true }));
  window.dispatchEvent(new DragEvent('drop', { dataTransfer: dt, bubbles: true, cancelable: true }));
}, seed);
await new Promise(r => setTimeout(r, 12000));
await page.screenshot({ path: out + '/p-map.png' });
const info = await page.evaluate(async () => ({
  sw: !!(await navigator.serviceWorker.getRegistration()),
  title: document.title,
  nodes: document.querySelectorAll('.node').length,
  keys: [...document.querySelectorAll('.node .key')].map(k => k.textContent).join(' '),
}));
console.log(JSON.stringify({ info, logs }, null, 1));
await browser.close();
