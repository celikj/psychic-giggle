// The App Store's Search Results asset (3:2, drawn at 1920 x 1280 CSS px, exported at 2x = 3840 x 2560).
// Everything that must be read sits in Apple's art safe area: 2168 x 1030 px at (836, 765) of 3840 x 2560,
// so 1084 x 515 at (418, 382.5) here. Outside it: the same orange frame and warm panel as the screenshots,
// and the rest of the phone, which a crop may cut. The page sets LANG.
(function () {
  const u = UI[LANG], d = COPY[LANG];
  const [, headline, small] = d.shots[0];
  const SAFE = { x: 418, y: 382.5, w: 1084, h: 515 };
  const devW = 330;
  const dev = softDevice(Screens.shield(u, d), { width: devW, ptW: 393, ptH: 852, radius: 56, island: true });
  const devH = devW * 852 / 393;
  // The phone's right edge on the safe area's right edge, its lock and title inside the safe area's top half.
  const devLeft = SAFE.x + SAFE.w - devW - 10;
  const devTop = SAFE.y - 150;
  const card = `<div class="abs" id="card" style="left:${devLeft - 150}px;top:${SAFE.y + SAFE.h - 150}px;transform:rotate(-4deg);transform-origin:left center;
      padding:22px 28px;border-radius:30px;background:#fff;box-shadow:0 22px 50px rgba(0,0,0,.16);display:flex;gap:18px;align-items:center;font-family:Inter;white-space:nowrap">
      <div style="width:38px;height:38px;border-radius:12px;border:3.5px solid ${C.accent};flex:none"></div>
      <div><div style="font:700 25px Inter;color:#111">${d.task1}</div>
      <div style="font:600 19px Inter;color:${C.accent};margin-top:5px;display:inline-flex;gap:7px;align-items:center">${ICON.lock(20)}${d.locks3}</div></div></div>`;
  document.getElementById('stage').innerHTML = `
    <div class="panel" style="width:1920px;height:1280px;background:${C.accentBright}">
      <div class="abs" style="inset:30px;border-radius:64px;background:linear-gradient(#fff,#f6f5f3);box-shadow:inset 0 0 40px 8px rgba(255,120,60,.16)"></div>
      <div class="abs" style="left:${devLeft}px;top:${devTop}px;height:${devH}px">${dev}</div>
      <div class="abs" id="copy" style="left:${SAFE.x}px;top:${SAFE.y}px;width:${SAFE.w - devW - 70}px;height:${SAFE.h}px;display:flex;flex-direction:column;justify-content:center;gap:26px">
        <div class="hl" style="font:800 96px/1.0 'Bricolage Grotesque';letter-spacing:-2.6px;color:#111;text-wrap:balance">${headline}</div>
        <div class="sm" style="font:500 34px Inter;color:#6b6a70;white-space:nowrap">${small}</div>
      </div>
      ${card}
      ${SHOW_SAFE ? `<div class="abs" style="left:${SAFE.x}px;top:${SAFE.y}px;width:${SAFE.w}px;height:${SAFE.h}px;outline:3px dashed #0a84ff"></div>` : ''}
    </div>`;
  document.fonts.ready.then(() => {
    const box = document.getElementById('copy'), hl = box.querySelector('.hl');
    fit(hl, box.clientWidth, SAFE.h - 90);
    fit(box.querySelector('.sm'), box.clientWidth);
    document.body.dataset.ready = '1';
  });
})();
