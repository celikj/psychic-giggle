// Builds the seven screenshots for one language and one device: high contrast, so the set holds up at
// search-result size. The light screens sit on near-black, the two dark screens (shield, privacy) on orange.
// The page that loads this sets LANG ('en', 'tr', ...) and DEVICE ('phone', 'duo' or 'ipad').
(function () {
  const u = UI[LANG], d = COPY[LANG], ipad = DEVICE === 'ipad', duo = DEVICE === 'duo', wide = ipad || duo;
  const P = ipad ? { w: 720, h: 960, devW: 536, devTop: 232, hl: 62, side: 44, kick: 40, top: 66, small: 199 }
    : duo ? { w: 675, h: 959.5, devW: 488, devTop: 232, hl: 60, side: 40, kick: 40, top: 66, small: 197 }
    : { w: 440, h: 956, devW: 340, devTop: 236, hl: 52, side: 22, kick: 44, top: 68, small: 188 };
  const ORANGE = [0, 6];
  const SCREENS = [['shield'], ['today'], ['today', { done: true }], ['screenTime'], ['sleep'], ['streak'], ['privacy']];
  const SEL = [0, 0, 0, 2, 3, 2, 0];

  const cardBox = (html, css) => `<div class="abs spill" style="${css};padding:14px 18px;border-radius:22px;background:#fff;box-shadow:0 14px 34px rgba(0,0,0,.14);
      display:flex;gap:12px;align-items:center;font-family:Inter;white-space:nowrap">${html}</div>`;
  const two = (a, b, bColor = C.accent) => `<div><div style="font:700 17px Inter;color:#111">${a}</div><div style="font:600 13px Inter;color:${bColor};margin-top:3px">${b}</div></div>`;
  const s = wide ? 1.25 : 1;
  const SPILL = [
    cardBox(`<div style="width:26px;height:26px;border-radius:9px;border:2.5px solid ${C.accent};flex:none"></div>${two(d.task1, `<span style="display:inline-flex;gap:5px;align-items:center">${ICON.lock(14)}${d.locks3}</span>`)}`,
      `left:${wide ? 40 : 22}px;top:${ipad ? 730 : duo ? 770 : 824}px;transform:rotate(-4deg) scale(${s});transform-origin:left center`),
    cardBox(`<div style="display:flex">${[0, 1, 2].map(i => `<div style="margin-left:${i ? -8 : 0}px;border:2px solid #fff;border-radius:10px">${appTile(i, 34)}</div>`).join('')}</div>
      <div style="font:700 16px Inter;color:#111;display:flex;gap:6px;align-items:center">${ICON.lock(16)}${d.locked3}</div>`,
      `right:${wide ? 40 : 20}px;top:${ipad ? 630 : duo ? 710 : 745}px;transform:rotate(3deg) scale(${s});transform-origin:right center`),
    cardBox(`<div style="width:28px;height:28px;border-radius:9px;background:${C.done};display:flex;align-items:center;justify-content:center;flex:none">${ICON.check(16)}</div>
      ${two(`<s style="text-decoration-color:#bbb">${d.task1}</s>`, u.unlockedTitle, C.done)}`,
      `left:${wide ? 40 : 22}px;top:${wide ? 760 : 790}px;transform:rotate(-3deg) scale(${s});transform-origin:left center`),
    cardBox(`${ICON.hourglass(30)}${two(d.total, u.screenToday, C.sub)}`,
      `right:${wide ? 40 : 22}px;top:${wide ? 400 : 494}px;transform:rotate(3deg) scale(${s});transform-origin:right center`),
    cardBox(`${ICON.moon(28)}<div style="font:800 20px Inter;color:#111">${d.bed} <span style="color:${C.faint};font-weight:600">→</span> ${d.wake}</div>`,
      `left:${wide ? 40 : 22}px;top:${wide ? 800 : 835}px;transform:rotate(-3deg) scale(${s});transform-origin:left center`),
    cardBox(`${ICON.flame(34)}${two(d.streakDays, `${u.freezes}: 2 / 3`, C.sub)}`,
      `right:${wide ? 40 : 20}px;top:${wide ? 690 : 720}px;transform:rotate(3deg) scale(${s});transform-origin:right center`),
    cardBox(`<div style="width:34px;height:34px;border-radius:11px;background:rgba(217,72,15,.1);display:flex;align-items:center;justify-content:center">${ICON.lock(22)}</div>
      <div style="font:700 16px Inter;color:#111">${d.onDevice}</div>`,
      `left:${wide ? 40 : 22}px;top:${wide ? 800 : 865}px;transform:rotate(-3deg) scale(${s});transform-origin:left center`),
  ];

  const stage = document.getElementById('stage');
  d.shots.forEach(([kicker, headline, small], i) => {
    const [name, opts] = SCREENS[i];
    const dd = Object.assign({}, d, { doneFlag: opts?.done });
    const inner = ipad ? ipadScreen(name, u, dd, SEL[i]) : Screens[name](u, dd, opts);
    const dev = ipad ? softDevice(inner, { width: P.devW, ptW: 820, ptH: 1093, radius: 34 })
      : duo ? softDevice(inner, { width: P.devW, ptW: 640, ptH: 910, radius: 44 }) : softDevice(inner, { width: P.devW, ptW: 393, ptH: 852, radius: 56, island: true });
    const devLeft = (P.w - P.devW) / 2 - Math.max(7, P.devW * .03); // softDevice's bezel
    const orange = ORANGE.includes(i);
    const T = orange ? { bg: 'linear-gradient(#ff7a45,#ff5a1f)', ink: '#0B0908', small: '#2a0f05', kick: '#0B0908', edge: 'rgba(0,0,0,.25)' }
      : { bg: `radial-gradient(75% 48% at 50% 62%,rgba(255,107,53,.55),rgba(255,107,53,0)),${C.house}`, ink: '#fff', small: '#d6d2cf', kick: C.accentBright, edge: 'rgba(255,255,255,.22)' };
    stage.insertAdjacentHTML('beforeend', `
      <div class="panel" style="width:${P.w}px;height:${P.h}px;background:${T.bg}">
        <div class="abs kick" style="left:${P.side}px;right:${P.side}px;top:${P.kick}px;text-align:center;font:800 ${wide ? 16 : 14}px Inter;letter-spacing:2.4px;color:${T.kick};white-space:nowrap">${kicker}</div>
        <div class="abs hl" style="left:${P.side}px;right:${P.side}px;top:${P.top}px;height:${P.hl * 2.1}px;display:flex;align-items:center;justify-content:center;
            text-align:center;font:800 ${P.hl}px/1.02 'Bricolage Grotesque';letter-spacing:-1.4px;color:${T.ink};text-wrap:balance">${headline}</div>
        <div class="abs sm" style="left:${P.side}px;right:${P.side}px;top:${P.small}px;text-align:center;font:600 ${wide ? 21 : 18}px Inter;color:${T.small};white-space:nowrap">${small}</div>
        <div class="abs" style="left:${devLeft}px;top:${P.devTop}px;border-radius:${P.devW * .16}px;filter:drop-shadow(0 0 1.5px ${T.edge})">${dev}</div>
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
