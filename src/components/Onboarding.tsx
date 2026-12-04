import { useEffect, useRef, useState } from 'react';
import { Lock, CheckSquare, ScanBarcode, Shield, ShieldCheck, ChevronRight, Loader2, EyeOff, Hand, Smartphone } from 'lucide-react';
import type { ScreenTimeController } from '../hooks/useScreenTime';
import type { AuthResult } from '../lib/screenTimeAuth';
import { DENIED_MESSAGE } from '../lib/screenTimeAuth';
import { telemetry } from '../lib/telemetry';
import { APP_DISPLAY_NAME } from '../lib/appName';
import { useOnboardingStep } from '../hooks/useSurviveReload';

interface Props {
  st: ScreenTimeController;
  /** Re-opened from Settings: not a first run, so kept out of the first-run funnel. */
  replay?: boolean;
  onDone: () => void;
}

interface Slide {
  name: string;
  icon: React.FC<{ className?: string; style?: React.CSSProperties }>;
  accent: string;
  title: string;
  body: string;
}

const SLIDES: Slide[] = [
  {
    name: 'welcome',
    icon: Lock,
    accent: '#FF6B35',
    title: `Welcome to ${APP_DISPLAY_NAME}`,
    body: 'Distracting apps stay locked until your important tasks are done — enforced by Apple Screen Time, not a timer you can just dismiss.',
  },
  {
    name: 'locking',
    icon: CheckSquare,
    accent: '#EF4444',
    title: 'Mark what matters as Locking',
    body: 'Any to-do or daily routine can be Locking. While one is unfinished, the apps you choose stay blocked. Timed routines lock from their start time — like brushing your teeth at 9:30 PM.',
  },
  {
    name: 'prove_it',
    icon: ScanBarcode,
    accent: '#A78BFA',
    title: 'Prove It',
    body: `Attach a barcode to a daily — like the one on your toothpaste. ${APP_DISPLAY_NAME} only lets you check it off after you scan that code. No cheating from the couch.`,
  },
];

const SETUP_ACCENT = '#34D399';
const STEP_NAMES = [...SLIDES.map(s => s.name), 'setup'];

/**
 * First-run intro. The last step is where the product starts working: it
 * asks for Screen Time access and opens Apple's app picker in place. The
 * intro used to end on a slide that only *described* the Blocker tab, so
 * most new users finished onboarding with nothing able to block anything.
 */
