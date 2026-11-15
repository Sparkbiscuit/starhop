// Headless Chrome screenshots + console errors. node tools/shoot.mjs <baseUrl> <outDir> [routes...]
import puppeteer from 'puppeteer-core';
import fs from 'fs';
const [base, out, ...routes] = process.argv.slice(2);
fs.mkdirSync(out, { recursive: true });
const profile = process.env.PROFILE || out + '/.profile';
const browser = await puppeteer.launch({
  executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  headless: 'new', userDataDir: profile,
  args: ['--autoplay-policy=no-user-gesture-required', '--no-first-run', '--no-default-browser-check', '--hide-scrollbars'],
});
const page = await browser.newPage();
const logs = [];
page.on('console', m => { if (['error', 'warning'].includes(m.type())) logs.push(m.type() + ': ' + m.text()); });
page.on('pageerror', e => logs.push('pageerror: ' + e.message));
page.on('requestfailed', r => { if (!/musickit|favicon/.test(r.url())) logs.push('reqfail: ' + r.url().slice(0, 120) + ' ' + r.failure()?.errorText); });
const vw = +(process.env.VW || 1440), vh = +(process.env.VH || 900);
await page.setViewport({ width: vw, height: vh, deviceScaleFactor: +(process.env.DPR || 1) });
for (const r of routes) {
  const [path, name, wait, script] = r.split('|');
  if (path !== '-') await page.goto(base + path, { waitUntil: 'networkidle2', timeout: 60000 }).catch(e => logs.push('goto ' + e.message));
  if (script) { try { await page.evaluate(script); } catch (e) { logs.push('script ' + name + ': ' + e.message); } }
  await new Promise(res => setTimeout(res, +(wait || 1500)));
  await page.screenshot({ path: out + '/' + name + '.png' });
}
if (process.env.EVAL) { try { console.log('EVAL:', JSON.stringify(await page.evaluate(process.env.EVAL))); } catch (e) { console.log('EVAL error', e.message); } }
console.log(JSON.stringify(logs.slice(0, 40), null, 1));
await browser.close();
