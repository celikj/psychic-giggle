// App screens redrawn in HTML for the store screenshots, with fictional sample data.
// A phone screen is drawn at iPhone point size (393 x 852), an iPad screen at 13-inch iPad size (1032 x 1376),
// and the frame scales it. In-app texts come from the app's String Catalogs (ui.js); sample data from copy.js.
const C = {
  page: '#F4F3F0', card: '#FFFFFF', ink: '#1C1B1F', sub: '#5C5B62', faint: '#8E8D93', line: 'rgba(0,0,0,.08)',
  accent: '#D9480F', accentBright: '#FF6B35', shield: '#F86430', done: '#047857', doneBright: '#34D399', house: '#0B0908',
};

const ICON = {
  lock: (s, c = C.accent, hole = '#fff') => `<svg width="${s}" height="${s}" viewBox="0 0 100 100"><path d="M30 44V32a20 20 0 0 1 40 0v12" fill="none" stroke="${c}" stroke-width="10"/><rect x="22" y="42" width="56" height="44" rx="12" fill="${c}"/><circle cx="50" cy="60" r="6.5" fill="${hole}"/><rect x="46.5" y="62" width="7" height="13" rx="3.5" fill="${hole}"/></svg>`,
  check: (s, c = '#fff') => `<svg width="${s}" height="${s}" viewBox="0 0 16 16"><path d="M3 8.5l3 3 7-7" fill="none" stroke="${c}" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/></svg>`,
  flame: (s) => `<svg width="${s}" height="${s}" viewBox="0 0 20 20"><path d="M10 1.5c.6 3.2 4.8 5.4 4.8 10a4.8 4.8 0 0 1-9.6 0c0-2.2 1-3.6 2.2-4.8.2 1.6 1 2.6 2 3-.6-2.8-.2-5.4.6-8.2z" fill="#FB923C"/><path d="M10 10.5c.4 1.4 2.2 2.2 2.2 4a2.2 2.2 0 0 1-4.4 0c0-1.2.9-2.3 2.2-4z" fill="#FDE68A"/></svg>`,
  moon: (s, c = C.accent) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24"><path d="M20 14.5A8.5 8.5 0 0 1 9.5 4a8.5 8.5 0 1 0 10.5 10.5z" fill="${c}"/></svg>`,
  snow: (s, c = C.accent) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="2" stroke-linecap="round"><path d="M12 2v20M3.3 7l17.4 10M3.3 17L20.7 7M9 3.5l3 2.5 3-2.5M9 20.5l3-2.5 3 2.5"/></svg>`,
  hourglass: (s, c = C.accent) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="2" stroke-linejoin="round"><circle cx="12" cy="12" r="10"/><path d="M8.5 6.5h7M8.5 17.5h7M9.5 6.5c0 3 5 3.5 5 5.5s-5 2.5-5 5.5"/></svg>`,
  shieldTab: (s, c) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.8" stroke-linejoin="round"><path d="M12 2.5l8 3v6c0 5-3.5 8.5-8 10-4.5-1.5-8-5-8-10v-6z"/></svg>`,
  todayTab: (s, c) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.8" stroke-linecap="round"><circle cx="5" cy="7" r="2.5"/><circle cx="5" cy="17" r="2.5"/><path d="M10 7h11M10 17h11"/></svg>`,
  statsTab: (s, c) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.8"><rect x="3" y="11" width="4.5" height="10" rx="1"/><rect x="9.75" y="7" width="4.5" height="14" rx="1"/><rect x="16.5" y="3" width="4.5" height="18" rx="1"/></svg>`,
  sleepTab: (s, c) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.8" stroke-linejoin="round"><path d="M18 15A8 8 0 0 1 9 5a8 8 0 1 0 9 10z"/><path d="M15 3h4l-4 4h4" stroke-linecap="round"/></svg>`,
  profileTab: (s, c) => `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="none" stroke="${c}" stroke-width="1.8"><circle cx="12" cy="12" r="9.5"/><circle cx="12" cy="10" r="3.5"/><path d="M5.5 18.5c1.5-2.5 4-3.5 6.5-3.5s5 1 6.5 3.5"/></svg>`,
};
const TAB_ICONS = ['todayTab', 'shieldTab', 'statsTab', 'sleepTab', 'profileTab'];

