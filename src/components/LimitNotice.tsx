import { msg } from '../lib/i18n';
import { ShieldAlert } from 'lucide-react';

interface Props {
  /** Which free limit, in a sentence. */
  text: string;
  withoutLockingLabel: string;
  onWithoutLocking: () => void;
  onSeePremium: () => void;
}

/**
 * A free limit explained in place, without the paywall. Shown when the
 * paywall was just dismissed for this limit and the throttle holds it back
 * (src/lib/paywallTiming.ts): the user still gets both ways forward.
 */
export default function LimitNotice({ text, withoutLockingLabel, onWithoutLocking, onSeePremium }: Props) {
  return (
    <div role="status" className="rounded-xl border border-amber-500/25 bg-amber-500/[0.07] p-3 space-y-2.5 animate-slide-up">
      <div className="flex items-start gap-2">
        <ShieldAlert className="w-4 h-4 text-amber-400 flex-shrink-0 mt-0.5" aria-hidden="true" />
        <p className="text-xs text-white/70 leading-relaxed">{text}</p>
      </div>
      <div className="flex gap-2">
        <button
          onClick={onWithoutLocking}
          className="flex-1 py-2 rounded-lg bg-white/10 text-white text-xs font-semibold active:scale-95 transition-transform"
        >
          {withoutLockingLabel}
        </button>
        <button
          onClick={onSeePremium}
          className="flex-1 py-2 rounded-lg bg-[#FF6B35]/15 border border-[#FF6B35]/30 text-[#FF6B35] text-xs font-semibold active:scale-95 transition-transform"
        >{msg('see.premium')}</button>
      </div>
    </div>
  );
}