export default function Onboarding({ st, replay = false, onDone }: Props) {
  const last = STEP_NAMES.length - 1;
  // Survives a web view reload (P1-13), e.g. one during the Screen Time
  // permission or the app picker, instead of restarting from the first slide.
  const [step, setStep, resumed, settled] = useOnboardingStep(replay, last);
  const onSetup = step === last;

  // Both events wait for `settled`. When the previous page's record was still
  // being read at mount, a resumed intro would otherwise report a fresh start
  // and a welcome view before jumping to its step.
  useEffect(() => {
    // A resumed intro already reported its start before the reload.
    if (settled && !replay && !resumed) telemetry.track('onboarding_started');
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [settled]);

  // The first view after resuming is marked, so the funnel can drop repeats.
  const reported = useRef(false);
  useEffect(() => {
    if (!settled) return;
    telemetry.track('onboarding_step_viewed', {
      step: step + 1, name: STEP_NAMES[step], replay, resumed: (resumed && !reported.current) || undefined,
    });
    reported.current = true;
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [settled, step]);

  const skip = () => {
    telemetry.track('onboarding_skipped', { from: STEP_NAMES[step], replay });
    // Skipping the explanations shouldn't skip the one step that makes
    // blocking work — land on setup, which has its own "Set up later".
    setStep(last);
  };

  const accent = onSetup ? SETUP_ACCENT : SLIDES[step].accent;

  // The record may still be loading (see useOnboardingStep): hold the intro's
  // backdrop, the splash's colour, rather than flash the first slide before a
  // jump to the resumed step.
  if (!settled) return <div className="fixed inset-0 z-[60]" style={{ background: '#0a0a0f' }} />;

  return (
    <div className="fixed inset-0 z-[60] flex items-center justify-center" style={{ background: '#0a0a0f' }}>
      <div className="w-full max-w-md h-full flex flex-col px-8" style={{ paddingTop: 'max(env(safe-area-inset-top), 24px)' }}>
        {/* Skip */}
        <div className="flex justify-end pt-4 min-h-[44px]">
          {!onSetup && (
            <button
              onClick={skip}
              className="text-sm font-medium text-white/50 hover:text-white/70 px-3 py-2"
            >
              Skip
            </button>
          )}
        </div>

        {onSetup ? (
          <SetupStep key="setup" st={st} onDone={onDone} />
        ) : (
          <>
            <SlideView key={step} slide={SLIDES[step]} />
            <div style={{ paddingBottom: 'max(env(safe-area-inset-bottom), 40px)' }}>
              <Dots step={step} accent={accent} onSelect={setStep} />
              <button
                onClick={() => setStep(s => s + 1)}
                className="w-full flex items-center justify-center gap-1.5 py-4 rounded-2xl text-white font-semibold text-sm active:scale-95 transition-transform"
                style={{ backgroundColor: accent, boxShadow: `0 8px 24px ${accent}50` }}
              >
                Next
                <ChevronRight className="w-4 h-4" />
              </button>
            </div>
          </>
        )}
      </div>
    </div>
  );
}

function SlideView({ slide }: { slide: Slide }) {
  const { icon: Icon, accent, title, body } = slide;
  return (
    <div className="flex-1 flex flex-col items-center justify-center text-center animate-slide-up">
      <IconBadge accent={accent}><Icon className="w-12 h-12" style={{ color: accent }} /></IconBadge>
      <h2 className="text-2xl font-bold text-white mb-3">{title}</h2>
      <p className="text-white/50 text-sm leading-relaxed max-w-xs">{body}</p>
    </div>
  );
}

function IconBadge({ accent, children }: { accent: string; children: React.ReactNode }) {
  return (
    <div
      className="w-24 h-24 rounded-[28px] flex items-center justify-center mb-8"
      style={{ backgroundColor: accent + '1f', border: `1.5px solid ${accent}55`, boxShadow: `0 12px 40px ${accent}30` }}
      aria-hidden="true"
    >
      {children}
    </div>
  );
}

function Dots({ step, accent, onSelect }: { step: number; accent: string; onSelect: (i: number) => void }) {
  return (
    <div className="flex justify-center gap-1 mb-6">
      {STEP_NAMES.map((_, i) => (
        <button
          key={i}
          onClick={() => onSelect(i)}
          aria-label={`Go to step ${i + 1} of ${STEP_NAMES.length}`}
          aria-current={i === step ? 'step' : undefined}
          className="h-6 flex items-center px-1"
        >
          <span
            className="block h-1.5 rounded-full transition-all duration-300"
            style={{ width: i === step ? 24 : 6, backgroundColor: i === step ? accent : 'rgba(255,255,255,0.15)' }}
          />
        </button>
      ))}
    </div>
  );
}

/** The step that actually turns blocking on: allow access, then choose apps. */
function SetupStep({ st, onDone }: { st: ScreenTimeController; onDone: () => void }) {
  const [authResult, setAuthResult] = useState<AuthResult | null>(null);
  const approved = st.status.authorization === 'approved';
  const selected = st.status.selectionCount;
  const done = approved && selected > 0;

  const problem = authResult && authResult.outcome !== 'granted'
    ? authResult.message ?? DENIED_MESSAGE
    : st.status.authorization === 'denied'
      ? DENIED_MESSAGE
      : null;

  // Deliberately not chained straight into the app picker: presenting it
  // while the system authorization sheet is still animating away can be
  // refused by UIKit, and the plugin call would then never resolve. On
  // success this step re-renders as "Choose apps" — one tap.
  const allowAccess = async () => {
    setAuthResult(await st.requestPermission('onboarding'));
  };

  let title: string;
  let body: string;
  let primary: { label: string; action: () => void };
  let showLater = true;

  if (!st.isNativeIOS) {
    title = 'Real App Blocking';
    body = `On iPhone, ${APP_DISPLAY_NAME} uses Apple Screen Time to block real apps system-wide. In the browser, the Blocker tab shows your lock status.`;
    primary = { label: 'Get Started', action: onDone };
    showLater = false;
  } else if (done) {
    title = "You're all set";
    body = `${selected} app${selected === 1 ? '' : 's'} & categor${selected === 1 ? 'y' : 'ies'} selected. They'll lock whenever a locking task is open — and unlock the moment it's done.`;
    primary = { label: 'Get Started', action: onDone };
    showLater = false;
  } else if (approved) {
    title = 'Choose apps to lock';
    body = 'Pick the apps that pull you away most — social, video, games. You can change them anytime on the Blocker tab.';
    primary = { label: 'Choose apps', action: () => { st.chooseApps('tasks', 'onboarding'); } };
  } else {
    title = 'Turn on app blocking';
    body = `${APP_DISPLAY_NAME} uses Apple Screen Time to lock apps system-wide. Apple will ask you to allow access.`;
    primary = { label: problem ? 'Try again' : 'Allow Screen Time access', action: allowAccess };
  }

  return (
    <>
      <div className="flex-1 flex flex-col items-center justify-center text-center animate-slide-up">
        <IconBadge accent={SETUP_ACCENT}>
          {done
            ? <ShieldCheck className="w-12 h-12" style={{ color: SETUP_ACCENT }} />
            : <Shield className="w-12 h-12" style={{ color: SETUP_ACCENT }} />}
        </IconBadge>
        <h2 className="text-2xl font-bold text-white mb-3">{title}</h2>
        <p className="text-white/50 text-sm leading-relaxed max-w-xs">{body}</p>

        {st.isNativeIOS && !approved && (
          <ul className="mt-6 space-y-2.5 text-left max-w-xs w-full">
            <Reassurance icon={<EyeOff className="w-4 h-4" />} text={`${APP_DISPLAY_NAME} never sees which apps you use, or for how long.`} />
            <Reassurance icon={<Hand className="w-4 h-4" />} text="You pick exactly which apps get locked." />
            <Reassurance icon={<Smartphone className="w-4 h-4" />} text="Your tasks and routines stay on this iPhone." />
          </ul>
        )}

        {problem && !approved && (
          <p className="mt-5 max-w-xs text-xs leading-relaxed text-amber-300 bg-amber-500/10 border border-amber-500/20 rounded-xl px-3 py-2.5" role="status">
            {problem}
          </p>
        )}
      </div>

      <div style={{ paddingBottom: 'max(env(safe-area-inset-bottom), 40px)' }}>
        <button
          onClick={primary.action}
          disabled={st.busy}
          className="w-full flex items-center justify-center gap-1.5 py-4 rounded-2xl text-white font-semibold text-sm active:scale-95 transition-transform disabled:opacity-60"
          style={{ backgroundColor: done || !st.isNativeIOS ? '#FF6B35' : SETUP_ACCENT, boxShadow: '0 8px 24px rgba(0,0,0,0.35)' }}
        >
          {st.busy && <Loader2 className="w-4 h-4 animate-spin" />}
          {primary.label}
        </button>
        {showLater && (
          <button
            onClick={onDone}
            className="w-full py-3 mt-1 text-white/40 text-sm font-medium hover:text-white/60"
          >
            Set up later
          </button>
        )}
      </div>
    </>
  );
}

function Reassurance({ icon, text }: { icon: React.ReactNode; text: string }) {
  return (
    <li className="flex items-start gap-2.5 text-xs text-white/55 leading-relaxed">
      <span className="text-[#34D399] mt-0.5 flex-shrink-0" aria-hidden="true">{icon}</span>
      {text}
    </li>
  );
}
