import AppIntents
import Foundation
import TaskLockKit

// Siri and the Shortcuts app: ask what still stands between you and your
// apps, and add a to-do by voice. The pattern (a status question and a quick
// add, exposed as App Shortcuts) comes from a study of how other Screen Time
// apps expose themselves to Siri; the wording, the intents and the code are
// our own.
//
// The intents run in the app's process and read and write through the same
// kit rules the screens use (`TaskRules`), so nothing here decides anything
// the Tasks tab would decide differently. Adding a to-do brings the app to
// the foreground: the shields are synced and Premium is known there, as for
// the widget's "Mark Done" (WidgetMarkDone.swift).
//
// The copy is in the String Catalog through scripts/sync-native-strings.mjs
// (scripts/native-strings/intents.json). The spoken phrases are English
// only for now: App Shortcut phrases are localized through their own
// AppShortcuts.xcstrings, which this file does not have yet.

/// The intents' copy, by catalog key.
enum ShortcutText {
    static let noLocks = String(localized: "intent.status.no_locks", defaultValue: "Nothing locks your apps today.")
    static let allDone = String(localized: "intent.status.all_done", defaultValue: "All locking items are done. Your apps are unlocked.")
    static let oneLeft = String(localized: "intent.status.one_left", defaultValue: "1 locking item left before your apps unlock.")
    static func manyLeft(_ count: Int) -> String {
        String(localized: "intent.status.many_left", defaultValue: "\(count) locking items left before your apps unlock.")
    }
    static func added(_ title: String) -> String {
        String(localized: "intent.add.added", defaultValue: "Added \"\(title)\" to today. It locks your apps until it is done.")
    }
    static func addedNotLocking(_ title: String) -> String {
        String(localized: "intent.add.added_not_locking", defaultValue: "Added \"\(title)\" to today.")
    }
    static func addedOverLimit(_ title: String) -> String {
        String(localized: "intent.add.over_limit", defaultValue: "Added \"\(title)\" to today, without locking: today's free locking items are used. Premium removes the limit.")
    }
    static let emptyTitle = String(localized: "intent.add.empty", defaultValue: "The task needs a title.")
    static let couldNotSave = String(localized: "intent.add.could_not_save", defaultValue: "The task could not be saved. Open the app and try again.")
}

/// What the store says about today's lock, as the Tasks tab reads it.
enum ShortcutStatus {
    @MainActor
    static func sentence(store: PersistedStore = .shared, now: Date = Date()) -> String {
        let zone = TimeZone.current
        let lock = TaskRules.lockState(
            tasks: store.list(ToDo.self, for: .tasks)?.items ?? [],
            dailies: store.list(Daily.self, for: .dailies)?.items ?? [],
            today: TasksFormat.localDay(now, timeZone: zone),
            weekday: TasksFormat.weekday(now, timeZone: zone),
            nowMinutes: TasksFormat.minutesOfDay(now, timeZone: zone)
        )
        if !lock.hasLockingToday { return ShortcutText.noLocks }
        if lock.allLockingDone { return ShortcutText.allDone }
        return lock.lockingLeft == 1 ? ShortcutText.oneLeft : ShortcutText.manyLeft(lock.lockingLeft)
    }
}

/// "What's left today?": the locking items between the user and their apps.
struct LockStatusIntent: AppIntent {
    static let title = LocalizedStringResource("intent.status.title", defaultValue: "Lock Status")
    static let description = IntentDescription(LocalizedStringResource("intent.status.description", defaultValue: "Tells you how many locking items are left before your apps unlock."))

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        .result(dialog: "\(ShortcutStatus.sentence())")
    }
}

/// "Add a task": a to-do for today, locking by default, through the one writer of `tl_tasks`.
struct AddTaskIntent: AppIntent {
    static let title = LocalizedStringResource("intent.add.title", defaultValue: "Add Task")
    static let description = IntentDescription(LocalizedStringResource("intent.add.description", defaultValue: "Adds a task for today."))

    @available(*, deprecated)
    static var openAppWhenRun: Bool { true }

    @available(iOS 26.0, *)
    static var supportedModes: IntentModes { [.foreground] }

    @Parameter(title: LocalizedStringResource("intent.add.parameter.title", defaultValue: "Title"))
    var title: String

    @Parameter(title: LocalizedStringResource("intent.add.parameter.locking", defaultValue: "Locks My Apps"), default: true)
    var locking: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$title)") {
            \.$locking
        }
    }

    init() {}

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let clean = TaskRules.cleanTitle(title)
        guard !clean.isEmpty else { return .result(dialog: "\(ShortcutText.emptyTitle)") }
        // Premium is known once RevenueCat has answered after the launch; a cold start waits for it a little, so a Premium user's to-do is not refused its lock.
        let purchases = PurchaseService.shared
        for _ in 0..<30 where purchases.configured && !purchases.answered {
            try? await Task.sleep(for: .milliseconds(100))
        }
        let store = PersistedStore.shared
        let today = TasksFormat.localDay(Date(), timeZone: .current)
        let tasks = store.list(ToDo.self, for: .tasks)?.items ?? []
        let allowed = !locking || TaskRules.canAddLockingTask(tasks, date: today, isPremium: purchases.isPremium)
        let isLocking = locking && allowed
        do {
            let result = try TaskRules.apply(
                .add(id: UUID().uuidString.lowercased(), title: clean, isLocking: isLocking, date: today, source: "siri", userSet: true),
                to: store
            )
            Telemetry.shared.track(result)
        } catch {
            SaveRefusal.report(error, to: .shared)
            return .result(dialog: "\(ShortcutText.couldNotSave)")
        }
        let sentence = isLocking ? ShortcutText.added(clean) : (locking ? ShortcutText.addedOverLimit(clean) : ShortcutText.addedNotLocking(clean))
        return .result(dialog: "\(sentence)")
    }
}

/// The phrases Siri and Spotlight offer without any setup. Each must name the app.
struct SteadlockShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: LockStatusIntent(),
            phrases: [
                "What's left in \(.applicationName)",
                "\(.applicationName) status",
                "Are my apps locked in \(.applicationName)",
            ],
            shortTitle: LocalizedStringResource("intent.status.short", defaultValue: "What's Left"),
            systemImageName: "lock.circle"
        )
        AppShortcut(
            intent: AddTaskIntent(),
            phrases: [
                "Add a task in \(.applicationName)",
                "New task in \(.applicationName)",
            ],
            shortTitle: LocalizedStringResource("intent.add.short", defaultValue: "Add Task"),
            systemImageName: "plus.circle"
        )
    }
}