// Made-up app tiles: no other company's name or icon appears in the screenshots.
const APPS = [
  { bg: 'linear-gradient(135deg,#ff8a5b,#e0457b)', glyph: '<circle cx="12" cy="12" r="6" fill="none" stroke="#fff" stroke-width="2.2"/><circle cx="17.5" cy="6.5" r="1.3" fill="#fff"/>' },
  { bg: 'linear-gradient(135deg,#4b5563,#111827)', glyph: '<path d="M9 7l8 5-8 5z" fill="#fff"/>' },
  { bg: 'linear-gradient(135deg,#60a5fa,#2563eb)', glyph: '<path d="M5 6h14v9H10l-4 3v-3H5z" fill="#fff"/>' },
  { bg: 'linear-gradient(135deg,#a78bfa,#6d28d9)', glyph: '<rect x="4" y="8" width="16" height="9" rx="4.5" fill="#fff"/><circle cx="15.5" cy="12.5" r="1.4" fill="#6d28d9"/><path d="M7.5 12.5h3M9 11v3" stroke="#6d28d9" stroke-width="1.4"/>' },
];
const appTile = (i, s) => `<div style="width:${s}px;height:${s}px;border-radius:${s * .24}px;background:${APPS[i].bg};display:flex;align-items:center;justify-content:center;flex:none">
  <svg width="${s * .62}" height="${s * .62}" viewBox="0 0 24 24">${APPS[i].glyph}</svg></div>`;

const statusBar = (dark) => `
  <div style="display:flex;justify-content:space-between;align-items:center;padding:18px 34px 0 42px;height:54px;font:600 17px Inter;color:${dark ? '#fff' : '#000'}">
    <span>9:41</span>
    <span style="display:flex;gap:6px;align-items:center">
      <svg width="18" height="12" viewBox="0 0 18 12"><g fill="currentColor"><rect x="0" y="8" width="3" height="4" rx="1"/><rect x="5" y="5.5" width="3" height="6.5" rx="1"/><rect x="10" y="3" width="3" height="9" rx="1"/><rect x="15" y="0" width="3" height="12" rx="1"/></g></svg>
      <svg width="26" height="12" viewBox="0 0 26 12"><rect x=".5" y=".5" width="22" height="11" rx="3.5" fill="none" stroke="currentColor" opacity=".4"/><rect x="2" y="2" width="17" height="8" rx="2" fill="currentColor"/><rect x="24" y="4" width="1.5" height="4" rx=".7" fill="currentColor" opacity=".4"/></svg>
    </span></div>`;

const tabBar = (u, sel) => `
  <div style="position:absolute;left:14px;right:14px;bottom:26px;height:72px;border-radius:36px;background:rgba(255,255,255,.86);
      box-shadow:0 0 0 1px rgba(0,0,0,.06),0 8px 24px rgba(0,0,0,.10);display:flex;align-items:center;padding:0 6px">
    ${u.tabs.map((n, i) => `<div style="flex:1;height:60px;border-radius:30px;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:3px;
        background:${i === sel ? 'rgba(217,72,15,.12)' : 'none'};color:${i === sel ? C.accent : C.faint};font:600 11px Inter;white-space:nowrap">
        ${ICON[TAB_ICONS[i]](26, i === sel ? C.accent : '#9a999f')}<span>${n}</span></div>`).join('')}
  </div>`;

const largeTitle = (txt) => `<div style="font:800 34px Inter;letter-spacing:-.6px;color:${C.ink};padding:14px 20px 0">${txt}</div>`;
const card = (inner, extra = '') => `<div style="background:${C.card};border-radius:22px;margin:0 16px;${extra}">${inner}</div>`;
const segmented = (a, b) => `<div style="margin:14px 16px 0;height:36px;border-radius:10px;background:rgba(0,0,0,.06);display:flex;padding:2px;font:600 14px Inter;color:${C.ink}">
  <div style="flex:1;border-radius:8px;background:#fff;box-shadow:0 1px 3px rgba(0,0,0,.1);display:flex;align-items:center;justify-content:center">${a}</div>
  <div style="flex:1;display:flex;align-items:center;justify-content:center;color:${C.sub}">${b}</div></div>`;
