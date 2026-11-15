import puppeteer from 'puppeteer-core';
import fs from 'fs';
const svg = fs.readFileSync(new URL('../public/icons/icon.svg', import.meta.url), 'utf8');
const browser = await puppeteer.launch({ executablePath: '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', headless: 'new' });
const page = await browser.newPage();
for (const [size, name, pad] of [[192, 'icon-192.png', 0], [512, 'icon-512.png', 0], [180, 'apple-touch-icon.png', 0]]) {
  await page.setViewport({ width: size, height: size });
  await page.setContent('<html><body style="margin:0;background:transparent">' + svg.replace('<svg ', '<svg width="' + size + '" height="' + size + '" ') + '</body></html>');
  await page.screenshot({ path: new URL('../public/icons/' + name, import.meta.url).pathname, omitBackground: true });
}
await browser.close();
console.log('icons ok');
