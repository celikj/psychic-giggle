// Writes one page per language and device: pages/<lang>-<device>.html
const fs = require('fs');
fs.mkdirSync(__dirname + '/pages', { recursive: true });
for (const lang of ['en', 'tr', 'de', 'es', 'fr']) for (const device of ['phone', 'ipad']) {
  fs.writeFileSync(`${__dirname}/pages/${lang}-${device}.html`, `<!DOCTYPE html><html lang="${lang}"><head><meta charset="utf-8">
<link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700;800&family=Bricolage+Grotesque:opsz,wght@12..96,800&display=block" rel="stylesheet">
<style>body{margin:0;background:#2a2a2e}#stage{display:flex;gap:40px;padding:40px;width:max-content}.panel{position:relative;overflow:hidden;border-radius:40px;flex:none}.abs{position:absolute}</style>
</head><body><div id="stage"></div>
<script>const LANG='${lang}',DEVICE='${device}';</script>
<script src="../ui.js"></script><script src="../copy.js"></script><script src="../screens.js"></script><script src="../set.js"></script>
</body></html>`);
}
console.log('ok');

// The Search Results asset (search.js): pages/search-<lang>.html, and -safe with Apple's art safe area drawn.
for (const lang of ['en', 'tr', 'de', 'es', 'fr']) for (const safe of [false, true]) {
  fs.writeFileSync(`${__dirname}/pages/search-${lang}${safe ? '-safe' : ''}.html`, `<!DOCTYPE html><html lang="${lang}"><head><meta charset="utf-8">
<link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600;700;800&family=Bricolage+Grotesque:opsz,wght@12..96,800&display=block" rel="stylesheet">
<style>body{margin:0}#stage{width:1920px;height:1280px}.panel{position:relative;overflow:hidden;flex:none}.abs{position:absolute}</style>
</head><body><div id="stage"></div>
<script>const LANG='${lang}',SHOW_SAFE=${safe};</script>
<script src="../ui.js"></script><script src="../copy.js"></script><script src="../screens.js"></script><script src="../search.js"></script>
</body></html>`);
}