const cap = (s) => s.charAt(0).toUpperCase() + s.slice(1);
const fmt = (s, ...a) => { let i = 0; return s.replace(/%(\d)\$(@|lld)|%(@|lld)/g, (m, p) => String(a[p ? p - 1 : i++])); };

function taskRow(name, { locking, done, daily, u, last }) {
  return `<div style="display:flex;align-items:center;gap:14px;padding:15px 18px;${last ? '' : `border-bottom:1px solid ${C.line}`}">
    <div style="width:26px;height:26px;border-radius:50%;flex:none;${done ? `background:${C.done};display:flex;align-items:center;justify-content:center` : `border:2.2px solid ${locking ? C.accent : '#c7c6cb'}`}">${done ? ICON.check(15) : ''}</div>
    <div style="flex:1;min-width:0">
      <div style="font:600 17px Inter;color:${done ? C.faint : C.ink};${done ? 'text-decoration:line-through' : ''};white-space:nowrap;overflow:hidden;text-overflow:ellipsis">${name}</div>
      ${daily ? `<div style="font:500 13px Inter;color:${C.faint};margin-top:2px">${u.everyDay}</div>` : ''}
    </div>
    ${locking ? `<div style="display:flex;align-items:center;gap:5px;padding:5px 10px;border-radius:12px;background:rgba(217,72,15,.1);color:${C.accent};font:700 12px Inter;flex:none">${ICON.lock(13, C.accent)}${cap(u.locking)}</div>` : ''}
  </div>`;
}

