// node shot-search.js page.html out.png [scale]: the 1920 x 1280 stage at the given scale (2 = 3840 x 2560), no alpha.
const { chromium } = require('playwright'), path = require('path');
(async () => {
  const [page, out, scale] = process.argv.slice(2);
  const b = await chromium.launch();
  const p = await b.newPage({ viewport: { width: 1920, height: 1280 }, deviceScaleFactor: +(scale || 1) });
  await p.goto('file://' + path.resolve(page));
  await p.waitForFunction(() => document.body.dataset.ready === '1', null, { timeout: 30000 });
  await p.waitForTimeout(500);
  await p.screenshot({ path: out, ...(out.endsWith('.jpg') ? { type: 'jpeg', quality: 92 } : { type: 'png' }), clip: { x: 0, y: 0, width: 1920, height: 1280 }, omitBackground: false });
  await b.close();
})();
