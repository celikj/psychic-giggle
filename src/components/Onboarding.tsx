import { useEffect, useRef, useState } from 'react';
import { Lock, CheckSquare, ScanBarcode, Shield, ShieldCheck, ChevronRight, Loader2, EyeOff, Hand, Smartphone, Target, Timer } from 'lucide-react';
import type { ScreenTimeController } from '../hooks/useScreenTime';
import type { Store } from '../hooks/useStore';
import { focusTimeRemaining, isFocusActive } from '../lib/focusSessions';
import {
  FIRST_ITEM_DEFAULT_TIME,
  FIRST_ITEM_MAX_LENGTH,
  FIRST_ITEM_SUGGESTIONS,
  TRY_NOW_MINUTES,
  planFirstItem,
  tryNowState,
  type FirstItemDraft,
  type TryNowMinutes,
  type TryNowOutcome,
} from '../lib/firstSession';
import { EVERY_DAY } from '../lib/templates';
import type { AuthResult } from '../lib/screenTimeAuth';
import { DENIED_MESSAGE } from '../lib/screenTimeAuth';
import { telemetry } from '../lib/telemetry';
import { revenueAttributes } from '../lib/revenueAttributes';
import { APP_DISPLAY_NAME } from '../lib/appName';
import { useFirstRunRecord, useOnboardingStep } from '../hooks/useSurviveReload';

/** How the first run ended, for `onboarding_completed` and where the app lands. */
export interface IntroResult {
  firstItem: 'typed' | 'suggestion' | 'none';
  /** Where the first item went, if one was created. */
  firstItemKind?: 'task' | 'daily';
  tryNow: TryNowOutcome;
}