const Screens = {
  // The shield iOS shows over a locked app (always dark).
  shield: (u, d) => `
    <div style="position:absolute;inset:0;background:#0A0A0F;color:#fff">
      ${statusBar(true)}
      <div style="position:absolute;left:0;right:0;top:34%;display:flex;flex-direction:column;align-items:center;text-align:center;padding:0 40px">
        ${ICON.lock(92, C.shield, '#0A0A0F')}
        <div style="font:700 27px Inter;margin-top:26px;letter-spacing:-.3px">${u.shieldTitle}</div>
        <div style="font:400 17px/1.45 Inter;color:rgba(255,255,255,.62);margin-top:14px;max-width:420px">${fmt(u.shieldNextFmt, d.task1)}<br>${u.shieldHow}<br><br>
          <span style="display:inline-flex;gap:6px;align-items:center">${ICON.flame(17)} ${u.shieldStreak}</span></div>
      </div>
      <div style="position:absolute;left:50%;transform:translateX(-50%);width:calc(100% - 48px);max-width:420px;bottom:58px;height:56px;border-radius:16px;background:${C.shield};
        display:flex;align-items:center;justify-content:center;font:600 18px Inter">${u.shieldButton}</div>
    </div>`,

  today: (u, d, o = {}) => `
    <div style="position:absolute;inset:0;background:${C.page}">
      ${o.ipad ? '<div style="height:24px"></div>' : statusBar(false)}
      ${largeTitle(u.tabs[0])}
      <div style="margin:12px 16px 0;padding:14px 16px;border-radius:18px;background:${o.done ? 'rgba(4,120,87,.10)' : 'rgba(217,72,15,.10)'};display:flex;align-items:center;gap:12px">
        ${o.done ? `<div style="width:30px;height:30px;border-radius:50%;background:${C.done};display:flex;align-items:center;justify-content:center">${ICON.check(17)}</div>` : ICON.lock(30, C.accent)}
        <div style="font:700 16px Inter;color:${o.done ? C.done : C.accent}">${o.done ? u.unlockedSub : u.leftToUnlock}</div>
        <div style="margin-left:auto;display:flex">${[0, 1, 2].map(i => `<div style="margin-left:-8px;border:2px solid ${C.page};border-radius:9px">${appTile(i, 26)}</div>`).join('')}</div>
      </div>
      ${segmented(u.todos, u.dailies)}
      ${card([
        taskRow(d.task1, { locking: true, done: o.done, u }),
        taskRow(d.task2, { locking: true, done: o.done, u }),
        taskRow(d.task3, { daily: true, done: o.done, u }),
        taskRow(d.task4, { daily: true, u, last: true }),
      ].join(''), 'margin-top:14px')}
      ${o.ipad ? '' : tabBar(u, 0)}
      ${o.done ? `
        <div style="position:absolute;inset:0;background:rgba(244,243,240,.62)"></div>
        ${confetti()}
        <div style="position:absolute;left:50%;top:40%;transform:translate(-50%,-50%);width:300px;padding:30px 24px 28px;border-radius:30px;background:#fff;
            box-shadow:0 24px 60px rgba(0,0,0,.16);text-align:center">
          <div style="width:78px;height:78px;border-radius:50%;background:${C.done};margin:0 auto;display:flex;align-items:center;justify-content:center;box-shadow:0 0 0 10px rgba(4,120,87,.12)">${ICON.check(42)}</div>
          <div style="font:800 26px Inter;letter-spacing:-.4px;color:${C.ink};margin-top:20px">${u.unlockedTitle}</div>
          <div style="font:500 15px Inter;color:${C.sub};margin-top:6px">${u.unlockedSub}</div>
        </div>` : ''}
    </div>`,

  screenTime: (u, d, o = {}) => {
    const days = [3.1, 2.4, 3.6, 2.2, 1.8, 1.5, 1.2], max = 4;
    return `<div style="position:absolute;inset:0;background:${C.page}">
      ${o.ipad ? '<div style="height:24px"></div>' : statusBar(false)}
      ${largeTitle(u.screenTime)}
      ${segmented(u.screenToday, u.screenWeek)}
      ${card(`<div style="padding:20px 20px 16px">
          <div style="font:800 40px Inter;letter-spacing:-1px;color:${C.ink}">${d.total}</div>
          <div style="display:flex;align-items:flex-end;gap:10px;height:150px;margin-top:16px">
            ${days.map((h, i) => `<div style="flex:1;display:flex;flex-direction:column;align-items:center;gap:6px;height:100%;justify-content:flex-end">
              <div style="width:100%;height:${h / max * 120}px;border-radius:8px;background:${i === 6 ? C.accent : 'rgba(217,72,15,.28)'}"></div>
              <div style="font:600 12px Inter;color:${i === 6 ? C.accent : C.faint}">${d.weekdays[i]}</div></div>`).join('')}
          </div></div>`, 'margin-top:14px')}
      ${card(d.apps.map((a, i) => `<div style="display:flex;align-items:center;gap:14px;padding:13px 18px;${i < 3 ? `border-bottom:1px solid ${C.line}` : ''}">
          ${appTile(i, 34)}
          <div style="flex:1"><div style="font:600 16px Inter;color:${C.ink}">${a[0]}</div>
            <div style="height:6px;border-radius:3px;background:rgba(0,0,0,.06);margin-top:7px"><div style="height:100%;width:${a[2]}%;border-radius:3px;background:${C.accent}"></div></div></div>
          <div style="font:600 15px Inter;color:${C.sub}">${a[1]}</div></div>`).join(''), 'margin-top:14px')}
      ${o.ipad ? '' : tabBar(u, 2)}
    </div>`;
  },

  sleep: (u, d, o = {}) => `
    <div style="position:absolute;inset:0;background:${C.page}">
      ${o.ipad ? '<div style="height:24px"></div>' : statusBar(false)}
      ${largeTitle(u.tabs[3])}
      <div style="margin:14px 16px 0;height:230px;border-radius:26px;background:linear-gradient(160deg,#1c1530,#0b0908);position:relative;overflow:hidden">
        ${[[40, 40], [120, 70], [300, 30], [250, 110], [70, 150], [330, 160], [180, 40]].map(([x, y]) => `<div style="position:absolute;left:${x}px;top:${y}px;width:3px;height:3px;border-radius:50%;background:rgba(255,255,255,.7)"></div>`).join('')}
        <div style="position:absolute;right:34px;top:34px">${ICON.moon(70, '#FDE68A')}</div>
        <div style="position:absolute;left:22px;bottom:22px;color:#fff">
          <div style="font:800 26px Inter">${u.sleepTitle}</div>
          <div style="font:500 15px Inter;color:rgba(255,255,255,.7);margin-top:4px">${fmt(u.sleepOnFmt, d.bed, d.wake, 8)}</div></div>
      </div>
      ${card(`<div style="display:flex;padding:18px 8px">
          ${[[u.bedtime, d.bed, ICON.moon(20)], [u.wake, d.wake, `<svg width="20" height="20" viewBox="0 0 24 24"><circle cx="12" cy="12" r="5" fill="${C.accent}"/><g stroke="${C.accent}" stroke-width="2" stroke-linecap="round"><path d="M12 2v2M12 20v2M2 12h2M20 12h2M4.9 4.9l1.4 1.4M17.7 17.7l1.4 1.4M4.9 19.1l1.4-1.4M17.7 6.3l1.4-1.4"/></g></svg>`]]
            .map(([l, v, ic], i) => `<div style="flex:1;text-align:center;${i ? `border-left:1px solid ${C.line}` : ''}">
              <div style="display:flex;align-items:center;justify-content:center;gap:6px;font:600 14px Inter;color:${C.sub}">${ic}${l}</div>
              <div style="font:800 34px Inter;letter-spacing:-.5px;color:${C.ink};margin-top:6px">${v}</div></div>`).join('')}
        </div>`, 'margin-top:14px')}
      ${card(`<div style="display:flex;gap:14px;align-items:center;padding:16px 18px">
          <div style="display:flex">${[0, 1, 2].map(i => `<div style="margin-left:${i ? -10 : 0}px;border:2px solid #fff;border-radius:9px">${appTile(i, 30)}</div>`).join('')}</div>
          <div style="flex:1;font:500 14px/1.35 Inter;color:${C.sub}">${u.sleepBody.split('. ')[0].replace(/\.$/, '')}.</div></div>`, 'margin-top:14px')}
      ${o.ipad ? '' : tabBar(u, 3)}
    </div>`,

  streak: (u, d, o = {}) => {
    const done = [3, 2, 4, 3, 2, 1, 3];
    return `<div style="position:absolute;inset:0;background:${C.page}">
      ${o.ipad ? '<div style="height:24px"></div>' : statusBar(false)}
      ${largeTitle(u.stats)}
      ${card(`<div style="padding:22px 18px 4px">
          <div style="display:flex;align-items:flex-end;gap:10px;height:140px">
            ${done.map((n, i) => `<div style="flex:1;display:flex;flex-direction:column;align-items:center;justify-content:flex-end;height:100%;gap:8px">
              <div style="width:100%;height:${n * 26}px;border-radius:9px;background:${i === 6 ? C.accent : 'rgba(4,120,87,.75)'}"></div>
              <div style="font:600 12px Inter;color:${i === 6 ? C.accent : C.faint}">${d.weekdays[i]}</div></div>`).join('')}
          </div></div>
          <div style="display:flex;padding:18px 6px;border-top:1px solid ${C.line};margin-top:14px">
            ${[[`<div style="width:20px;height:20px;border-radius:50%;background:${C.done};display:flex;align-items:center;justify-content:center">${ICON.check(12)}</div>`, '18', u.doneWeek],
               [ICON.flame(22), '12', u.bestStreak], [ICON.lock(20), '6<span style="font-size:15px;color:' + C.faint + '">/7</span>', u.activeDays]]
              .map(([ic, v, l]) => `<div style="flex:1;text-align:center"><div style="display:flex;align-items:center;justify-content:center;gap:6px;font:800 26px Inter;color:${C.ink}">${ic}${v}</div>
                <div style="font:500 13px Inter;color:${C.sub};margin-top:4px">${l}</div></div>`).join('')}
          </div>
          <div style="display:flex;align-items:center;gap:14px;padding:16px 18px;border-top:1px solid ${C.line}">
            ${ICON.snow(28)}<div style="flex:1"><div style="font:600 17px Inter;color:${C.ink}">${u.freezes}</div>
            <div style="font:500 14px Inter;color:${C.sub};margin-top:2px">${u.freezesSub}</div></div>
            <div style="font:600 20px Inter;color:${C.faint}">2 / 3</div></div>`, 'margin-top:16px')}
      ${o.ipad ? '' : tabBar(u, 2)}
    </div>`;
  },

  // The privacy card from the first run (dark, like the first run).
  privacy: (u) => `
    <div style="position:absolute;inset:0;background:${C.house};color:#fff">
      ${statusBar(true)}
      <div style="position:absolute;left:0;right:0;top:20%;display:flex;flex-direction:column;align-items:center;padding:0 28px">
        <div style="width:120px;height:120px;border-radius:36px;background:radial-gradient(circle at 50% 40%,rgba(255,107,53,.35),rgba(255,107,53,.05));display:flex;align-items:center;justify-content:center">${ICON.lock(74, C.accentBright, C.house)}</div>
        <div style="font:800 28px Inter;letter-spacing:-.4px;margin-top:26px;text-align:center">${u.privacyTitle}</div>
        <div style="margin-top:26px;width:100%;max-width:440px;border-radius:22px;background:#1C1917;padding:6px 18px">
          ${u.privacy.map((p, i) => `<div style="display:flex;gap:14px;align-items:flex-start;padding:15px 0;${i < 2 ? 'border-bottom:1px solid rgba(255,255,255,.08)' : ''}">
            <div style="width:24px;height:24px;border-radius:50%;background:rgba(52,211,153,.16);display:flex;align-items:center;justify-content:center;flex:none;margin-top:1px">${ICON.check(14, C.doneBright)}</div>
            <div style="font:500 16px/1.4 Inter;color:rgba(255,255,255,.86)">${p}</div></div>`).join('')}
        </div>
      </div>
    </div>`,
};

