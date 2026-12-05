import { DISMISS_REASONS, DISMISS_REASON_COPY, type DismissAnswer } from '../lib/dismissReason';

interface Props {
  onAnswer: (answer: DismissAnswer) => void;
}

/**
 * One optional question after the paywall was closed without buying
 * (P1-17): a fixed list of answers and a Skip of the same weight. Tapping
 * outside the sheet is a skip too. No free text, ever.
 */
export default function DismissReasonSheet({ onAnswer }: Props) {
  const copy = DISMISS_REASON_COPY;
  return (
    <div
      className="fixed inset-0 z-[56] flex items-end justify-center bg-black/60 animate-slide-up"
      onClick={() => onAnswer('skipped')}
      data-testid="dismiss-reason-sheet"
    >
      <div
        className="w-full max-w-md bg-[#141417] rounded-t-3xl p-6 border-t border-white/10"
        style={{ paddingBottom: 'max(env(safe-area-inset-bottom), 24px)' }}
        onClick={e => e.stopPropagation()}
        role="dialog"
        aria-modal="true"
        aria-labelledby="dismiss-reason-title"
      >
        <h2 id="dismiss-reason-title" className="text-lg font-bold text-white mb-1.5">{copy.title}</h2>
        <p className="text-sm text-white/50 leading-relaxed mb-5">{copy.body}</p>
        <div className="space-y-2">
          {DISMISS_REASONS.map(reason => (
            <button
              key={reason}
              onClick={() => onAnswer(reason)}
              data-reason={reason}
              className="w-full text-left py-3 px-4 rounded-xl bg-white/5 border border-white/10 text-white/80 text-sm font-medium active:scale-[0.98] transition-transform"
            >
              {copy.choices[reason]}
            </button>
          ))}
        </div>
        <button
          onClick={() => onAnswer('skipped')}
          className="w-full mt-3 py-3 rounded-xl text-white/50 text-sm font-semibold"
        >
          {copy.skip}
        </button>
      </div>
    </div>
  );
}
