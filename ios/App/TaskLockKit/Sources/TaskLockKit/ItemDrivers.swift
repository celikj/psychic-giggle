import Foundation
import Observation

public enum FreezeDriver {
    public struct Outcome: Equatable {
        public let applied: [ItemRules.PlannedFreeze]
        public let freezesLeft: Int
        public let monthReset: Bool

        public var announces: Bool { !applied.isEmpty }
    }

    @MainActor
    public static func isDue(store: PersistedStore = .shared, today: String, isPremium: Bool) -> Bool {
        _ = try? ItemRules.resetFreezesIfNewMonth(in: store, today: today)
        guard let used = try? ItemRules.storedFreezesUsed(store) else { return false }
        return !planned(store: store, today: today, inventory: ItemRules.freezesRemaining(isPremium: isPremium, usedThisMonth: used)).isEmpty
    }

    private static func planned(store: PersistedStore, today: String, inventory: Int) -> [ItemRules.PlannedFreeze] {
        ItemRules.planAutoFreezes(habits: [], dailies: store.list(Daily.self, for: .dailies)?.items ?? [], today: today, inventory: inventory)
    }

    @MainActor
    @discardableResult
    public static func run(store: PersistedStore = .shared, telemetry: Telemetry = .shared, today: String, isPremium: Bool) -> Outcome {
        let reset = (try? ItemRules.resetFreezesIfNewMonth(in: store, today: today)) ?? false
        guard let used = try? ItemRules.storedFreezesUsed(store) else {
            return Outcome(applied: [], freezesLeft: 0, monthReset: reset)
        }
        let inventory = ItemRules.freezesRemaining(isPremium: isPremium, usedThisMonth: used)
        let plan = planned(store: store, today: today, inventory: inventory)
        var applied: [ItemRules.PlannedFreeze] = []
        for freeze in plan {
            do {
                telemetry.track(try ItemRules.apply(ItemRules.DailyAction.applyFreeze(id: freeze.id, date: freeze.date), to: store))
                try ItemRules.noteFreezesUsed(1, in: store)
                applied.append(freeze)
            } catch {
                SaveRefusal.report(error, to: telemetry)
                break
            }
        }
        return Outcome(applied: applied, freezesLeft: ItemRules.freezesRemaining(isPremium: isPremium, usedThisMonth: used + applied.count), monthReset: reset)
    }
}

public enum WidgetDrain {
    public struct Outcome: Equatable {
        public let landingTab: String?
        public let scanDailyId: String?

        public init(landingTab: String?, scanDailyId: String?) {
            self.landingTab = landingTab
            self.scanDailyId = scanDailyId
        }
    }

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

@Observable
@MainActor
public final class StarterModel {
    public let questions: [StarterQuestionText]
    public private(set) var selected: Set<Int>
    public private(set) var times: [String]
    public private(set) var failed = false

    private let store: PersistedStore
    private let telemetry: Telemetry
    private let isPremium: @MainActor () -> Bool
    private let newId: @MainActor () -> String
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

    public func setTime(_ time: String, at index: Int) {
        guard times.indices.contains(index), !time.isEmpty else { return }
        times[index] = time
    }

    public var plan: [ItemRules.StarterDaily] {
        let existing = store.list(Daily.self, for: .dailies)?.items ?? []
        return ItemRules.planStarterDailies(questions.map(\.rule), selected: selected, times: times, existing: existing, isPremium: isPremium())
    }

    public var cappedRows: Set<Int> { Set(plan.filter(\.lockingCapped).map(\.index)) }

    public var canAdd: Bool { !selected.isEmpty }

    public static func rowIsUserSet(_ question: StarterQuestionText, time: String) -> Bool {
        !question.preselected || time != question.time
    }

    public static func setupIsUserSet(_ questions: [StarterQuestionText], selected: Set<Int>, times: [String]) -> Bool {
        questions.indices.contains { i in
            let isSelected = selected.contains(i)
            if isSelected != questions[i].preselected { return true }
            return isSelected && (i < times.count ? times[i] : questions[i].time) != questions[i].time
        }
    }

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

    public func skip() {
        telemetry.track(.starterSetupSkipped)
    }
}
