import Foundation

// What the native Dailies and Habits tabs (roadmap P3-02) need from around
// them, behind small protocols as `TasksModel` does, so the models have no
// UIKit: the App target implements each one (the paywall over the shell, the
// barcode scanner, the notification prompt's way to the reminders). Plus the
// pieces both models share.

/// Shows the paywall when a locking daily is over the free limit (source `daily`), or the stats upsell. The App target implements it over the paywall cover of P2-05b, as `TasksPaywall` is.
@MainActor
public protocol ItemsPaywall: AnyObject {
    /// `completion` runs exactly once, with how the cover ended or nil when none appeared. A nil is not a close.
    func presentLimitPaywall(source: TasksPaywallThrottle.Source, trigger: TasksPaywallThrottle.Trigger, throttled: Int, sessionViews: Int, withoutLockingLabel: String?, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void)
    /// The item stats' "See Premium" (P3-03): source `stats`, trigger `user`, and `itemType` (`daily` or `habit`), as `paywall.show({ source: 'stats', trigger: 'user', itemType })`. Presented over the stats sheet, which stays. `completion` as above.
    func presentStatsPaywall(itemType: String, throttled: Int, sessionViews: Int, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void)
}

/// The camera, for a daily's barcode (`BarcodeScanner.tsx`): from P3-05 the App target's `NativeBarcodeScanner`, VisionKit's data scanner under `BarcodeScannerScreen` (both before it the web layer's, through the `Shell` relay).
@MainActor
public protocol DailiesScanner: AnyObject {
    /// Opens the scanner. `completion` runs once: the code read, or nil when the scanner was closed, could not be presented, or gave way to another scan. For `.verify` only the expected code completes it, by `BarcodeRules.matches`: a code the web layer stored as 12 digits (a UPC-A) verifies with the same bars read as a 13-digit EAN-13. The answer is the code as `BarcodeRules.normalize` stores it; the model checks it again.
    func scan(_ purpose: DailyScanPurpose, completion: @escaping @MainActor (String?) -> Void)
}

/// Why the scanner opens: to register a daily's code in the editor, or to check a daily off with its code.
public enum DailyScanPurpose: Equatable {
    case register
    case verify(title: String, expected: String)
}

/// The notification prompt's way to the reminders: native since P3-06 (`ReminderScheduler`, which the prompt's answer switches on).
@MainActor
public protocol DailiesNotifications: AnyObject {
    /// The prompt is worth showing: native, permission not denied, reminders not on yet (DailiesView.tsx).
    var canAskForReminders: Bool { get }
    /// "Remind me": `notif.setEnabled(true, 'prompt')`.
    func enableReminders()
}

/// Work on the main actor that ends with its owner (as in TasksModel.swift).
@MainActor
final class ItemsJob {
    private let task: Task<Void, Never>

    init(after delay: TimeInterval, work: @escaping @MainActor () -> Void) {
        task = Task { @MainActor in
            do {
                try await Task.sleep(for: .seconds(delay))
            } catch {
                return
            }
            work()
        }
    }

    init(every interval: TimeInterval, work: @escaping @MainActor () -> Void) {
        task = Task { @MainActor in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(interval))
                } catch {
                    return
                }
                guard !Task.isCancelled else { return }
                work()
            }
        }
    }

    deinit {
        task.cancel()
    }
}

/// The Dailies and Habits tabs' formatting and list helpers, ported from src/lib/i18n.ts and src/lib/storeLogic.ts.
public enum ItemsFormat {
    /// `formatTime`: "21:30" in the locale's short form ("9:30 PM"). Text that is not `HH:MM` is shown as it is.
    public static func time(_ time: String, locale: Locale = .current) -> String {
        let parts = time.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return time }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        guard let date = calendar.date(from: DateComponents(year: 2024, month: 1, day: 1, hour: parts[0], minute: parts[1])) else { return time }
        return date.formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).hour(.defaultDigits(amPM: .abbreviated)).minute(.twoDigits))
    }

    /// `computeLast7Days`: the six days before `today` and today, oldest first.
    public static func last7Days(today: String) -> [String] {
        (0...6).reversed().compactMap { TasksFormat.day(today, offsetBy: -$0) }
    }

    /// The weekday of a local day, 0 for Sunday.
    public static func weekday(of day: String) -> Int? {
        ItemRules.dayNumber(day).map(ItemRules.weekday)
    }

    /// `orderDailiesForList`: locking first, each group in stored order.
    public static func orderDailiesForList(_ dailies: [Daily]) -> [Daily] {
        dailies.filter(\.isLocking) + dailies.filter { !$0.isLocking }
    }

    /// HabitsView's `getLongestStreak`: the longest run of consecutive days in the done days, sorted as text.
    public static func longestStreak(_ completedDates: [String]) -> Int {
        let sorted = completedDates.sorted()
        var longest = 0, current = 0
        for (i, day) in sorted.enumerated() {
            if i == 0 {
                current = 1
            } else if let a = ItemRules.dayNumber(sorted[i - 1]), let b = ItemRules.dayNumber(day), b - a == 1 {
                current += 1
            } else {
                current = 1
            }
            longest = max(longest, current)
        }
        return longest
    }

    /// The percentage `Math.round` gives; 0 for nothing due.
    public static func percent(_ done: Int, of total: Int) -> Int {
        total == 0 ? 0 : Int((Double(done) / Double(total) * 100).rounded())
    }

    /// `canAddLockingDaily`.
    public static func canAddLockingDaily(_ dailies: [Daily], isPremium: Bool) -> Bool {
        isPremium || dailies.filter(\.isLocking).count < ItemRules.freeLockingDailies
    }

    /// `canMakeDailyLocking`.
    public static func canMakeDailyLocking(_ dailies: [Daily], dailyId: String, isPremium: Bool) -> Bool {
        if isPremium { return true }
        if dailies.first(where: { $0.id == dailyId })?.isLocking == true { return true }
        return dailies.filter(\.isLocking).count < ItemRules.freeLockingDailies
    }
}

/// A quick-start suggestion of the Dailies tab (`DAILY_TEMPLATES`): the title is the user's language's, as the web layer stores it.
public struct DailyTemplate: Equatable, Identifiable {
    public let emoji: String
    public let title: String
    public let subtitle: String
    public let targetDays: [Int]
    public let time: String?
    public let isLocking: Bool

    public var id: String { title }

    public init(emoji: String, title: String, subtitle: String, targetDays: [Int], time: String?, isLocking: Bool) {
        self.emoji = emoji
        self.title = title
        self.subtitle = subtitle
        self.targetDays = targetDays
        self.time = time
        self.isLocking = isLocking
    }
}

/// A quick-start suggestion of the Habits tab (`HABIT_TEMPLATES`).
public struct HabitTemplate: Equatable, Identifiable {
    public let emoji: String
    public let title: String
    public let subtitle: String
    public let color: String
    public let targetDays: [Int]

    public var id: String { title }

    public init(emoji: String, title: String, subtitle: String, color: String, targetDays: [Int]) {
        self.emoji = emoji
        self.title = title
        self.subtitle = subtitle
        self.color = color
        self.targetDays = targetDays
    }
}

/// The quick-start lists show what is not on the list yet, compared without case (`toLowerCase`).
func notYetAdded<T>(_ templates: [T], title: (T) -> String, existing: [String]) -> [T] {
    let taken = Set(existing.map { $0.lowercased() })
    return templates.filter { !taken.contains(title($0).lowercased()) }
}
