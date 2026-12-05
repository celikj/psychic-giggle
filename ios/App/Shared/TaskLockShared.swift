import Foundation

// Deliberately free of any Screen Time import: this file is compiled into the
// widget extension too, and a target that links FamilyControls /
// ManagedSettings / DeviceActivity must ship the Family Controls entitlement
// or App Review's automated scan rejects the build. The widget needs none of
// that — the Screen Time helpers live in TaskLockShield.swift, which only the
// app and the monitor extension compile. (The shield extension compiles this
// file as well, for AppBrand.)

/// The app's user-facing name: the one place Swift spells it out (roadmap
/// P1-07). The app is being renamed (decision D6), so every name the app, the
/// shield or the widget shows goes through here. Must equal APP_DISPLAY_NAME
/// in src/lib/appName.ts and the APP_DISPLAY_NAME build setting the
/// Info.plists use; src/lib/appName.test.ts checks all three.
///
/// Internal identifiers keep "tasklock" and must not use this: the App Group,
/// storage keys, DeviceActivity names, the widget kind, type names.
enum AppBrand {
    static let displayName = "TaskLock"
}

/// State shared between the main app and the DeviceActivity monitor extension
/// through the App Group container. The monitor extension runs headless —
/// at midnight for all-day locking items, or at a specific time of day for
/// timed locking dailies — so everything it needs to decide "should this
/// re-lock right now?" must be readable from here.
/// Snapshot of today's lock state, written by the web layer whenever it
/// changes, so the home screen widget can render without running any of the
/// app's logic.
struct TaskLockWidgetState: Codable {
    /// Local YYYY-MM-DD the snapshot describes — the widget treats any other
    /// day's snapshot as stale rather than showing yesterday's numbers.
    var date: String
    var lockingLeft: Int
    var allLockingDone: Bool
    var hasLockingToday: Bool
}

enum TaskLockShared {
    static let appGroupId = "group.com.celikj.tasklock"

    static let selectionKey = "tasklock.familyActivitySelection"
    static let enabledKey = "tasklock.blockingEnabled"
    static let pendingDatesKey = "tasklock.pendingLockDates"
    static let pendingTimedDatesKey = "tasklock.pendingTimedLockDates"
    static let widgetStateKey = "tasklock.widgetState"
    
    static let focusSelectionKey = "tasklock.focusSelection"
    static let schedSelectionKey = "tasklock.schedSelection"

    static let midnightActivityName = "tasklock.daily"
    private static let timedActivityPrefix = "tasklock.time."
    private static let focusActivityPrefix = "tasklock.focus."
    private static let schedActivityPrefix = "tasklock.sched."

    static var defaults: UserDefaults? { UserDefaults(suiteName: appGroupId) }

    /// Local-timezone YYYY-MM-DD, matching the web layer's date keys.
    static func localDateString(_ date: Date = Date()) -> String {
        let fmt = DateFormatter()
        fmt.calendar = Calendar(identifier: .gregorian)
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        return fmt.string(from: date)
    }

    /// "21:00" -> "tasklock.time.2100". Both sides (plugin + extension) go
    /// through this so the encoding can never drift out of sync.
    static func timedActivityName(for time: String) -> String {
        timedActivityPrefix + time.replacingOccurrences(of: ":", with: "")
    }

    /// The inverse: "tasklock.time.2100" -> "21:00", or nil for any other name.
    static func time(fromActivityName name: String) -> String? {
        guard name.hasPrefix(timedActivityPrefix) else { return nil }
        let digits = String(name.dropFirst(timedActivityPrefix.count))
        guard digits.count == 4 else { return nil }
        return "\(digits.prefix(2)):\(digits.suffix(2))"
    }

    static func focusActivityName(for id: String) -> String {
        return focusActivityPrefix + id
    }

    static func schedActivityName(for id: String, day: Int) -> String {
        return "\(schedActivityPrefix)\(id).\(day)"
    }

    static func loadPendingTimedDates() -> [String: [String]] {
        guard let data = defaults?.data(forKey: pendingTimedDatesKey),
              let dict = try? JSONDecoder().decode([String: [String]].self, from: data) else { return [:] }
        return dict
    }

    static func savePendingTimedDates(_ dict: [String: [String]]) {
        if let data = try? JSONEncoder().encode(dict) {
            defaults?.set(data, forKey: pendingTimedDatesKey)
        }
    }

