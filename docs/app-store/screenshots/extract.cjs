// Pulls the in-app texts the screenshots show from the app's String Catalogs, per locale.
const fs = require('fs');
const app = JSON.parse(require('fs').readFileSync(__dirname + '/../../../ios/App/App/Localizable.xcstrings', 'utf8')).strings, shield = JSON.parse(require('fs').readFileSync(__dirname + '/../../../ios/App/ShieldConfig/Localizable.xcstrings', 'utf8')).strings;
const LANGS = ['en', 'tr', 'de', 'es', 'fr'];
const get = (cat, key, lang, n) => {
  const l = cat[key]?.localizations?.[lang] ?? cat[key]?.localizations?.en;
  if (!l) throw new Error('missing ' + key);
  if (l.stringUnit) return l.stringUnit.value;
  const p = l.variations.plural; return (n === 1 && p.one ? p.one : p.other).stringUnit.value;
};
const fill = (s, ...a) => { let i = 0; return s.replace(/%(\d)\$(@|lld)|%(@|lld)/g, (m, pos) => String(a[pos ? pos - 1 : i++])); };
const out = {};
for (const L of LANGS) {
  const A = (k, ...a) => fill(get(app, k, L), ...a), S = (k, n, ...a) => fill(get(shield, k, L, n), ...a);
  out[L] = {
    shieldTitle: S('shield.tasks.title', 2, 2), shieldNextFmt: get(shield, 'shield.tasks.next', L),
    shieldHow: S('shield.tasks.how', 0, 'Steadlock'), shieldStreak: S('shield.streak', 12, 12).replace(/^🔥\s*/, ''),
    shieldButton: S('shield.button.close'),
    tabs: ['shell.tab.today', 'shell.tab.blocks', 'shell.tab.stats', 'shell.tab.sleep', 'shell.tab.profile'].map(k => A(k)),
    todos: A('shell.tab.tasks'), dailies: A('shell.tab.dailies'), locking: A('tasks.row.locking'), everyDay: A('every.day'),
    leftToUnlock: A('tasks.header.left_to_unlock', 2), unlockedTitle: A('shell.celebration.title'), unlockedSub: A('shell.celebration.subtitle'),
    freezes: A('streak.freezes'), freezesSub: A('automatically.rescues.a.missed.day'),
    doneWeek: A('stats.weekly.done'), bestStreak: A('stats.weekly.best_streak'), activeDays: A('stats.weekly.active_days'),
    stats: A('tabs.stats.title'), screenTime: A('screentime.title'), screenToday: A('screentime.today'), screenWeek: A('screentime.week'),
    sleepTitle: A('engage.sleep.title'), sleepOnFmt: get(app, 'engage.sleep.on', L), bedtime: A('engage.sleep.bedtime'), wake: A('engage.sleep.wake'),
    sleepBody: A('onboarding.sleep.body'), turnOff: A('engage.sleep.turn_off'),
    privacyTitle: A('onboarding.privacy.title'), privacy: ['device', 'unseen', 'revoke'].map(k => A('onboarding.privacy.' + k)),
  };
}
fs.writeFileSync(__dirname + '/ui.js', 'const UI = ' + JSON.stringify(out, null, 1) + ';\n');
console.log(JSON.stringify(out.tr, null, 1).slice(0, 1500));
