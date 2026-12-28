const fs = require('fs'), path = require('path');
const from = process.argv[2];
if (!from) { console.error('Usage: node pick-raw.cjs <download folder>'); process.exit(2); }
const on26 = /^(light|dark)-(phone|duo)-(stats|block-stats|milestones|about)\.png$/;
const out = path.join(__dirname, 'raw');
for (const locale of ['en-US', 'tr', 'de-DE', 'es-ES', 'fr-FR']) {
  const dir = (ios) => path.join(from, `raw-ios${ios}-${locale}`, locale);
  fs.mkdirSync(path.join(out, locale), { recursive: true });
  for (const name of fs.readdirSync(dir(18))) fs.copyFileSync(path.join(dir(on26.test(name) ? 26 : 18), name), path.join(out, locale, name));
}
console.log('ok');