    static func loadWidgetState() -> TaskLockWidgetState? {
        guard let data = defaults?.data(forKey: widgetStateKey) else { return nil }
        return try? JSONDecoder().decode(TaskLockWidgetState.self, from: data)
    }

    static func saveWidgetState(_ state: TaskLockWidgetState) {
        if let data = try? JSONEncoder().encode(state) {
            defaults?.set(data, forKey: widgetStateKey)
        }
    }

    /// "21:00" -> (21, 0), for building a DeviceActivitySchedule's start time.
    static func hourMinute(from time: String) -> (hour: Int, minute: Int)? {
        let parts = time.split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]) else { return nil }
        return (h, m)
    }
}

// MARK: - Blocked attempts (P1-04)

/// Approximate count of times the system showed the block screen, kept in the
/// App Group: the shield extension records, the app reads. It holds only day
/// counts and the time of the last counted attempt (`lastCountedAt`, used for
/// the merge window); no app name, bundle identifier, domain or token is stored.
struct BlockedAttempts: Codable {
    static let storageKey = "tasklock.blockedAttempts"
    static let supportedVersion = 1

    /// Local YYYY-MM-DD -> attempts counted, after merging repeated requests.
    let days: [String: Int]?
    /// Local YYYY-MM-DD -> every configuration request, kept so the merge
    /// window can be checked against real data.
    let rawDays: [String: Int]?
    /// Epoch milliseconds of the last counted attempt.
    let lastCountedAt: Double?
    let v: Int?

    /// Decodes `data`, or nil if it isn't a record this code can read.
    static func decode(_ data: Data) -> BlockedAttempts? {
        guard let record = try? JSONDecoder().decode(BlockedAttempts.self, from: data) else { return nil }
        guard let version = record.v, version >= 1, version <= supportedVersion else { return nil }
        return record
    }
}

extension TaskLockShared {
    /// Configuration requests closer together than this count as one attempt.
    /// iOS may ask the shield extension several times for one block screen and
    /// never says which requests belong together, so this is a guess: long
    /// enough to merge the requests behind one display, short enough that
    /// closing the blocked app and opening it again still counts again.
    static let blockedAttemptWindow: TimeInterval = 5
    /// Days kept. The weekly report needs seven; the rest is slack.
    static let blockedAttemptHistoryDays = 14

    static func loadBlockedAttempts() -> BlockedAttempts? {
        guard let data = defaults?.data(forKey: BlockedAttempts.storageKey) else { return nil }
        return BlockedAttempts.decode(data)
    }

    /// Records one configuration request and, unless it falls inside the merge
    /// window of the last counted attempt, one attempt. Returns whether an
    /// attempt was counted. Old days are dropped, and a record this build
    /// cannot read starts over.
    @discardableResult
    static func recordBlockedAttempt(now: Date = Date()) -> Bool {
        guard let store = defaults else { return false }
        let nowMs = now.timeIntervalSince1970 * 1000
        let record = loadBlockedAttempts()
            ?? BlockedAttempts(days: nil, rawDays: nil, lastCountedAt: nil, v: BlockedAttempts.supportedVersion)
        var days = record.days ?? [:]
        var rawDays = record.rawDays ?? [:]
        let today = localDateString(now)

        rawDays[today, default: 0] += 1
        // Only a gap smaller than the window merges. A clock moved backwards
        // by more than that is not "just counted", so it cannot silence the
        // counter until the old time comes round again.
        let merged = record.lastCountedAt.map { abs(nowMs - $0) < blockedAttemptWindow * 1000 } ?? false
        if !merged {
            days[today, default: 0] += 1
        }

        if let oldest = Calendar.current.date(byAdding: .day, value: -(blockedAttemptHistoryDays - 1), to: now) {
            let cutoff = localDateString(oldest)
            days = days.filter { $0.key >= cutoff }
            rawDays = rawDays.filter { $0.key >= cutoff }
        }

        let updated = BlockedAttempts(
            days: days,
            rawDays: rawDays,
            lastCountedAt: merged ? record.lastCountedAt : nowMs,
            v: BlockedAttempts.supportedVersion
        )
        guard let data = try? JSONEncoder().encode(updated) else { return false }
        store.set(data, forKey: BlockedAttempts.storageKey)
        return !merged
    }
}
