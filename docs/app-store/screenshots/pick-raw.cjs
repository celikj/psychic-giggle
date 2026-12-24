// Fills raw/<locale>/ from a download of the Screenshots workflow's "raw" artifacts (raw-ios<18|26>-<locale>/<locale>/*.png).
// Lists on a phone come from iOS 26 (iOS 18 draws their rows with corners of their own offscreen); all else from
// iOS 18 (iOS 26's glass, in buttons, the segmented control and the iPad's sidebar, comes out blank offscreen).
// Usage: node pick-raw.cjs <download folder>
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
