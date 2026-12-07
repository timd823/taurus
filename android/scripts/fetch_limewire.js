// Downloads a LimeWire share link (https://limewire.com/d/<id>#<key>) to a file.
//
// LimeWire files are encrypted; the page decrypts them in the browser with the key after the "#", so
// a plain curl gets nothing usable. This drives the page in headless Chromium and saves what its
// "Download file" button hands over.
//
// Usage: node fetch_limewire.js <limewire-url> <output-file>
const { chromium } = require('playwright');

(async () => {
  const [url, out] = process.argv.slice(2);
  if (!url || !out) {
    console.error('usage: node fetch_limewire.js <limewire-url> <output-file>');
    process.exit(2);
  }
  const browser = await chromium.launch();
  const context = await browser.newContext({ acceptDownloads: true });
  const page = await context.newPage();
  await page.goto(url, { waitUntil: 'domcontentloaded', timeout: 120000 });
  const button = page.getByRole('button', { name: /^Download file$/ }).first();
  await button.waitFor({ timeout: 120000 });
  // The page sets up its decrypting service worker after the button shows.
  await page.waitForTimeout(8000);
  const waiting = page.waitForEvent('download', { timeout: 900000 });
  await button.click();
  const download = await waiting;
  console.log(`downloading ${download.suggestedFilename()}`);
  await download.saveAs(out);
  const failure = await download.failure();
  await browser.close();
  if (failure) throw new Error(failure);
  console.log(`saved ${out}`);
})().catch((e) => {
  console.error(e.message || e);
  process.exit(1);
});
