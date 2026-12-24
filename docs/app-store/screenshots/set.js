// Builds the seven store screenshots for one language and one device.
// The page that loads this sets LANG ('en', 'tr', ...) and DEVICE ('phone', 'duo' or 'ipad').
//
// Each shot is a headline, one large symbol and one piece of the app on a dark screen. The week strip, the bedtime
// card and the chart are cut from the app's own screens (pieces.py); the task rows are drawn here, larger than in
// the app, so they read at search-result size (Ali, 2026-12-24).
(function () {
  const C = COPY[LANG], LOCALE = { en: 'en-US', tr: 'tr', de: 'de-DE', es: 'es-ES', fr: 'fr-FR' }[LANG];
  const wide = DEVICE !== 'phone', N = 7, H = 956;
  // Panel width, device width, corner radius, bezel, and how the content sits on the screen: scale and top.
  const [PW, DW, R, BZ, IS, IY] = { phone: [440, 378, 63, 7, 1, 0], duo: [672.5, 578, 50, 10, 1.14, -76], ipad: [717, 617, 38, 13, 1.14, -76] }[DEVICE];
  Object.entries({ w: PW, dw: DW, r: R, bz: BZ, iy: IY }).forEach(([k, v]) => document.documentElement.style.setProperty(`--${k}`, `${v}px`));
  document.documentElement.style.setProperty('--is', IS);
  const piece = name => `../pieces/${LOCALE}/${name}.png`;

  // The app icon's own padlock, flat.
  const lock = (c, open) => `<svg width="104" height="121" viewBox="345 ${open ? 218 : 278} 334 ${open ? 492 : 432}" style="overflow:visible"><path d="${open ? 'M404 440V355a108 108 0 0 1 216 0v18' : 'M404 490V414a108 108 0 0 1 216 0v76'}" fill="none" stroke="${c}" stroke-width="54" ${open ? 'stroke-linecap="round"' : ''}/>${open ? `<path d="M404 430v60" stroke="${c}" stroke-width="54"/>` : ''}<rect x="345" y="475" width="334" height="235" rx="64" fill="${c}"/><circle cx="512" cy="579" r="37"/><rect x="494" y="590" width="37" height="67" rx="18"/></svg>`;
  const check = (size, fill, mark) => `<svg width="${size}" height="${size}" viewBox="0 0 24 24" style="flex:none"><circle cx="12" cy="12" r="12" fill="${fill}"/><path d="M6.8 12.5l3.5 3.5 7-7.6" fill="none" stroke="${mark}" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/></svg>`;
  const ring = '<svg width="24" height="24" viewBox="0 0 24 24" style="flex:none"><circle cx="12" cy="12" r="10.8" fill="none" stroke="#EF4444" stroke-width="2"/></svg>';
  const moon = '<svg width="114" height="114" viewBox="3 3 18 18"><path d="M20 14.5A8.5 8.5 0 0 1 9.5 4a8.5 8.5 0 1 0 10.5 10.5z" fill="#A855F7"/></svg>';
  const flame = '<svg width="23" height="23" viewBox="0 0 20 20"><path d="M10 1c.6 3.4 5.4 5.6 5.4 10.6a5.4 5.4 0 0 1-10.8 0c0-2.5 1.2-4 2.5-5.3.2 1.8 1.1 2.8 2.1 3.2-.6-3-.2-5.6.8-8.5z" fill="#FB923C"/><path d="M10 10.3c.5 1.6 2.5 2.4 2.5 4.4a2.5 2.5 0 0 1-5 0c0-1.4 1.1-2.6 2.5-4.4z" fill="#1c1c1e"/></svg>';
  // A blurred social app icon, the one use of another company's mark in the set (README.md).
  const social = '<svg width="98" height="98" viewBox="0 0 122 122" style="overflow:visible;filter:blur(4px)"><defs><radialGradient id="ig" cx=".3" cy="1.05" r="1.15"><stop stop-color="#ffdc7d"/><stop offset=".22" stop-color="#ffb13d"/><stop offset=".48" stop-color="#f7503f"/><stop offset=".7" stop-color="#d42c86"/><stop offset="1" stop-color="#7a3be0"/></radialGradient></defs><rect width="122" height="122" rx="28" fill="url(#ig)"/><g fill="none" stroke="#fff" stroke-width="8"><rect x="25" y="25" width="72" height="72" rx="21"/><circle cx="61" cy="61" r="17"/></g><circle cx="81" cy="41" r="5" fill="#fff"/></svg>';
  const list = lastDone => `<div class="card" style="padding:3px 0">${C.tasks.map((t, k) => k < 2 || lastDone
    ? `<div class="row">${check(24, '#34D399', '#1c1c1e')}<span class="done">${t}</span></div>`
    : `<div class="row">${ring}<span>${t}</span><i>${C.evening}</i></div>`).join('')}</div>`;
  const daily = `<div class="card"><div class="daily">${check(30, '#FF6B35', '#fff')}<img src="${piece('runner')}" width="34" height="34"><div><span class="done">${C.tasks[0]}</span><i>${C.morning}</i></div><span class="streak">${flame}10</span></div><img class="week" src="${piece('week')}"></div>`;
  const shot = name => `<img class="card" src="${piece(name)}">`;
  // [symbol, card]. The two shots without a card, second and sixth, sit either side of the middle one.
  const SHOTS = [[lock('#FF6B35'), list(false)], [social], [check(114, '#FF6B35', '#fff'), daily], [lock('#34D399', true), list(true)],
    [moon, shot('sleep')], ['<div class="n">10</div>'], ['<div class="n">77</div>', shot('chart')]];

  // One sky and one ribbon run through all the panels. X is given for 440 wide panels and stretched to PW.
  const K = PW / 440, W = N * PW;
  const sky = `radial-gradient(${520 * K}px 420px at ${200 * K}px 900px,#ffc27e,transparent),radial-gradient(${700 * K}px 460px at ${1500 * K}px 60px,#ff9d7a,transparent),linear-gradient(100deg,#ffb066,#ff7038 24%,#f2542f 46%,#cf4a66 66%,#8d4bb0 84%,#5b46b8)`;
  // In front of the device's faded foot or behind the device; it changes sides only in the margins between two devices.
  const FRONT = [1, 1, 0, 0, 0, 1, 1];
  const PT = [[-300, 790], [-60, 772], [90, 752], [230, 746], [400, 758], [560, 764], [720, 752], [880, 684], [1020, 590], [1180, 560], [1320, 590], [1500, 640], [1660, 640], [1760, 610], [1920, 570], [2060, 600], [2200, 672], [2320, 780], [2480, 835], [2650, 825], [2800, 800], [2940, 818], [3140, 880], [3340, 900]];
  const spline = (a, b, c, d, t) => .5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t * t * t);
  const path = [];
  for (let k = 1; k < PT.length - 2; k++) for (let j = 0; j < 60; j++) {
    const at = m => spline(PT[k - 1][m], PT[k][m], PT[k + 1][m], PT[k + 2][m], j / 60);
    path.push([at(0) * K, at(1)]);
  }
  const mix = (a, b, t) => a.map((v, i) => v + (b[i] - v) * t), css = c => `rgb(${c.map(Math.round)})`;
  // Colour along the set: cream on the orange, lilac on the purple.
  const along = (a, b, c) => x => { const t = Math.min(1, Math.max(0, x / W)); return t < .55 ? mix(a, b, t / .55) : mix(b, c, (t - .55) / .45); };
  const base = along([255, 236, 208], [255, 206, 178], [206, 186, 255]), deep = along([226, 84, 28], [196, 44, 48], [74, 48, 160]);
  function ribbon(i) {
    const c = document.createElement('canvas'), S = 3, n = path.length, STRIPS = 46;
    c.width = PW * S; c.height = H * S;
    const g = c.getContext('2d'); g.scale(S, S); g.translate(-i * PW, 0);
    const normal = path.map((p, k) => { const a = path[Math.max(0, k - 1)], b = path[Math.min(n - 1, k + 1)], l = Math.hypot(b[0] - a[0], b[1] - a[1]) || 1; return [-(b[1] - a[1]) / l, (b[0] - a[0]) / l]; });
    const turn = k => k / n * Math.PI * 2 * 2.3;
    const at = (k, t) => {   // narrower at the start, above the first two shots' text
      const a = turn(k) * .5 + .5, w = (46 - 12 * Math.max(0, 1 - path[k][0] / (900 * K))) * Math.cos(a) + 16 * Math.sin(a) * Math.sin(t * 2.2);
      return [path[k][0] + normal[k][0] * w * t, path[k][1] + normal[k][1] * w * t];
    };
    for (let j = 0; j < STRIPS; j++) {
      const a = -1 + 2 * j / STRIPS, b = -1 + 2 * (j + 1) / STRIPS + .02;
      for (let k = 0; k < n - 1; k++) {
        const x = path[k][0];
        if (x < i * PW - 90 || x > (i + 1) * PW + 90) continue;
        g.fillStyle = g.strokeStyle = css(mix(deep(x), base(x), Math.pow(.5 + .5 * Math.sin(a * 2.3 + turn(k) * 1.15), 1.25) * .88 + .1));
        g.lineWidth = .5; g.beginPath(); g.moveTo(...at(k, a)); g.lineTo(...at(k, b)); g.lineTo(...at(k + 1, b)); g.lineTo(...at(k + 1, a)); g.closePath(); g.fill(); g.stroke();
      }
    }
    return c;
  }

  const bar = `<div class="bar"><span>${C.clock}</span><span style="display:flex;gap:6px;align-items:center"><svg width="18" height="12" fill="#fff"><rect y="8" width="3" height="4" rx="1"/><rect x="5" y="5.5" width="3" height="6.5" rx="1"/><rect x="10" y="3" width="3" height="9" rx="1"/><rect x="15" width="3" height="12" rx="1"/></svg><svg width="17" height="12" viewBox="0 0 17 12"><path d="M1 4.2a11 11 0 0 1 15 0M3.6 7a7.2 7.2 0 0 1 9.8 0" stroke="#fff" stroke-width="2" fill="none" stroke-linecap="round"/><circle cx="8.5" cy="10.2" r="1.7" fill="#fff"/></svg><svg width="26" height="13"><rect x=".5" y=".5" width="22" height="12" rx="4" fill="none" stroke="#ffffff80"/><rect x="2" y="2" width="19" height="9" rx="2.6" fill="#fff"/></svg></span></div>`;
  const buttons = wide ? '' : [['left', 358, 34], ['left', 420, 54], ['left', 486, 54], ['right', 440, 92]].map(([s, y, h]) => `<div class="btn" style="${s}:28px;top:${y}px;height:${h}px"></div>`).join('');
  const line = s => s[0] === '*' ? `<b>${s.slice(1)}</b>` : s;
  const stage = document.getElementById('stage');
  SHOTS.forEach(([symbol, card], i) => {
    const head = i === 4 && DEVICE === 'ipad' ? C.ipadBedtime : C.head[i], foot = C.foot[i];
    stage.insertAdjacentHTML('beforeend', `<div class="panel"><div class="bg" style="background-image:${sky};background-size:${W}px ${H}px;background-position:-${i * PW}px 0"></div>
      <div class="hl" style="${i > 4 ? 'color:#fff8f2' : ''}"><div>${head.map(line).join('<br>')}</div></div>
      <div class="wrap">${buttons}<div class="dev"><div class="gl"><div class="sc">${bar}${wide ? '' : '<div class="isl"></div>'}
        <div class="in ${card ? '' : 'calm'}"><div class="sy">${symbol}</div><div class="t"><span>${C.screen[i]}</span></div>${card || ''}</div>
      </div></div></div></div>
      ${foot ? `<div class="ft"><div><b>${foot[0]}</b>${foot[1]}</div></div>` : ''}</div>`);
    const wrap = stage.lastElementChild.querySelector('.wrap');
    wrap[FRONT[i] ? 'after' : 'before'](ribbon(i));
  });

  // Shrinks a text until it fits a width.
  const fit = (el, max) => { let size = parseFloat(getComputedStyle(el).fontSize); while (size > 12 && el.offsetWidth > max) el.style.fontSize = `${size -= .5}px`; };
  document.fonts.ready.then(async () => {
    await Promise.all([...document.images].map(i => i.decode()));
    document.querySelectorAll('.hl>div').forEach(e => { if (wide) e.style.fontSize = '51px'; fit(e, PW - 36); });
    document.querySelectorAll('.ft>div').forEach(e => fit(e, PW - 36));
    document.querySelectorAll('.t>span').forEach(e => { e.style.display = 'inline-block'; fit(e, 330); });
    document.body.dataset.ready = '1';
  });
})();
