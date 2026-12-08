import { getDeviceLanguageTag, msg, weekdayLabels } from '../lib/i18n';
import { useState, type ReactNode } from 'react';
import { PlayCircle, Bell, Download, Upload, Loader2, ShieldCheck, Flame, CheckCircle2, CalendarDays, Cloud, Sparkles, ChevronRight } from 'lucide-react';
import type { NotificationsController } from '../hooks/useNotifications';
import type { Store } from '../hooks/useStore';
import type { MonetizationState } from '../hooks/useMonetization';
import type { ShieldSettingsController } from '../hooks/useShieldSettings';
import ShieldSettingsCard from './ShieldSettingsCard';
import { shareBackup, pickAndRestoreBackup } from '../lib/backup';
import { reloadApp } from '../lib/pageSession';
import { openExternal, PRIVACY_POLICY_URL, TERMS_OF_USE_URL, MANAGE_SUBSCRIPTION_URL } from '../lib/links';
import { APP_DISPLAY_NAME, PREMIUM_DISPLAY_NAME } from '../lib/appName';
import { barHeightPercent } from '../lib/statsView';
import pkgJson from '../../package.json';

interface Props {
  store: Store;
  notif: NotificationsController;
  monetization: MonetizationState;
  shield: ShieldSettingsController;
  onShowIntro: () => void;
  onShowPaywall: () => void;
  /** On a device (P2-06b): opens the native weekly report from the "This Week" card. Absent in the browser build, where the card is not a button. */
  onOpenWeeklyReport?: () => void;
}

const DAY_LETTERS = weekdayLabels('narrow');

/**
 * Last-7-days completions bar chart + headline numbers. On a device the card
 * is the way to the native weekly report (P2-06b), which shows the same
 * numbers and the week's block screens; in the browser build it stays a card.
 */
function WeeklyStatsCard({ store, onOpen }: { store: Store; onOpen?: () => void }) {
  const stats = store.getWeeklyStats();
  const max = Math.max(1, ...stats.days.map(d => d.total));

  // Phrasing content only (spans), so the same markup is valid inside the button below: a <button> may wrap no <div> or <p> (review 6215913513, finding 7). The classes give the spans the display their div and p had; the look is the same in both containers.
  const content = (
    <>
      <span className="flex items-end gap-2 h-24" role="img" aria-label={msg('completions.per.day.this.week', { value: stats.days.map(d => d.total).join(', ') })}>
        {stats.days.map(d => {
          const isToday = d.date === store.today;
          const weekday = new Date(d.date + 'T00:00:00').getDay();
          return (
            <span key={d.date} className="flex-1 flex flex-col items-center gap-1.5 h-full justify-end">
              {d.total > 0 && (
                <span className={`text-[9px] font-bold ${isToday ? 'text-[#FF6B35]' : 'text-white/40'}`}>{d.total}</span>
              )}
              <span
                className="block w-full rounded-md transition-all duration-500"
                style={{
                  height: d.total === 0 ? '3px' : `${barHeightPercent(d.total, max)}%`,
                  background: d.total === 0
                    ? 'rgba(255,255,255,0.08)'
                    : isToday
                      ? 'linear-gradient(180deg, #FF6B35, #FBBF24)'
                      : 'rgba(255,107,53,0.45)',
                }}
              />
              <span className={`text-[9px] font-semibold ${isToday ? 'text-[#FF6B35]' : 'text-white/25'}`}>
                {DAY_LETTERS[weekday]}
              </span>
            </span>
          );
        })}
      </span>

      <span className="grid grid-cols-3 gap-2 mt-4 pt-3 border-t border-white/5">
        <span className="block text-center">
          <span className="flex items-center justify-center gap-1">
            <CheckCircle2 className="w-3.5 h-3.5 text-green-400" />
            <span className="text-lg font-bold text-white">{stats.totalCompletions}</span>
          </span>
          <span className="block text-[10px] text-white/30 font-medium mt-0.5">{msg('done.this.week')}</span>
        </span>
        <span className="block text-center">
          <span className="flex items-center justify-center gap-1">
            <Flame className="w-3.5 h-3.5 text-orange-400" />
            <span className="text-lg font-bold text-white">{stats.bestStreak}</span>
          </span>
          <span className="block text-[10px] text-white/30 font-medium mt-0.5">{msg('best.streak.2')}</span>
        </span>
        <span className="block text-center">
          <span className="flex items-center justify-center gap-1">
            <CalendarDays className="w-3.5 h-3.5 text-sky-400" />
            <span className="text-lg font-bold text-white">{stats.activeDays}<span className="text-white/30 text-xs font-semibold">/7</span></span>
          </span>
          <span className="block text-[10px] text-white/30 font-medium mt-0.5">{msg('active.days')}</span>
        </span>
      </span>
    </>
  );

  if (!onOpen) return <div className="rounded-2xl border border-white/[0.07] bg-[#141417] p-4">{content}</div>;
  return (
    <button
      type="button"
      onClick={onOpen}
      aria-label={msg('weekly.report.open')}
      className="w-full text-left rounded-2xl border border-white/[0.07] bg-[#141417] p-4 active:scale-[0.98] transition-transform"
    >
      {content}
    </button>
  );
}

