import Foundation
import Observation

// The Dailies side's drivers that are not a screen (roadmap P3-02; plan
// section 2): the automatic streak freezes, the widget "mark done" drain and
// the first-run routine builder. Each is the native port of what the web
// layer does in App.tsx, useWidgetCompletion.ts and StarterSetup.tsx, and
// each writes only through the one writer of its keys. The App target calls
// them (see the PR's Handoff): the freeze driver at every foreground, the
// drain with the taps the App Group queue held, the builder from its screen.

// MARK: - Streak freezes

/// The once-a-day automatic freezes (App.tsx's Streak Insurance effect): a new month resets the ledger, then yesterday's missed items whose streak was alive are rescued while freezes are left. The only driver on iOS from P3-02: the web effect does not run there.
///
/// Safe to run at every foreground, and again when Premium changes: a day already kept or frozen is never planned again.
public enum FreezeDriver {
    public struct Outcome: Equatable {
        /// The freezes applied now, in plan order.
        public let applied: [ItemRules.PlannedFreeze]
        /// What is left of the month's freezes once these are counted.
        public let freezesLeft: Int
        public let monthReset: Bool

        /// The "streak saved" note is shown, once, when something was rescued now.
        public var announces: Bool { !applied.isEmpty }
    }

    /// Runs the day's plan. Stops at the first write the store refuses (a list this build cannot read): what was applied before it stays applied and counted, nothing after it is tried.
    @MainActor
    @discardableResult
    public static func run(store: PersistedStore = .shared, telemetry: Telemetry = .shared, today: String, isPremium: Bool) -> Outcome {
        let reset = (try? ItemRules.resetFreezesIfNewMonth(in: store, today: today)) ?? false
        // A count that does not read: no freeze is planned, as none could be counted (review 6211499273). Nothing is reset or rescued until it reads again (restore or Clear data).
        guard let used = try? ItemRules.storedFreezesUsed(store) else {
            return Outcome(applied: [], freezesLeft: 0, monthReset: reset)
        }
        let inventory = ItemRules.freezesRemaining(isPremium: isPremium, usedThisMonth: used)
        let habits = store.list(Habit.self, for: .habits)?.items ?? []
        let dailies = store.list(Daily.self, for: .dailies)?.items ?? []
        let plan = ItemRules.planAutoFreezes(habits: habits, dailies: dailies, today: today, inventory: inventory)
        var applied: [ItemRules.PlannedFreeze] = []
        for freeze in plan {
            do {
                if freeze.isHabit {
                    telemetry.track(try ItemRules.apply(ItemRules.HabitAction.applyFreeze(id: freeze.id, date: freeze.date), to: store))
                } else {
                    telemetry.track(try ItemRules.apply(ItemRules.DailyAction.applyFreeze(id: freeze.id, date: freeze.date), to: store))
                }
                // Counted per freeze, as `incrementFreezesUsed` is: a stop never leaves a freeze uncounted.
                try ItemRules.noteFreezesUsed(1, in: store)
                applied.append(freeze)
            } catch {
                // The store refused a write: reported once per session (`SaveRefusal`), and nothing after it is tried.
                SaveRefusal.report(error, to: telemetry)
                break
            }
        }
        return Outcome(applied: applied, freezesLeft: ItemRules.freezesRemaining(isPremium: isPremium, usedThisMonth: used + applied.count), monthReset: reset)
    }
}

// MARK: - The widget drain

/// Widget "mark done" taps applied natively (`useWidgetCompletion`, P1-05; plan section 2): one `widget_mark_done` per tap with its outcome, a to-do or a daily completed through its one writer (never reopened), and where the app should land.
public enum WidgetDrain {
    public struct Outcome: Equatable {
        /// The tab the completed item is on, `tasks` or `dailies`; nil when nothing applied.
        public let landingTab: String?
        /// A daily that needs its barcode: the Dailies tab opens the scanner for it.
        public let scanDailyId: String?

        public init(landingTab: String?, scanDailyId: String?) {
            self.landingTab = landingTab
            self.scanDailyId = scanDailyId
        }
    }

    /// Applies the taps the App Group queue held (already taken from it, so a tap read twice is applied once). Judged on the stored lists at `now`, in `timeZone`.
    @MainActor
    @discardableResult
    public static func apply(_ taps: [WidgetCompletionRules.Tap], store: PersistedStore = .shared, telemetry: Telemetry = .shared, now: Date = Date(), timeZone: TimeZone = .current) -> Outcome {
        let tasks = store.list(ToDo.self, for: .tasks)?.items ?? []
        let dailies = store.list(Daily.self, for: .dailies)?.items ?? []
        let today = TasksFormat.localDay(now, timeZone: timeZone)
        let nowMs = now.timeIntervalSince1970 * 1000
        var tab: String?
        var scan: String?
        for tap in WidgetCompletionRules.newestPerItem(taps) {
            let plan = WidgetCompletionRules.plan(tap, tasks: tasks, dailies: dailies, today: today, now: nowMs, timeZone: timeZone)
            telemetry.track(.widgetMarkDone, WidgetCompletionRules.eventProps(plan).mapValues { Optional($0) })
            switch plan {
            case let .completeTask(id):
                do {
                    telemetry.track(try TaskRules.apply(.complete(id: id), to: store))
                } catch {
                    // Refused (a list this build cannot read): nothing is completed, and the refusal is reported (`SaveRefusal`).
                    SaveRefusal.report(error, to: telemetry)
                }
                tab = "tasks"
            case let .completeDaily(id):
                do {
                    telemetry.track(try ItemRules.apply(ItemRules.DailyAction.complete(id: id, today: today), to: store))
                } catch {
                    SaveRefusal.report(error, to: telemetry)
                }
                tab = "dailies"
            case let .scanDaily(id):
                tab = "dailies"
                scan = id
            case .ignore:
                continue
            }
        }
        return Outcome(landingTab: tab, scanDailyId: scan)
    }
}

