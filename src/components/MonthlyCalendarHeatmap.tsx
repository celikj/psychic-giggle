import { weekdayLabels } from '../lib/i18n';
import { useMemo } from 'react';
import type { DayStat, MonthlyStats } from '../lib/monthlyStats';
import { heatmapLeading, heatmapState } from '../lib/statsView';

const WEEKDAYS = weekdayLabels('narrow');

interface Props {
  stats: MonthlyStats;
  onDayClick?: (date: string) => void;
}

export default function MonthlyCalendarHeatmap({ stats, onDayClick }: Props) {
  // Pad the start of the month with empty cells so days align with correct weekday
  const paddedDays = useMemo(() => {
    if (stats.days.length === 0) return [];
    const arr: Array<DayStat | null> = Array(heatmapLeading(stats)).fill(null);
    return arr.concat(stats.days);
  }, [stats]);

  return (
    <div className="w-full">
      <div className="grid grid-cols-7 gap-1 mb-2">
        {WEEKDAYS.map((w, i) => (
          <div key={i} className="text-center text-[10px] font-bold text-white/30 uppercase">
            {w}
          </div>
        ))}
      </div>
      <div className="grid grid-cols-7 gap-1">
        {paddedDays.map((day, i) => {
          if (!day) {
            return <div key={`empty-${i}`} className="aspect-square rounded-sm bg-transparent" />;
          }

          const state = heatmapState(day);
          let bgColor = 'bg-white/5'; // Not completed
          if (state === 'done') {
            bgColor = 'bg-[#FF6B35]'; // Bright orange
          } else if (state === 'frozen') {
            bgColor = 'bg-[#FF6B35]/40 border border-[#FF6B35]/50 flex items-center justify-center'; // Faded
          }

          return (
            <button
              key={day.date}
              onClick={() => onDayClick?.(day.date)}
              className={`aspect-square rounded-[4px] transition-transform active:scale-90 ${bgColor}`}
              title={day.date}
            >
              {state === 'frozen' && <span className="text-[10px] text-white/80">❄</span>}
            </button>
          );
        })}
      </div>
    </div>
  );
}
