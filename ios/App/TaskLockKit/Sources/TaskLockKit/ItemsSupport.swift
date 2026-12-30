import Foundation
import UIKit

@MainActor
public protocol ItemsPaywall: AnyObject {
    func presentLimitPaywall(source: TasksPaywallThrottle.Source, trigger: TasksPaywallThrottle.Trigger, throttled: Int, sessionViews: Int, withoutLockingLabel: String?, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void)
    func presentStatsPaywall(itemType: String, throttled: Int, sessionViews: Int, completion: @escaping @MainActor (TasksModel.PaywallOutcome?) -> Void)
}

@MainActor
public protocol DailiesScanner: AnyObject {
    func scan(_ purpose: DailyScanPurpose, completion: @escaping @MainActor (String?) -> Void)
}

public enum DailyScanPurpose: Equatable {
    case register
    case verify(title: String, expected: String)
}

@MainActor
public protocol DailiesNotifications: AnyObject {
    var canAskForReminders: Bool { get }
    func enableReminders()
}

public enum UndoTime {
    public static let standard: TimeInterval = 5
    public static let assisted: TimeInterval = 20

    public static func seconds(assisted isAssisted: Bool) -> TimeInterval {
        isAssisted ? assisted : standard
    }

    @MainActor static var current: TimeInterval {
        seconds(assisted: UIAccessibility.isVoiceOverRunning || UIAccessibility.isSwitchControlRunning)
    }
}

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

public enum ItemsFormat {
    public static func time(_ time: String, locale: Locale = .current) -> String {
        let parts = time.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2 else { return time }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        guard let date = calendar.date(from: DateComponents(year: 2024, month: 1, day: 1, hour: parts[0], minute: parts[1])) else { return time }
        return date.formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).hour(.defaultDigits(amPM: .abbreviated)).minute(.twoDigits))
    }

    public static func last7Days(today: String) -> [String] {
        (0...6).reversed().compactMap { TasksFormat.day(today, offsetBy: -$0) }
    }

    public static func weekday(of day: String) -> Int? {
        ItemRules.dayNumber(day).map(ItemRules.weekday)
    }

    public static func orderDailiesForList(_ dailies: [Daily]) -> [Daily] {
        dailies.filter(\.isLocking) + dailies.filter { !$0.isLocking }
    }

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

    public static func percent(_ done: Int, of total: Int) -> Int {
        total == 0 ? 0 : Int((Double(done) / Double(total) * 100).rounded())
    }

    public static func canAddLockingDaily(_ dailies: [Daily], isPremium: Bool) -> Bool {
        isPremium || dailies.filter(\.isLocking).count < ItemRules.freeLockingDailies
    }

    public static func canMakeDailyLocking(_ dailies: [Daily], dailyId: String, isPremium: Bool) -> Bool {
        if isPremium { return true }
        if dailies.first(where: { $0.id == dailyId })?.isLocking == true { return true }
        return dailies.filter(\.isLocking).count < ItemRules.freeLockingDailies
    }
}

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

func notYetAdded<T>(_ templates: [T], title: (T) -> String, existing: [String]) -> [T] {
    let taken = Set(existing.map { $0.lowercased() })
    return templates.filter { !taken.contains(title($0).lowercased()) }
}