// MARK: - The routine builder

/// One question of the first-run routine builder (`STARTER_QUESTIONS`), in the user's language.
public struct StarterQuestionText: Equatable, Identifiable {
    public let emoji: String
    public let question: String
    public let title: String
    public let schedule: String
    public let targetDays: [Int]
    public let time: String
    public let isLocking: Bool
    public let preselected: Bool

    public var id: String { title }

    public init(emoji: String, question: String, title: String, schedule: String, targetDays: [Int], time: String, isLocking: Bool, preselected: Bool = false) {
        self.emoji = emoji
        self.question = question
        self.title = title
        self.schedule = schedule
        self.targetDays = targetDays
        self.time = time
        self.isLocking = isLocking
        self.preselected = preselected
    }

    var rule: ItemRules.StarterQuestion {
        ItemRules.StarterQuestion(title: title, emoji: emoji, targetDays: targetDays, time: time, isLocking: isLocking)
    }
}

/// The first-run routine builder's model (StarterSetup.tsx): the answers, the times, what "Add" creates under the free plan's locking limit, and its telemetry. Writes the dailies through the one writer of `tl_dailies` (`source: builder`). Its screen is `StarterScreen` (P3-02b), whose `onDone` writes `tl_starter_done` and picks the landing tab (`FirstRunCompletion.finishStarter`).
@Observable
@MainActor
public final class StarterModel {
    public let questions: [StarterQuestionText]
    public private(set) var selected: Set<Int>
    public private(set) var times: [String]
    /// The store refused a write: what was added before it stays.
    public private(set) var failed = false

    private let store: PersistedStore
    private let telemetry: Telemetry
    private let isPremium: @MainActor () -> Bool
    private let newId: @MainActor () -> String
    /// The cover's two haptics (`hapticTick` on a toggle, `hapticSuccess` on "Add"), through the same protocol as the tabs', so a test can see them (the final audit's F20).
    private let haptics: (any TasksHaptics)?

    public init(questions: [StarterQuestionText], store: PersistedStore = .shared, telemetry: Telemetry = .shared, isPremium: @escaping @MainActor () -> Bool = { false }, newId: @escaping @MainActor () -> String = { UUID().uuidString.lowercased() }, haptics: (any TasksHaptics)? = nil) {
        self.questions = questions
        self.store = store
        self.telemetry = telemetry
        self.isPremium = isPremium
        self.newId = newId
        self.haptics = haptics
        selected = Set(questions.indices.filter { questions[$0].preselected })
        times = questions.map(\.time)
    }

    public func isSelected(_ index: Int) -> Bool { selected.contains(index) }

    public func toggle(_ index: Int) {
        guard questions.indices.contains(index) else { return }
        if selected.contains(index) { selected.remove(index) } else { selected.insert(index) }
        haptics?.tick()
    }

    /// The row's time, edited without toggling the row. An empty value is ignored, as the web's input does.
    public func setTime(_ time: String, at index: Int) {
        guard times.indices.contains(index), !time.isEmpty else { return }
        times[index] = time
    }

    /// What "Add" creates, with the free plan's locking limit applied.
    public var plan: [ItemRules.StarterDaily] {
        let existing = store.list(Daily.self, for: .dailies)?.items ?? []
        return ItemRules.planStarterDailies(questions.map(\.rule), selected: selected, times: times, existing: existing, isPremium: isPremium())
    }

    /// The rows that will be added as regular dailies because the free allowance is used up ("Locking needs Premium").
    public var cappedRows: Set<Int> { Set(plan.filter(\.lockingCapped).map(\.index)) }

    public var canAdd: Bool { !selected.isEmpty }

    /// `isStarterRowUserSet`: a row is a default when it was preselected and kept its suggested time.
    public static func rowIsUserSet(_ question: StarterQuestionText, time: String) -> Bool {
        !question.preselected || time != question.time
    }

    /// `isStarterSetupUserSet`: the whole setup is a default when the selection and the selected rows' times are untouched.
    public static func setupIsUserSet(_ questions: [StarterQuestionText], selected: Set<Int>, times: [String]) -> Bool {
        questions.indices.contains { i in
            let isSelected = selected.contains(i)
            if isSelected != questions[i].preselected { return true }
            return isSelected && (i < times.count ? times[i] : questions[i].time) != questions[i].time
        }
    }

    /// "Add N dailies": `starter_setup_completed`, then one daily per planned row. Answers whether every one was stored.
    @discardableResult
    public func add() -> Bool {
        guard canAdd else { return false }
        let plan = self.plan
        telemetry.track(.starterSetupCompleted, [
            "dailies": .number(Double(plan.count)),
            "locking": .number(Double(plan.filter(\.isLocking).count)),
            "locking_capped": .number(Double(plan.filter(\.lockingCapped).count)),
            "user_set": .bool(Self.setupIsUserSet(questions, selected: selected, times: times)),
        ])
        for row in plan {
            let fields = ItemRules.DailyFields(title: row.title, emoji: row.emoji, targetDays: row.targetDays, time: row.time, isLocking: row.isLocking)
            let userSet = Self.rowIsUserSet(questions[row.index], time: row.time)
            do {
                telemetry.track(try ItemRules.apply(ItemRules.DailyAction.add(id: newId(), fields: fields, source: "builder", userSet: userSet), to: store))
            } catch {
                failed = true
                SaveRefusal.report(error, to: telemetry)
                return false
            }
        }
        haptics?.success()
        return true
    }

    /// "Skip for now".
    public func skip() {
        telemetry.track(.starterSetupSkipped)
    }
}