function SectionLabel({ children }: { children: ReactNode }) {
  return (
    <p className="text-[10px] font-semibold text-white/30 uppercase tracking-wider px-1 pt-3 pb-1 first:pt-0">
      {children}
    </p>
  );
}

function RowIcon({ children }: { children: ReactNode }) {
  return (
    <div className="w-10 h-10 rounded-xl bg-[#FF6B35]/15 border border-[#FF6B35]/25 flex items-center justify-center flex-shrink-0">
      {children}
    </div>
  );
}

function Row({
  icon, title, subtitle, onClick, busy, disabled, label,
}: {
  icon: ReactNode; title: string; subtitle: string; onClick: () => void; busy?: boolean; disabled?: boolean; label?: string;
}) {
  return (
    <button
      onClick={onClick}
      disabled={disabled || busy}
      aria-label={label ?? title}
      className="w-full flex items-center gap-3 bg-[#141417] border border-white/[0.07] rounded-2xl p-4 text-left disabled:opacity-40 active:scale-[0.98] transition-transform"
    >
      <RowIcon>{icon}</RowIcon>
      <div className="flex-1 min-w-0">
        <p className="text-sm font-semibold text-white">{title}</p>
        <p className="text-xs text-white/40 mt-0.5">{subtitle}</p>
      </div>
      {busy && <Loader2 className="w-4 h-4 text-white/40 animate-spin flex-shrink-0" />}
    </button>
  );
}

function ToggleRow({
  icon, title, subtitle, checked, onChange, disabled,
}: {
  icon: ReactNode; title: string; subtitle: string; checked: boolean; onChange: (v: boolean) => void; disabled?: boolean;
}) {
  return (
    <div className="w-full flex items-center gap-3 bg-[#141417] border border-white/[0.07] rounded-2xl p-4">
      <RowIcon>{icon}</RowIcon>
      <div className="flex-1 min-w-0">
        <p className="text-sm font-semibold text-white">{title}</p>
        <p className="text-xs text-white/40 mt-0.5">{subtitle}</p>
      </div>
      <button
        onClick={() => onChange(!checked)}
        disabled={disabled}
        role="switch"
        aria-checked={checked}
        aria-label={title}
        className={`relative w-12 h-7 rounded-full transition-colors flex-shrink-0 disabled:opacity-30 ${checked ? 'bg-[#FF6B35]' : 'bg-white/15'}`}
      >
        <span className={`absolute top-1 w-5 h-5 rounded-full bg-white transition-all ${checked ? 'left-6' : 'left-1'}`} />
      </button>
    </div>
  );
}

