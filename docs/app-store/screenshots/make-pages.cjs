// Writes one page per language and device: pages/<lang>-<device>.html
const fs = require('fs');
fs.mkdirSync(__dirname + '/pages', { recursive: true });
for (const lang of ['en', 'tr', 'de', 'es', 'fr']) for (const device of ['phone', 'duo', 'ipad']) {
  fs.writeFileSync(`${__dirname}/pages/${lang}-${device}.html`, `<!DOCTYPE html><html lang="${lang}"><head><meta charset="utf-8">
<link href="https://fonts.googleapis.com/css2?family=Inter:wght@500;600;700&family=Bricolage+Grotesque:opsz,wght@12..96,500;12..96,800&display=block" rel="stylesheet">
<link href="../set.css" rel="stylesheet">
</head><body><div id="stage"></div>
<script>const LANG='${lang}',DEVICE='${device}';</script>
<script src="../copy.js"></script><script src="../set.js"></script>
</body></html>`);
}
console.log('ok');
