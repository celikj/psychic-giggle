// Builds the seven screenshots for one language and one device (style A: the orange frame).
// The page that loads this sets LANG ('en', 'tr', ...) and DEVICE ('phone' or 'ipad').
(function () {
  const u = UI[LANG], d = COPY[LANG], ipad = DEVICE === 'ipad';
  const P = ipad ? { w: 720, h: 960, devW: 500, devTop: 232, hl: 50, side: 70 } : { w: 440, h: 956, devW: 286, devTop: 262, hl: 44, side: 34 };
  const SCREENS = [['shield'], ['today'], ['today', { done: true }], ['screenTime'], ['sleep'], ['streak'], ['privacy']];
  const SEL = [0, 0, 0, 2, 3, 2, 0];

  const cardBox = (html, css) => `<div class="abs spill" style="${css};padding:14px 18px;border-radius:22px;background:#fff;box-shadow:0 14px 34px rgba(0,0,0,.14);
      display:flex;gap:12px;align-items:center;font-family:Inter;white-space:nowrap">${html}</div>`;
  const two = (a, b, bColor = C.accent) => `<div><div style="font:700 17px Inter;color:#111">${a}</div><div style="font:600 13px Inter;color:${bColor};margin-top:3px">${b}</div></div>`;
  const s = ipad ? 1.25 : 1;
  const SPILL = [
    cardBox(`<div style="width:26px;height:26px;border-radius:9px;border:2.5px solid ${C.accent};flex:none"></div>${two(d.task1, `<span style="display:inline-flex;gap:5px;align-items:center">${ICON.lock(14)}${d.locks3}</span>`)}`,
      `left:${ipad ? 40 : 22}px;top:${ipad ? 760 : 744}px;transform:rotate(-4deg) scale(${s});transform-origin:left center`),
    cardBox(`<div style="display:flex">${[0, 1, 2].map(i => `<div style="margin-left:${i ? -8 : 0}px;border:2px solid #fff;border-radius:10px">${appTile(i, 34)}</div>`).join('')}</div>
      <div style="font:700 16px Inter;color:#111;display:flex;gap:6px;align-items:center">${ICON.lock(16)}${d.locked3}</div>`,
      `right:${ipad ? 40 : 20}px;top:${ipad ? 560 : 600}px;transform:rotate(3deg) scale(${s});transform-origin:right center`),
    cardBox(`<div style="width:28px;height:28px;border-radius:9px;background:${C.done};display:flex;align-items:center;justify-content:center;flex:none">${ICON.check(16)}</div>
      ${two(`<s style="text-decoration-color:#bbb">${d.task1}</s>`, u.unlockedTitle, C.done)}`,
      `left:${ipad ? 40 : 22}px;top:${ipad ? 780 : 760}px;transform:rotate(-3deg) scale(${s});transform-origin:left center`),
    cardBox(`${ICON.hourglass(30)}${two(d.total, u.screenToday, C.sub)}`,
      `right:${ipad ? 40 : 22}px;top:${ipad ? 330 : 360}px;transform:rotate(3deg) scale(${s});transform-origin:right center`),
    cardBox(`${ICON.moon(28)}<div style="font:800 20px Inter;color:#111">${d.bed} <span style="color:${C.faint};font-weight:600">→</span> ${d.wake}</div>`,
      `left:${ipad ? 40 : 22}px;top:${ipad ? 770 : 750}px;transform:rotate(-3deg) scale(${s});transform-origin:left center`),
    cardBox(`${ICON.flame(34)}${two(d.streakDays, `${u.freezes}: 2 / 3`, C.sub)}`,
      `right:${ipad ? 40 : 20}px;top:${ipad ? 640 : 680}px;transform:rotate(3deg) scale(${s});transform-origin:right center`),
    cardBox(`<div style="width:34px;height:34px;border-radius:11px;background:rgba(217,72,15,.1);display:flex;align-items:center;justify-content:center">${ICON.lock(22)}</div>
      <div style="font:700 16px Inter;color:#111">${d.onDevice}</div>`,
      `left:${ipad ? 40 : 22}px;top:${ipad ? 790 : 770}px;transform:rotate(-3deg) scale(${s});transform-origin:left center`),
  ];

  const stage = document.getElementById('stage');
  d.shots.forEach(([kicker, headline, small], i) => {
    const [name, opts] = SCREENS[i];
    const dd = Object.assign({}, d, { doneFlag: opts?.done });
    const inner = ipad ? ipadScreen(name, u, dd, SEL[i]) : Screens[name](u, dd, opts);
    const dev = ipad ? softDevice(inner, { width: P.devW, ptW: 820, ptH: 1093, radius: 34 }) : softDevice(inner, { width: P.devW, ptW: 393, ptH: 852, radius: 56, island: true });
    const devLeft = (P.w - P.devW) / 2 - (ipad ? 15 : 9);
    stage.insertAdjacentHTML('beforeend', `
      <div class="panel" style="width:${P.w}px;height:${P.h}px;background:${C.accentBright}">
        <div class="abs" style="inset:14px;border-radius:30px;background:linear-gradient(#fff,#f6f5f3);box-shadow:inset 0 0 18px 4px rgba(255,120,60,.16)"></div>
        <div class="abs kick" style="left:${P.side}px;right:${P.side}px;top:${ipad ? 66 : 64}px;text-align:center;font:800 ${ipad ? 15 : 13}px Inter;letter-spacing:2.4px;color:${C.accentBright};white-space:nowrap">${kicker}</div>
        <div class="abs hl" style="left:${P.side}px;right:${P.side}px;top:${ipad ? 94 : 88}px;height:${P.hl * 2.1}px;display:flex;align-items:center;justify-content:center;
            text-align:center;font:800 ${P.hl}px/1.04 'Bricolage Grotesque';letter-spacing:-1.2px;color:#111;text-wrap:balance">${headline}</div>
        <div class="abs sm" style="left:${P.side}px;right:${P.side}px;top:${ipad ? 204 : 190}px;text-align:center;font:500 ${ipad ? 19 : 16}px Inter;color:#6b6a70;white-space:nowrap">${small}</div>
        <div class="abs" style="left:${devLeft}px;top:${P.devTop}px">${dev}</div>
        ${SPILL[i]}
      </div>`);
  });

  document.fonts.ready.then(() => {
    document.querySelectorAll('.hl').forEach(h => fit(h, h.clientWidth, h.clientHeight));
    document.querySelectorAll('.sm,.kick').forEach(h => fit(h, h.clientWidth));
    document.querySelectorAll('.spill').forEach(c => { const room = c.parentElement.clientWidth - 40, w = c.offsetWidth * s; if (w > room) c.style.zoom = room / w; });
    document.body.dataset.ready = '1';
  });
})();