export default function SettingsView({ store, notif, monetization, shield, onShowIntro, onShowPaywall, onOpenWeeklyReport }: Props) {
  const [busy, setBusy] = useState<'export' | 'import' | null>(null);
  const [message, setMessage] = useState<string | null>(null);

  const handleExport = async () => {
    setBusy('export');
    setMessage(null);
    try {
      await shareBackup();
    } catch {
      setMessage(msg('could.not.export.your.data.try.again'));
    } finally {
      setBusy(null);
    }
  };

  const handleImport = async () => {
    if (!window.confirm(msg('importing.a.backup.replaces.all.current.tasks'))) return;
    setBusy('import');
    setMessage(null);
    try {
      await pickAndRestoreBackup();
      await reloadApp('backup_import');
    } catch (e) {
      setMessage(e instanceof Error ? e.message : msg('could.not.import.that.file'));
      setBusy(null);
    }
  };

  const notifSubtitle = !notif.isNative
    ? msg('available.in.the.iphone.app')
    : notif.permission === 'denied'
      ? msg('blocked.enable.in.settings.notifications')
      : notif.enabled
        ? msg('heads.up.before.timed.lockouts.and.a')
        : msg('off');

  return (
    <div className="flex flex-col pb-6">
      <div className="px-5 pb-4" style={{ paddingTop: 'max(env(safe-area-inset-top), 56px)' }}>
        <h1 className="text-3xl font-bold text-white mb-1">{msg('nav.settings')}</h1>
        <p className="text-white/30 text-sm">{msg('settings.data.ownership')}</p>
      </div>

      <div className="px-4 space-y-2">
        {/* Premium, reachable without first hitting a limit. */}
        <SectionLabel>{msg('subscription')}</SectionLabel>
        {monetization.tier === 'premium' ? (
          <div className="rounded-2xl border border-[#FF6B35]/25 bg-[#FF6B35]/[0.06] p-4">
            <div className="flex items-center gap-3">
              <RowIcon><Sparkles className="w-5 h-5 text-[#FF6B35]" /></RowIcon>
              <div className="flex-1 min-w-0">
                <p className="text-sm font-semibold text-white">{PREMIUM_DISPLAY_NAME}</p>
                <p className="text-xs text-white/40 mt-0.5">{msg('active.unlimited.locking.tasks.and.routines')}</p>
              </div>
            </div>
            <button
              onClick={() => openExternal(MANAGE_SUBSCRIPTION_URL)}
              className="mt-3 w-full text-center text-xs font-semibold text-white/40 hover:text-white/70 py-2 rounded-xl border border-white/10"
            >{msg('manage.subscription')}</button>
          </div>
        ) : (
          <button
            onClick={onShowPaywall}
            aria-label={msg('upgrade.to', { premiumName: PREMIUM_DISPLAY_NAME })}
            className="w-full rounded-2xl p-4 text-left active:scale-[0.98] transition-transform bg-gradient-to-br from-[#FF6B35] to-orange-500 shadow-[0_8px_24px_rgba(255,107,53,0.25)]"
          >
            <div className="flex items-center gap-3">
              <div className="w-9 h-9 rounded-xl bg-white/20 flex items-center justify-center flex-shrink-0">
                <Sparkles className="w-5 h-5 text-white" />
              </div>
              <div className="flex-1 min-w-0">
                <p className="text-sm font-bold text-white">{msg('upgrade.to.premium')}</p>
                <p className="text-xs text-white/80 mt-0.5">{msg('unlimited.locking.to.dos.and.dailies.plus')}</p>
              </div>
              <ChevronRight className="w-5 h-5 text-white/70 flex-shrink-0" />
            </div>
          </button>
        )}

        <SectionLabel>{msg('this.week')}</SectionLabel>
        <WeeklyStatsCard store={store} onOpen={onOpenWeeklyReport} />

        <SectionLabel>{msg('streak.insurance')}</SectionLabel>
        <div className="rounded-2xl border border-white/[0.07] bg-[#141417] p-4 flex items-center justify-between">
          <div className="flex items-center gap-3">
            <RowIcon><Flame className="w-5 h-5 text-orange-400" /></RowIcon>
            <div>
              <p className="text-sm font-semibold text-white">{msg('streak.freezes')}</p>
              <p className="text-xs text-white/40 mt-0.5">{msg('automatically.rescues.a.missed.day')}</p>
            </div>
          </div>
          <div className="text-right">
            <p className="text-sm font-bold text-white">
              {Math.max(0, (monetization.tier === 'premium' ? 3 : 1) - store.freezesUsed)}
              <span className="text-white/40 font-medium"> / {monetization.tier === 'premium' ? 3 : 1}</span>
            </p>
            <p className="text-[10px] text-white/40 mt-0.5 uppercase tracking-wider">{msg('remaining')}</p>
          </div>
        </div>

        <SectionLabel>{msg('block.screen')}</SectionLabel>
        <ShieldSettingsCard shield={shield} isPremium={monetization.isPremium} onShowPaywall={onShowPaywall} />

        <SectionLabel>{msg('getting.started')}</SectionLabel>
        <Row
          icon={<PlayCircle className="w-5 h-5 text-[#FF6B35]" />}
          title={msg('replay.the.intro')}
          subtitle={msg('see.the.welcome.walkthrough.again')}
          label={msg('replay.the.intro')}
          onClick={onShowIntro}
        />

        <SectionLabel>{msg('notifications')}</SectionLabel>
        <ToggleRow
          icon={<Bell className="w-5 h-5 text-[#FF6B35]" />}
          title={msg('reminders')}
          subtitle={notifSubtitle}
          checked={notif.enabled}
          disabled={!notif.isNative || notif.permission === 'denied'}
          onChange={notif.setEnabled}
        />

        <SectionLabel>{msg('backup')}</SectionLabel>
        
        {/* Auto Backup Info */}
        <div className="rounded-2xl border border-white/[0.07] bg-[#141417] p-4 flex items-center gap-3 mb-2">
          <RowIcon><Cloud className="w-5 h-5 text-sky-400" /></RowIcon>
          <div className="flex-1 min-w-0">
            <p className="text-sm font-semibold text-white">{msg('auto.backup')}</p>
            <p className="text-xs text-white/40 mt-0.5 truncate">
              {!notif.isNative
                ? msg('runs.automatically.in.the.iphone.app')
                : store.lastBackup
                  ? msg('last.saved', { value: new Date(store.lastBackup).toLocaleString(getDeviceLanguageTag(), { dateStyle: 'short', timeStyle: 'short' }) })
                  : msg('waiting.for.first.save')}
            </p>
          </div>
          <div className="text-[10px] font-bold text-sky-400 bg-sky-500/10 px-1.5 py-0.5 rounded uppercase tracking-wider">{msg('icloud')}</div>
        </div>

        <Row
          icon={<Download className="w-5 h-5 text-[#FF6B35]" />}
          title={msg('export.data')}
          subtitle={msg('save.a.json.backup.of.everything')}
          onClick={handleExport}
          busy={busy === 'export'}
        />
        <Row
          icon={<Upload className="w-5 h-5 text-[#FF6B35]" />}
          title={msg('import.data')}
          subtitle={msg('restore.tasks.dailies.and.habits.from.a')}
          onClick={handleImport}
          busy={busy === 'import'}
        />
        {message && <p className="text-xs text-red-400 px-2">{message}</p>}

        <SectionLabel>{msg('about')}</SectionLabel>
        <div className="rounded-2xl border border-white/[0.06] bg-white/[0.02] p-4">
          <div className="flex items-center gap-2 mb-2">
            <ShieldCheck className="w-4 h-4 text-green-400 flex-shrink-0" />
            <p className="text-xs font-semibold text-white/70">{msg('your.data.stays.on.this.device')}</p>
          </div>
          {/* Keep the disclosure in sync with PRIVACY.md. */}
          <p className="text-xs text-white/40 leading-relaxed">{msg('tasks.dailies.habits.and.streaks.are.stored')}</p>
          <p className="text-xs text-white/40 leading-relaxed mt-2">{msg('privacy.usage.events', { appName: APP_DISPLAY_NAME })}</p>
        </div>

        <div className="flex items-center justify-center gap-4 pt-2">
          <button
            onClick={() => openExternal(PRIVACY_POLICY_URL)}
            className="text-xs font-semibold text-white/40 hover:text-white/60 underline py-3 px-2"
          >{msg('privacy.policy')}</button>
          <button
            onClick={() => openExternal(TERMS_OF_USE_URL)}
            className="text-xs font-semibold text-white/40 hover:text-white/60 underline py-3 px-2"
          >{msg('terms.of.use')}</button>
        </div>

        <div className="flex items-center justify-between px-2 py-3 text-xs text-white/25">
          <span>{APP_DISPLAY_NAME}</span>
          <span>{msg('v', { version: pkgJson.version })}</span>
        </div>
      </div>
    </div>
  );
}