interface Props {
  st: ScreenTimeController;
  store: Store;
  /** Re-opened from Settings: not a first run, so kept out of the first-run funnel. */
  replay?: boolean;
  onDone: (result?: IntroResult) => void;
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
const ITEM_ACCENT = '#FF6B35';
const TRY_ACCENT = '#A78BFA';
/** Slides and Screen Time setup: what a replay from Settings shows. */
const INTRO_STEPS = [...SLIDES.map(s => s.name), 'setup'];
/**
 * A first run goes on (P1-14): the user's own first locking item, then a
 * block they can feel right away. The step names are reported as
 * `onboarding_step_viewed.name`.
 */
const FIRST_RUN_STEPS = [...INTRO_STEPS, 'first_item', 'try_now'];
const SETUP_STEP = INTRO_STEPS.length - 1;

/**
 * First-run intro. The last step is where the product starts working: it
 * asks for Screen Time access and opens Apple's app picker in place. The
 * intro used to end on a slide that only *described* the Blocker tab, so
 * most new users finished onboarding with nothing able to block anything.
 */
export default function Onboarding({ st, store, replay = false, onDone }: Props) {
  const stepNames = replay ? INTRO_STEPS : FIRST_RUN_STEPS;
  const last = stepNames.length - 1;
  // Survives a web view reload (P1-13), e.g. one during the Screen Time
  // permission or the app picker, instead of restarting from the first slide.
  const [step, setStep, resumed, settled] = useOnboardingStep(replay, last);
  const name = stepNames[step];
  const onSlide = step < SETUP_STEP;

  // What the first run produced, reported when it ends. Kept across a
  // reload with the step (P1-13), so a reload on the try-now step still
  // reports the first item and lands on it.
  const [firstRun, updateFirstRun, firstRunSettled, readFirstRun] = useFirstRunRecord(replay);
  const finish = () => {
    // Read, not the rendered value: the first item step can update the
    // record and end the intro in one tap.
    const r = readFirstRun();
    onDone(replay ? undefined : { firstItem: r.firstItem, firstItemKind: r.firstItemKind, tryNow: r.tryNow ?? 'unavailable' });
  };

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
      step: step + 1, name: stepNames[step], replay, resumed: (resumed && !reported.current) || undefined,
    });
    reported.current = true;
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [settled, step]);

  const skip = () => {
    telemetry.track('onboarding_skipped', { from: stepNames[step], replay });
    // RevenueCat milestone (P1-17): the first answer wins, so finishing the
    // intro afterwards doesn't turn this into `completed`.
    if (!replay) void revenueAttributes.setOnce({ tl_onboarding: 'skipped' });
    // Skipping the explanations shouldn't skip the one step that makes
    // blocking work — land on setup, which has its own "Set up later".
    setStep(SETUP_STEP);
  };

  // Setup done (or put off): a replay ends here, a first run goes on to the
  // first item.
  const afterSetup = () => {
    if (replay) finish();
    else setStep(SETUP_STEP + 1);
  };

  const focusActive = isFocusActive(store.focusSession);
  const tryState = tryNowState({
    isNativeIOS: st.isNativeIOS,
    authorization: st.status.authorization,
    selectionCount: st.status.selectionCount,
    enabled: st.enabled,
    focusActive,
    lockingNow: !store.allLockingDone,
  });

  // After the first item: the try-it-now step, unless no block is possible
  // here (browser, no access, no apps), when the intro ends.
  const afterFirstItem = () => {
    if (tryState === 'none') finish();
    else setStep(SETUP_STEP + 2);
  };

  const accent = name === 'setup' ? SETUP_ACCENT : name === 'first_item' ? ITEM_ACCENT : name === 'try_now' ? TRY_ACCENT : SLIDES[step].accent;

  // The record may still be loading (see useOnboardingStep): hold the intro's
  // backdrop, the splash's colour, rather than flash the first slide before a
  // jump to the resumed step.
  if (!settled || !firstRunSettled) return <div className="fixed inset-0 z-[60]" style={{ background: '#0a0a0f' }} />;

  return (
    <div className="fixed inset-0 z-[60] flex items-center justify-center" style={{ background: '#0a0a0f' }}>
      <div className="w-full max-w-md h-full flex flex-col px-8 overflow-y-auto" style={{ paddingTop: 'max(env(safe-area-inset-top), 24px)' }}>
        {/* Skip */}
        <div className="flex justify-end pt-4 min-h-[44px]">
          {onSlide && (
            <button
              onClick={skip}
              className="text-sm font-medium text-white/50 hover:text-white/70 px-3 py-2"
            >
              Skip
            </button>
          )}
        </div>

        {name === 'setup' ? (
          <SetupStep key="setup" st={st} onNext={afterSetup} />
        ) : name === 'first_item' ? (
          <FirstItemStep
            key="first_item"
            st={st}
            store={store}
            onCreated={(kind, fromSuggestion) => {
              updateFirstRun({ firstItem: fromSuggestion ? 'suggestion' : 'typed', firstItemKind: kind });
            }}
            onNext={afterFirstItem}
          />
        ) : name === 'try_now' ? (
          <TryNowStep
            key="try_now"
            st={st}
            store={store}
            state={tryState}
            outcome={firstRun.tryNow}
            onOutcome={o => updateFirstRun({ tryNow: o })}
            onDone={finish}
          />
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
      {INTRO_STEPS.map((_, i) => (
        <button
          key={i}
          onClick={() => onSelect(i)}
          aria-label={`Go to step ${i + 1} of ${INTRO_STEPS.length}`}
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
function SetupStep({ st, onNext }: { st: ScreenTimeController; onNext: () => void }) {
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
    primary = { label: 'Get Started', action: onNext };
    showLater = false;
  } else if (done) {
    title = "You're all set";
    body = `${selected} app${selected === 1 ? '' : 's'} & categor${selected === 1 ? 'y' : 'ies'} selected. They'll lock whenever a locking task is open — and unlock the moment it's done.`;
    primary = { label: 'Get Started', action: onNext };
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
            onClick={onNext}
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

/**
 * The user's own first locking item (P1-14): what to finish, when, and which
 * apps it locks. The field starts empty; the ideas below it only fill it in.
 */
function FirstItemStep({ st, store, onCreated, onNext }: {
  st: ScreenTimeController;
  store: Store;
  onCreated: (kind: 'task' | 'daily', fromSuggestion: boolean) => void;
  onNext: () => void;
}) {
  const [draft, setDraft] = useState<FirstItemDraft>({ title: '', when: 'today', time: FIRST_ITEM_DEFAULT_TIME, fromSuggestion: false });
  const [created, setCreated] = useState(false);
  const plan = planFirstItem(draft);
  const approved = st.status.authorization === 'approved';
  const selected = st.status.selectionCount;

  const create = () => {
    if (!plan || created) return;
    setCreated(true);
    const meta = { source: draft.fromSuggestion ? 'chip' as const : 'form' as const, userSet: true };
    if (plan.kind === 'task') {
      store.addTask(plan.title, 'medium', true, meta);
    } else {
      store.addDaily({ title: plan.title, emoji: '🎯', targetDays: EVERY_DAY, time: plan.time, isLocking: true }, meta);
    }
    onCreated(plan.kind, draft.fromSuggestion);
    onNext();
  };

  let appsLine: string;
  if (!st.isNativeIOS) appsLine = 'On iPhone, this locks the apps you choose until it’s done.';
  else if (approved && selected > 0) appsLine = `Locks the ${selected} app${selected === 1 ? '' : 's'} & categor${selected === 1 ? 'y' : 'ies'} you chose.`;
  else appsLine = 'Apps lock once Screen Time is on. You can turn it on anytime on the Blocker tab.';

  return (
    <>
      <div className="flex-1 flex flex-col justify-center animate-slide-up">
        <div className="flex justify-center">
          <IconBadge accent={ITEM_ACCENT}><Target className="w-12 h-12" style={{ color: ITEM_ACCENT }} /></IconBadge>
        </div>
        <h2 className="text-2xl font-bold text-white mb-2 text-center">What will you finish first?</h2>
        <p className="text-white/50 text-sm leading-relaxed text-center mb-5">Your apps stay locked until it’s done.</p>

        <label htmlFor="first-item-title" className="sr-only">What will you finish first?</label>
        <input
          id="first-item-title"
          value={draft.title}
          maxLength={FIRST_ITEM_MAX_LENGTH}
          placeholder="Something you want done"
          onChange={e => setDraft(d => ({ ...d, title: e.target.value, fromSuggestion: false }))}
          className="w-full bg-white/5 border border-white/10 rounded-xl px-4 py-3 text-white text-sm outline-none focus:border-[#FF6B35]/50"
        />
        <div className="flex flex-wrap gap-1.5 mt-2.5" aria-label="Ideas">
          {FIRST_ITEM_SUGGESTIONS.map(sug => (
            <button
              key={sug.title}
              onClick={() => setDraft(d => ({
                title: sug.title, when: sug.when, time: sug.time ?? d.time, fromSuggestion: true,
              }))}
              className="text-xs text-white/60 bg-white/5 border border-white/10 rounded-full px-3 py-1.5"
            >
              {sug.title}
            </button>
          ))}
        </div>

        <div className="mt-5 grid grid-cols-2 gap-2" role="radiogroup" aria-label="When">
          {(['today', 'daily'] as const).map(w => (
            <button
              key={w}
              role="radio"
              aria-checked={draft.when === w}
              onClick={() => setDraft(d => ({ ...d, when: w }))}
              className={`py-2.5 rounded-xl text-sm font-semibold border ${draft.when === w ? 'bg-[#FF6B35]/15 border-[#FF6B35]/50 text-white' : 'bg-white/5 border-white/10 text-white/50'}`}
            >
              {w === 'today' ? 'Today' : 'Every day'}
            </button>
          ))}
        </div>
        {draft.when === 'daily' && (
          <div className="mt-2.5 flex items-center justify-between gap-3 text-sm text-white/60">
            <label htmlFor="first-item-time">Locks from</label>
            <input
              id="first-item-time"
              type="time"
              value={draft.time}
              onChange={e => { const v = e.target.value; if (v) setDraft(d => ({ ...d, time: v })); }}
              className="bg-white/5 border border-white/10 rounded-lg px-2 py-1.5 text-white outline-none"
              style={{ colorScheme: 'dark' }}
            />
          </div>
        )}

        <div className="mt-4 flex items-center gap-2 text-xs text-white/45">
          <Smartphone className="w-4 h-4 flex-shrink-0" aria-hidden="true" />
          <span className="flex-1">{appsLine}</span>
          {st.isNativeIOS && approved && (
            <button onClick={() => { st.chooseApps('tasks', 'onboarding'); }} disabled={st.busy} className="text-[#34D399] font-semibold">
              {selected > 0 ? 'Change' : 'Choose apps'}
            </button>
          )}
        </div>
      </div>

      <div style={{ paddingBottom: 'max(env(safe-area-inset-bottom), 40px)' }} className="pt-4">
        <button
          onClick={create}
          disabled={!plan || created}
          className="w-full py-4 rounded-2xl text-white font-semibold text-sm active:scale-95 transition-transform disabled:opacity-40"
          style={{ backgroundColor: ITEM_ACCENT, boxShadow: '0 8px 24px rgba(255,107,53,0.35)' }}
        >
          Lock until it’s done
        </button>
        <button onClick={onNext} className="w-full py-3 mt-1 text-white/40 text-sm font-medium hover:text-white/60">
          Not now
        </button>
      </div>
    </>
  );
}

/**
 * The block, felt in the first session (P1-14). When the first item already
 * locks apps, the step says so. Otherwise it offers a one-off lock of 30 to
 * 60 minutes, run as a focus session: its own shield store and schedule, so
 * it ends on its own (the monitor ends it with the app closed) and never
 * touches the task lock.
 */
function TryNowStep({ st, store, state, outcome, onOutcome, onDone }: {
  st: ScreenTimeController;
  store: Store;
  state: ReturnType<typeof tryNowState>;
  /** The outcome so far, restored after a reload; unset until this step decides it. */
  outcome: TryNowOutcome | undefined;
  onOutcome: (o: TryNowOutcome) => void;
  onDone: () => void;
}) {
  const [minutes, setMinutes] = useState<TryNowMinutes>(TRY_NOW_MINUTES[0]);
  const [starting, setStarting] = useState(false);
  const [startError, setStartError] = useState(false);
  // A lock was started in this intro (kept across a reload with the
  // outcome), so once it is over the step says it ended rather than offer
  // another.
  const startedHere = outcome === 'started';
  const startGuard = useRef(false);
  const [now, setNow] = useState(() => new Date());
  useEffect(() => {
    const id = setInterval(() => setNow(new Date()), 1000);
    return () => clearInterval(id);
  }, []);

  // The outcome as the step first looks, until the user acts. A restored
  // outcome (reload) is kept.
  const initial = useRef(false);
  useEffect(() => {
    if (initial.current) return;
    initial.current = true;
    if (outcome !== undefined) return;
    onOutcome(state === 'running' ? 'started' : state === 'locked' ? 'locked_by_item' : state === 'offer' ? 'declined' : 'unavailable');
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  const start = async () => {
    // A ref, not the `starting` state: two taps in one frame both see the
    // state as it was rendered and would start two sessions.
    if (startGuard.current) return;
    startGuard.current = true;
    setStarting(true);
    setStartError(false);
    const s = store.startFocus(minutes, 'try_now');
    const ok = await st.startFocus(s.id, s.endsAt, { tryNow: true });
    if (!ok) {
      // Nothing was shielded: don't leave a timer running over nothing.
      store.cancelFocus('start_failed');
      setStartError(true);
    } else {
      onOutcome('started');
    }
    startGuard.current = false;
    setStarting(false);
  };

  const endEarly = async () => {
    const s = store.focusSession;
    if (s) await st.cancelFocus(s.id);
    store.cancelFocus();
  };

  const remaining = focusTimeRemaining(store.focusSession, now);
  const mm = Math.floor(remaining / 60);
  const ss = remaining % 60;
  const lockingTitle =
    store.tasks.find(t => t.isLocking && !t.completed && t.date === store.today)?.title
    ?? store.dailies.find(d => d.isLocking && !d.completedDates.includes(store.today))?.title;

  let icon = <Timer className="w-12 h-12" style={{ color: TRY_ACCENT }} />;
  let title: string;
  let body: string;
  let content: React.ReactNode = null;
  let primary: { label: string; action: () => void; disabled?: boolean };
  let secondary: { label: string; action: () => void } | null = null;

  if (state === 'running') {
    icon = <ShieldCheck className="w-12 h-12" style={{ color: TRY_ACCENT }} />;
    title = 'Your apps are locked';
    body = 'Open one of them to see the lock screen. This lock ends on its own.';
    content = (
      <p className="mt-6 text-4xl font-bold tracking-tighter text-white font-mono" aria-label="Time left">
        {`${mm.toString().padStart(2, '0')}:${ss.toString().padStart(2, '0')}`}
      </p>
    );
    primary = { label: 'Continue', action: onDone };
    secondary = { label: 'End lock early', action: () => { void endEarly(); } };
  } else if (startedHere) {
    title = 'Lock ended';
    body = 'Your apps are open again. Next time they lock until your first item is done.';
    primary = { label: 'Continue', action: onDone };
  } else if (state === 'locked') {
    icon = <ShieldCheck className="w-12 h-12" style={{ color: TRY_ACCENT }} />;
    title = 'Your apps are locked';
    body = lockingTitle
      ? `Open one of them to see the lock screen. They open again when “${lockingTitle}” is done.`
      : 'Open one of them to see the lock screen. They open again when your locking item is done.';
    primary = { label: 'Continue', action: onDone };
  } else if (state === 'offer') {
    title = 'Try a lock now';
    body = 'Lock your chosen apps for a short while, then try opening one to see what happens. It ends on its own.';
    content = (
      <div className="mt-6 grid grid-cols-3 gap-2 w-full max-w-xs" role="radiogroup" aria-label="Lock length">
        {TRY_NOW_MINUTES.map(m => (
          <button
            key={m}
            role="radio"
            aria-checked={minutes === m}
            onClick={() => setMinutes(m)}
            className={`py-2.5 rounded-xl text-sm font-semibold border ${minutes === m ? 'bg-purple-500/20 border-purple-400/50 text-white' : 'bg-white/5 border-white/10 text-white/50'}`}
          >
            {m} min
          </button>
        ))}
      </div>
    );
    primary = { label: `Lock for ${minutes} min`, action: () => { void start(); }, disabled: starting || st.busy };
    secondary = { label: 'Not now', action: () => { onOutcome('declined'); onDone(); } };
  } else {
    title = "You're all set";
    body = 'Your first item is ready. Apps lock once Screen Time is on, which you can do anytime on the Blocker tab.';
    primary = { label: 'Continue', action: onDone };
  }

  return (
    <>
      <div className="flex-1 flex flex-col items-center justify-center text-center animate-slide-up">
        <IconBadge accent={TRY_ACCENT}>{icon}</IconBadge>
        <h2 className="text-2xl font-bold text-white mb-3">{title}</h2>
        <p className="text-white/50 text-sm leading-relaxed max-w-xs">{body}</p>
        {content}
        {startError && (
          <p className="mt-5 max-w-xs text-xs leading-relaxed text-amber-300 bg-amber-500/10 border border-amber-500/20 rounded-xl px-3 py-2.5" role="status">
            The lock couldn’t start. You can start one anytime from Focus Session on the Blocker tab.
          </p>
        )}
      </div>
      <div style={{ paddingBottom: 'max(env(safe-area-inset-bottom), 40px)' }}>
        <button
          onClick={primary.action}
          disabled={primary.disabled}
          className="w-full flex items-center justify-center gap-1.5 py-4 rounded-2xl text-white font-semibold text-sm active:scale-95 transition-transform disabled:opacity-60"
          style={{ backgroundColor: TRY_ACCENT, boxShadow: '0 8px 24px rgba(167,139,250,0.35)' }}
        >
          {starting && <Loader2 className="w-4 h-4 animate-spin" />}
          {primary.label}
        </button>
        {secondary && (
          <button onClick={secondary.action} className="w-full py-3 mt-1 text-white/40 text-sm font-medium hover:text-white/60">
            {secondary.label}
          </button>
        )}
      </div>
    </>
  );
}
