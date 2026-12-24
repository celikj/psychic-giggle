// Draws the store set as files App Store Connect takes: out/<locale>/<size>/<01..07>.jpg.
// Usage: node render.cjs [out folder]   (after make-pages.cjs; needs Playwright with Chromium)
// JPEG because the store refuses images with an alpha channel.
const { chromium } = require('playwright');
const fs = require('fs'), path = require('path'), { pathToFileURL } = require('url');

const LOCALES = { en: 'en-US', tr: 'tr', de: 'de-DE', es: 'es-ES', fr: 'fr-FR' };
const SIZES = [['iphone-6.9', 'phone', 1320, 2868], ['iphone-6.3', 'phone', 1206, 2622], ['iphone-duo', 'duo', 2007, 2853], ['ipad-13', 'ipad', 2064, 2752]];
const out = path.resolve(process.argv[2] || path.join(__dirname, 'out'));

(async () => {
  const browser = await chromium.launch();
  for (const [lang, locale] of Object.entries(LOCALES)) for (const [size, device, width, height] of SIZES) {
    const url = pathToFileURL(path.join(__dirname, 'pages', `${lang}-${device}.html`)).href;
    const measure = await browser.newPage();
    await measure.goto(url);
    const panel = await measure.$eval('.panel', e => ({ w: e.offsetWidth, h: e.offsetHeight }));
    await measure.close();
    // Drawn just large enough to cover the store's size, then cut to it exactly.
    const scale = Math.max(width / panel.w, height / panel.h);
    const page = await browser.newPage({ viewport: { width: 1400, height: 1010 }, deviceScaleFactor: scale });
    const errors = [];
    page.on('pageerror', e => errors.push(e.message));
    await page.goto(url);
    await page.waitForSelector('body[data-ready]', { timeout: 120000 });
    if (errors.length) throw new Error(`${lang}-${device}: ${errors.join('; ')}`);
    // A missing web font would silently change every headline.
    const fonts = await page.evaluate(() => ["800 40px 'Bricolage Grotesque'", '600 20px Inter'].every(f => [...document.fonts].some(x => x.status === 'loaded' && f.includes(x.family.replace(/"/g, '')))));
    if (!fonts) throw new Error(`${lang}-${device}: the web fonts did not load`);
    await page.addStyleTag({ content: '.panel{border-radius:0!important}' });
    const dir = path.join(out, locale, size);
    fs.rmSync(dir, { recursive: true, force: true });
    fs.mkdirSync(dir, { recursive: true });
    const panels = await page.$$('.panel');
    for (const [i, p] of panels.entries()) {
      const shot = (await p.screenshot()).toString('base64');
      const jpeg = await page.evaluate(async ([data, w, h]) => {
        const img = new Image(); img.src = `data:image/png;base64,${data}`; await img.decode();
        const k = Math.max(w / img.width, h / img.height), c = document.createElement('canvas');
        c.width = w; c.height = h;
        const g = c.getContext('2d'); g.imageSmoothingQuality = 'high';
        g.drawImage(img, (w - img.width * k) / 2, (h - img.height * k) / 2, img.width * k, img.height * k);
        return c.toDataURL('image/jpeg', .95).split(',')[1];
      }, [shot, width, height]);
      fs.writeFileSync(path.join(dir, `${String(i + 1).padStart(2, '0')}.jpg`), Buffer.from(jpeg, 'base64'));
    }
    await page.close();
    console.log(`${locale} ${size}: ${panels.length} images, ${width} x ${height}`);
  }
  await browser.close();
})().catch(e => { console.error(e); process.exit(1); });
