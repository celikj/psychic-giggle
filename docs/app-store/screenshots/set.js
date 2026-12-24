// Builds the seven screenshots for one language and one device from the app's own screens: the pictures in
// raw/<locale>/, which the Screenshots workflow's "raw" job draws (README.md). High contrast, so the set holds up
// at search-result size: dark screens sit on orange, light screens on near-black.
// The page that loads this sets LANG ('en', 'tr', ...) and DEVICE ('phone', 'duo' or 'ipad').
(function () {
  const LOCALE = { en: 'en-US', tr: 'tr', de: 'de-DE', es: 'es-ES', fr: 'fr-FR' }[LANG];
  const P = {
    phone: { w: 440, h: 956, devW: 372, devTop: 232, hl: 54, side: 20, kick: 42, top: 66, small: 188, ratio: 874 / 402, radius: .137, bezel: 9 },
    duo: { w: 675, h: 959.5, devW: 560, devTop: 232, hl: 60, side: 40, kick: 40, top: 66, small: 197, ratio: 951 / 669, radius: .07, bezel: 11 },
    ipad: { w: 720, h: 960, devW: 610, devTop: 232, hl: 62, side: 44, kick: 40, top: 66, small: 199, ratio: 1376 / 1032, radius: .035, bezel: 12 },
  }[DEVICE];
  const wide = DEVICE !== 'phone';
  const SCREENS = ['dark-blocks', 'light-today', 'dark-blocks-done', 'light-block-stats', 'dark-sleep-setup', 'light-stats', 'dark-about']
    .map(s => s.replace('-', `-${DEVICE}-`));
  const DARK = { bg: 'linear-gradient(#ff7a45,#ff5a1f)', ink: '#0B0908', small: '#2a0f05', kick: '#0B0908', edge: 'rgba(0,0,0,.35)' };
  const LIGHT = { bg: 'radial-gradient(75% 48% at 50% 62%,rgba(255,107,53,.55),rgba(255,107,53,0)),#0B0908', ink: '#fff', small: '#d6d2cf', kick: '#FF6B35', edge: 'rgba(255,255,255,.28)' };

  const stage = document.getElementById('stage');
  COPY[LANG].shots.forEach(([kicker, headline, small], i) => {
    const T = SCREENS[i].startsWith('dark') ? DARK : LIGHT, r = P.devW * P.radius, k = P.devW / 402;
    const island = wide ? '' : `<div class="abs" style="left:50%;top:${11 * k}px;width:${122 * k}px;height:${35 * k}px;margin-left:${-61 * k}px;border-radius:99px;background:#000"></div>`;
    stage.insertAdjacentHTML('beforeend', `
      <div class="panel" style="width:${P.w}px;height:${P.h}px;background:${T.bg}">
        <div class="abs kick" style="left:${P.side}px;right:${P.side}px;top:${P.kick}px;text-align:center;font:800 ${wide ? 16 : 14}px Inter;letter-spacing:2.4px;color:${T.kick};white-space:nowrap">${kicker}</div>
        <div class="abs hl" style="left:${P.side}px;right:${P.side}px;top:${P.top}px;height:${P.hl * 2.1}px;display:flex;align-items:center;justify-content:center;
            text-align:center;font:800 ${P.hl}px/1.02 'Bricolage Grotesque';letter-spacing:-1.4px;color:${T.ink};text-wrap:balance">${headline}</div>
        <div class="abs sm" style="left:${P.side}px;right:${P.side}px;top:${P.small}px;text-align:center;font:600 ${wide ? 21 : 18}px Inter;color:${T.small};white-space:nowrap">${small}</div>
        <div class="abs" style="left:${(P.w - P.devW) / 2 - P.bezel}px;top:${P.devTop}px;width:${P.devW}px;height:${P.devW * P.ratio}px;border:${P.bezel}px solid #0c0c0e;border-radius:${r + P.bezel}px;
            box-shadow:0 0 0 1.5px ${T.edge},0 24px 50px rgba(0,0,0,.35)">
          <img src="../raw/${LOCALE}/${SCREENS[i]}.png" style="display:block;width:100%;height:100%;border-radius:${r}px">${island}
        </div>
      </div>`);
  });

  // Shrinks a text until it fits its box.
  const fit = (el, maxW, maxH) => {
    let size = parseFloat(getComputedStyle(el).fontSize);
    const over = () => { const g = document.createRange(); g.selectNodeContents(el); const b = g.getBoundingClientRect(); return b.width > maxW + .5 || (maxH && b.height > maxH + .5); };
    while (size > 9 && over()) el.style.fontSize = `${size -= .5}px`;
  };
  document.fonts.ready.then(() => {
    document.querySelectorAll('.hl').forEach(h => fit(h, h.clientWidth, h.clientHeight));
    document.querySelectorAll('.sm,.kick').forEach(h => fit(h, h.clientWidth));
    document.body.dataset.ready = '1';
  });
})();