function confetti() {
  const cols = ['#FF6B35', '#34D399', '#FBBF24', '#38BDF8', '#F472B6'];
  let s = '', seed = 7;
  const r = () => (seed = (seed * 9301 + 49297) % 233280) / 233280;
  for (let i = 0; i < 46; i++) s += `<div style="position:absolute;left:${r() * 100}%;top:${r() * 62}%;width:${6 + r() * 6}px;height:${10 + r() * 8}px;border-radius:2px;background:${cols[i % 5]};transform:rotate(${r() * 180}deg);opacity:.9"></div>`;
  return s;
}

// iPad: a sidebar with the five tabs beside the screen's content.
function ipadScreen(name, u, d, sel) {
  if (name === 'shield' || name === 'privacy') return Screens[name](u, d);
  return `<div style="position:absolute;inset:0;background:${C.page}">
    <div style="position:absolute;left:0;top:0;bottom:0;width:250px;background:#ECEAE6;border-right:1px solid ${C.line}">
      ${statusBar(false)}
      <div style="font:800 28px Inter;color:${C.ink};padding:16px 22px 12px">Steadlock</div>
      ${u.tabs.map((n, i) => `<div style="margin:2px 12px;padding:12px 14px;border-radius:12px;display:flex;align-items:center;gap:12px;font:600 17px Inter;
          background:${i === sel ? 'rgba(217,72,15,.12)' : 'none'};color:${i === sel ? C.accent : C.ink}">${ICON[TAB_ICONS[i]](24, i === sel ? C.accent : C.sub)}${n}</div>`).join('')}
    </div>
    <div style="position:absolute;left:250px;right:0;top:30px;bottom:0;padding:0 36px">
      <div style="position:relative;height:100%">${Screens[name](u, d, { ipad: true, done: d.doneFlag })}</div>
    </div></div>`;
}

// A soft frame: rounded screen, a thin dark bezel, a gentle shadow. No metal, no buttons.
function softDevice(inner, { width, ptW, ptH, radius, island }) {
  const k = width / ptW, h = ptH * k, pad = Math.max(7, width * .03), r = radius * k;
  return `<div style="width:${width + pad * 2}px;height:${h + pad * 2}px;border-radius:${r + pad}px;background:#1b1a1f;padding:${pad}px;box-sizing:border-box;
      box-shadow:0 0 0 1px rgba(0,0,0,.08),0 30px 60px rgba(0,0,0,.22)">
      <div style="width:${width}px;height:${h}px;border-radius:${r}px;overflow:hidden;position:relative">
        <div style="width:${ptW}px;height:${ptH}px;transform:scale(${k});transform-origin:0 0;position:absolute;left:0;top:0;font-family:Inter">
          ${inner}
          ${island ? '<div style="position:absolute;left:50%;top:11px;width:124px;height:36px;margin-left:-62px;border-radius:20px;background:#000"></div>' : ''}
        </div></div></div>`;
}

// Shrinks a box's font size until it fits its width and height.
function fit(el, maxW, maxH) {
  let fs = parseFloat(getComputedStyle(el).fontSize);
  while ((el.scrollWidth > maxW + 1 || (maxH && el.scrollHeight > maxH + 1)) && fs > 8) { fs -= 1; el.style.fontSize = fs + 'px'; }
}
