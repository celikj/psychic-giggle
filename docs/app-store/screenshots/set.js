(function () {
  const C = COPY[LANG];
  const wide = DEVICE !== 'phone';
  const INK = '#1a0a0c', CREAM = '#fff4ea', CHERRY = '#e5304c';
  const [PW, DW, R, BZ, IS] = { phone: [440, 378, 63, 7, 1], duo: [672.5, 578, 50, 10, 1.14], ipad: [717, 617, 38, 13, 1.14] }[DEVICE];
  Object.entries({ w: PW, dw: DW, r: R, bz: BZ }).forEach(([k, v]) => document.documentElement.style.setProperty(`--${k}`, `${v}px`));
  document.documentElement.style.setProperty('--is', IS);
  document.documentElement.style.setProperty('--iy', wide ? '78px' : '124px');

  const check = (size, fill, mark) => `<svg width="${size}" height="${size}" viewBox="0 0 24 24" style="flex:none"><circle cx="12" cy="12" r="12" fill="${fill}"/><path d="M6.8 12.5l3.5 3.5 7-7.6" fill="none" stroke="${mark}" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/></svg>`;
  const ring = '<svg width="24" height="24" viewBox="0 0 24 24" style="flex:none"><circle cx="12" cy="12" r="10.8" fill="none" stroke="#EF4444" stroke-width="2"/></svg>';
  const flame = '<svg width="23" height="23" viewBox="0 0 20 20"><path d="M10 1c.6 3.4 5.4 5.6 5.4 10.6a5.4 5.4 0 0 1-10.8 0c0-2.5 1.2-4 2.5-5.3.2 1.8 1.1 2.8 2.1 3.2-.6-3-.2-5.6.8-8.5z" fill="#FB923C"/><path d="M10 10.3c.5 1.6 2.5 2.4 2.5 4.4a2.5 2.5 0 0 1-5 0c0-1.4 1.1-2.6 2.5-4.4z" fill="#211d1c"/></svg>';
  const social = '<svg width="98" height="98" viewBox="0 0 122 122" style="overflow:visible;filter:blur(4px)"><defs><radialGradient id="ig" cx=".3" cy="1.05" r="1.15"><stop stop-color="#ffdc7d"/><stop offset=".22" stop-color="#ffb13d"/><stop offset=".48" stop-color="#f7503f"/><stop offset=".7" stop-color="#d42c86"/><stop offset="1" stop-color="#7a3be0"/></radialGradient></defs><rect width="122" height="122" rx="28" fill="url(#ig)"/><g fill="none" stroke="#fff" stroke-width="8"><rect x="25" y="25" width="72" height="72" rx="21"/><circle cx="61" cy="61" r="17"/></g><circle cx="81" cy="41" r="5" fill="#fff"/></svg>';

  const rows = html => `<div class="card list">${html}</div>`;
  const list = lastDone => rows(C.tasks.map((t, k) => k < 2 || lastDone
    ? `<div class="row">${check(24, '#34D399', '#211d1c')}<span class="done">${t}</span></div>`
    : `<div class="row">${ring}<span>${t}</span><i>${C.evening}</i></div>`).join(''));
  const dailies = rows(C.tasks.map((t, k) => `<div class="row">${check(24, CHERRY, '#fff')}<span class="done">${t}</span><em>${flame}${[10, 21, 14][k]}</em></div>`).join(''));
  const sleep = `<div class="card sleep"><div class="times">${C.times.map((t, k) => `<div><small>${C.sleep[k]}</small><b>${t}</b></div>`).join('')}</div><div class="cta">${C.sleep[2]}</div></div>`;
  const counts = [8, 12, 17, 6, 11, 14, 9], total = counts.reduce((a, b) => a + b);
  const weekday = k => new Date(Date.UTC(2026, 0, 2 + k)).toLocaleDateString(LANG, { weekday: 'short', timeZone: 'UTC' }).replace('.', '');
  const chart = `<div class="card chart">${counts.map((n, k) => `<div><small>${n}</small><u style="height:${n / 17 * 100}px;opacity:${k === 6 ? 1 : .4}"></u><small>${weekday(k)}</small></div>`).join('')}</div>`;

  const SHOTS = [
    { ground: '#93d5f5', ink: INK, peek: PEEK.almost, card: list(false) },
    { ground: CHERRY, ink: CREAM, symbol: social, foot: true },
    { ground: '#ffd27a', ink: INK, symbol: check(114, CHERRY, '#fff'), card: dailies },
    { ground: '#6fe0b8', ink: INK, peek: PEEK.open, card: list(true) },
    { ground: '#3b2a6b', ink: CREAM, peek: PEEK.asleep, card: sleep },
    { ground: '#ff9a5c', ink: INK, symbol: '<div class="n">10</div>' },
    { ground: CHERRY, ink: CREAM, symbol: `<div class="n">${total}</div>`, card: chart },
  ];

  const bar = `<div class="bar"><span>${C.clock}</span><span style="display:flex;gap:6px;align-items:center"><svg width="18" height="12" fill="#fff"><rect y="8" width="3" height="4" rx="1"/><rect x="5" y="5.5" width="3" height="6.5" rx="1"/><rect x="10" y="3" width="3" height="9" rx="1"/><rect x="15" width="3" height="12" rx="1"/></svg><svg width="17" height="12" viewBox="0 0 17 12"><path d="M1 4.2a11 11 0 0 1 15 0M3.6 7a7.2 7.2 0 0 1 9.8 0" stroke="#fff" stroke-width="2" fill="none" stroke-linecap="round"/><circle cx="8.5" cy="10.2" r="1.7" fill="#fff"/></svg><svg width="26" height="13"><rect x=".5" y=".5" width="22" height="12" rx="4" fill="none" stroke="#ffffff80"/><rect x="2" y="2" width="19" height="9" rx="2.6" fill="#fff"/></svg></span></div>`;
  const buttons = wide ? '' : [['left', 358, 34], ['left', 420, 54], ['left', 486, 54], ['right', 440, 92]].map(([s, y, h]) => `<div class="btn" style="${s}:28px;top:${y}px;height:${h}px"></div>`).join('');
  const line = s => s[0] === '*' ? `<b>${s.slice(1)}</b>` : s;
  const stage = document.getElementById('stage');
  SHOTS.forEach(({ ground, ink, peek, symbol, card, foot }, i) => {
    const head = i === 4 && DEVICE === 'ipad' ? C.ipadBedtime : C.head[i];
    const kind = [peek ? 'hero' : 'full', card ? '' : 'calm', foot ? 'footed' : ''].join(' ');
    const chrome = peek ? '' : `${bar}${wide ? '' : '<div class="isl"></div>'}`;
    stage.insertAdjacentHTML('beforeend', `<div class="panel ${kind}" style="background:${ground};color:${ink}">
      <div class="hl"><div>${head.map(line).join('<br>')}</div></div>
      <div class="wrap">${peek ? '' : buttons}<div class="dev"><div class="gl"><div class="sc">${chrome}
        <div class="in">${symbol ? `<div class="sy">${symbol}</div>` : ''}<div class="t"><span>${C.screen[i]}</span></div>${card || ''}</div>
      </div></div></div></div>
      ${peek ? `<div class="pk">${peek}</div>` : ''}
      ${foot ? `<div class="ft"><div><b>${C.foot[0]}</b>${C.foot[1]}</div></div>` : ''}</div>`);
  });

  const fit = (el, max) => { let size = parseFloat(getComputedStyle(el).fontSize); while (size > 12 && el.offsetWidth > max) el.style.fontSize = `${size -= .5}px`; };
  document.fonts.ready.then(async () => {
    await Promise.all([...document.images].map(i => i.decode()));
    document.querySelectorAll('.hl>div').forEach(e => { if (wide) e.style.fontSize = '51px'; fit(e, PW - 36); });
    document.querySelectorAll('.ft>div').forEach(e => fit(e, PW - 36));
    document.querySelectorAll('.t>span').forEach(e => { e.style.display = 'inline-block'; fit(e, 330); });
    document.body.dataset.ready = '1';
  });
})();
