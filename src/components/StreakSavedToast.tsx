import { useEffect, useRef } from 'react';
import { Snowflake } from 'lucide-react';

interface Props {
  title: string;
  body: string;
  onDismiss: () => void;
  durationMs?: number;
}

/** How long the "streak saved" note stays up before it goes away on its own. */
export const STREAK_SAVED_TOAST_MS = 4000;

/**
 * A brief, self-dismissing note that a streak was rescued by an automatic
 * freeze (the message comes from describeAutoFreezes). As light as the undo
 * toast — same timing, with onDismiss read through a ref so a parent
 * re-render doesn't restart it — and with nothing to do but tap it away.
 */
export default function StreakSavedToast({ title, body, onDismiss, durationMs = STREAK_SAVED_TOAST_MS }: Props) {
  const onDismissRef = useRef(onDismiss);
  onDismissRef.current = onDismiss;

  useEffect(() => {
    const id = window.setTimeout(() => onDismissRef.current(), durationMs);
    return () => window.clearTimeout(id);
  }, [durationMs]);

  return (
    <div
      role="status"
      aria-live="polite"
      onClick={onDismiss}
      className="fixed bottom-24 left-4 right-4 z-50 animate-slide-up cursor-pointer"
    >
      <div className="bg-[#141417] border border-sky-400/30 rounded-xl p-3 flex items-center gap-3 shadow-lg">
        <div className="w-9 h-9 rounded-xl bg-sky-500/15 border border-sky-500/25 flex items-center justify-center flex-shrink-0">
          <Snowflake className="w-4 h-4 text-sky-400" />
        </div>
        <div className="min-w-0">
          <p className="text-sm font-semibold text-white">{title}</p>
          <p className="text-xs text-white/50 leading-snug">{body}</p>
        </div>
      </div>
    </div>
  );
}
