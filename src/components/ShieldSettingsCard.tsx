import { msg } from '../lib/i18n';
import { useEffect, useState } from 'react';
import { Lock, Check, Sparkles } from 'lucide-react';
import type { ShieldSettingsController } from '../hooks/useShieldSettings';
import { hasPremiumExtras } from '../lib/premiumExtras';
import {
  SHIELD_THEMES,
  SHIELD_MESSAGE_MAX,
  DEFAULT_SHIELD_THEME_ID,
  shieldThemeById,
  canUseShieldTheme,
  canSetShieldMessage,
  normalizeShieldMessage,
} from '../lib/shieldThemes';

interface Props {
  shield: ShieldSettingsController;
  isPremium: boolean;
  onShowPaywall: () => void;
}

/**
 * Settings for the block screen (the Screen Time shield): a preview, the
 * color themes and a custom message. Both are Premium extras (D4); free users
 * see the default and are offered Premium when they reach for one.
 *
 * The preview approximates the real shield, which is drawn by the
 * ShieldConfig extension from the App Group snapshot.
 */
export default function ShieldSettingsCard({ shield, isPremium, onShowPaywall }: Props) {
  const extras = hasPremiumExtras(isPremium);
  const canMessage = canSetShieldMessage(isPremium);
  // Free users see (and get) the default, whatever an old subscription saved.
  const activeThemeId = canUseShieldTheme(shield.prefs.theme, isPremium) ? shield.prefs.theme : DEFAULT_SHIELD_THEME_ID;
  const savedMessage = canMessage ? shield.prefs.message : '';
  const theme = shieldThemeById(activeThemeId);

  const [draft, setDraft] = useState(savedMessage);
  // Follow the saved value when it changes underneath (hydration, purchase).
  useEffect(() => { setDraft(savedMessage); }, [savedMessage]);
  const dirty = normalizeShieldMessage(draft) !== savedMessage;

  const saveMessage = () => {
    if (!canMessage || !dirty) return;
    shield.setMessage(draft);
  };

  const pickTheme = (id: string) => {
    if (!canUseShieldTheme(id, isPremium)) {
      onShowPaywall();
      return;
    }
    if (id !== activeThemeId) shield.setTheme(id);
  };

  const previewLine = (canMessage ? normalizeShieldMessage(draft) : '') || msg('a.new.line.every.day');

  return (
    <div className="rounded-2xl border border-white/[0.07] bg-[#141417] p-4 space-y-4">
      {/* Preview */}
      <div
        role="img"
        aria-label={msg('block.screen.preview.theme', { name: theme.name })}
        data-testid="shield-preview"
        data-theme={theme.id}
        className="rounded-xl px-4 py-5 text-center border border-white/[0.06]"
        style={{ background: theme.background }}
      >
        <Lock className="w-8 h-8 mx-auto mb-2" style={{ color: theme.accent }} aria-hidden />
        <p className="text-white font-semibold text-sm">{msg('2.locking.items.left')}</p>
        <p className="text-white/60 text-xs mt-1">{msg('next.up.brush.teeth')}</p>
        <p className="text-white/60 text-xs mt-2 italic break-words" data-testid="shield-preview-line">{previewLine}</p>
        <div
          className="mt-3 rounded-lg py-2 text-xs font-semibold"
          style={{ background: theme.accent, color: theme.buttonText }}
        >{msg('close.app')}</div>
      </div>

      {/* Color themes */}
      <div>
        <div className="flex items-center justify-between mb-2">
          <p className="text-sm font-semibold text-white">{msg('color')}</p>
          {!extras && <PremiumBadge />}
        </div>
        <div role="radiogroup" aria-label={msg('block.screen.color')} className="flex gap-2">
          {SHIELD_THEMES.map(t => {
            const selected = t.id === activeThemeId;
            const locked = !canUseShieldTheme(t.id, isPremium);
            return (
              <button
                key={t.id}
                role="radio"
                aria-checked={selected}
                aria-label={locked ? msg('premium', { name: t.name }) : t.name}
                onClick={() => pickTheme(t.id)}
                className={`flex-1 flex flex-col items-center gap-1 rounded-xl py-2 border transition-colors ${
                  selected ? 'border-white/40 bg-white/[0.06]' : 'border-white/[0.07]'
                }`}
              >
                <span
                  className="w-8 h-8 rounded-full flex items-center justify-center border border-white/10"
                  style={{ background: t.background }}
                >
                  <span className="w-4 h-4 rounded-full flex items-center justify-center" style={{ background: t.accent }}>
                    {selected && <Check className="w-3 h-3" style={{ color: t.buttonText }} aria-hidden />}
                  </span>
                </span>
                <span className="text-[10px] font-medium text-white/50 flex items-center gap-0.5">
                  {t.name}
                  {locked && <Lock className="w-2.5 h-2.5" aria-hidden />}
                </span>
              </button>
            );
          })}
        </div>
      </div>

      {/* Custom message */}
      <div>
        <div className="flex items-center justify-between mb-2">
          <p className="text-sm font-semibold text-white">{msg('your.message')}</p>
          {!canMessage && <PremiumBadge />}
        </div>
        {canMessage ? (
          <>
            <div className="flex gap-2">
              <input
                type="text"
                value={draft}
                maxLength={SHIELD_MESSAGE_MAX}
                onChange={e => setDraft(e.target.value)}
                onBlur={saveMessage}
                onKeyDown={e => { if (e.key === 'Enter') { saveMessage(); (e.target as HTMLInputElement).blur(); } }}
                placeholder={msg('shown.instead.of.the.daily.line')}
                aria-label={msg('block.screen.message')}
                className="flex-1 min-w-0 bg-white/5 border border-white/10 rounded-xl px-3 py-2.5 text-white placeholder-white/25 text-sm font-medium outline-none"
              />
              {dirty && (
                <button
                  // Keep focus in the field, so its blur doesn't save a second time.
                  onMouseDown={e => e.preventDefault()}
                  onClick={saveMessage}
                  className="px-3 rounded-xl text-xs font-semibold text-white bg-[#FF6B35]"
                >{msg('save')}</button>
              )}
            </div>
            <div className="flex items-center justify-between mt-1.5 px-1">
              <p className="text-[10px] text-white/30">{msg('leave.empty.for.a.new.line.every')}</p>
              <p className="text-[10px] text-white/30">{Array.from(draft).length}/{SHIELD_MESSAGE_MAX}</p>
            </div>
          </>
        ) : (
          <button
            onClick={onShowPaywall}
            aria-label={msg('write.your.own.block.screen.message.premium')}
            className="w-full text-left bg-white/5 border border-white/10 rounded-xl px-3 py-2.5 text-white/30 text-sm font-medium"
          >{msg('write.your.own.message')}</button>
        )}
      </div>
    </div>
  );
}

function PremiumBadge() {
  return (
    <span className="flex items-center gap-1 text-[10px] font-bold text-[#FF6B35] bg-[#FF6B35]/10 px-1.5 py-0.5 rounded uppercase tracking-wider">
      <Sparkles className="w-3 h-3" aria-hidden />{msg('premium.2')}</span>
  );
}
