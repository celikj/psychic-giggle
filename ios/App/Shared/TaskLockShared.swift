import Foundation

enum AppBrand {
    static let displayName = "Steadlock"
}

struct TaskLockWidgetState: Codable {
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
    static let recentAppsKey = "tasklock.recentApps"

    static let midnightActivityName = "tasklock.daily"
    private static let timedActivityPrefix = "tasklock.time."
    private static let focusActivityPrefix = "tasklock.focus."
    private static let schedActivityPrefix = "tasklock.sched."

    static var defaults: UserDefaults? { UserDefaults(suiteName: appGroupId) }

    private static let dateKeyLock = NSLock()
    private static var dateKeyFormatter: DateFormatter?

    static func localDateString(_ date: Date = Date()) -> String {
        let zone = TimeZone.current
        dateKeyLock.lock()
        defer { dateKeyLock.unlock() }
        if let fmt = dateKeyFormatter, fmt.timeZone == zone {
            return fmt.string(from: date)
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let fmt = DateFormatter()
        fmt.calendar = calendar
        fmt.timeZone = zone
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        dateKeyFormatter = fmt
        return fmt.string(from: date)
    }

    static func timedActivityName(for time: String) -> String {
        timedActivityPrefix + time.replacingOccurrences(of: ":", with: "")
    }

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

    static func saveScheduleInputs(dates: [String], timedDates: [String: [String]], enabled: Bool, store: UserDefaults? = defaults) {
        store?.set(dates, forKey: pendingDatesKey)
        if let data = try? JSONEncoder().encode(timedDates) {
            store?.set(data, forKey: pendingTimedDatesKey)
        }
        store?.set(enabled, forKey: enabledKey)
    }

    static func blockEndWeekday(day: Int, startMinutes: Int, endMinutes: Int) -> Int {
        endMinutes <= startMinutes ? ((day + 1) % 7) + 1 : day + 1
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

    static func hourMinute(from time: String) -> (hour: Int, minute: Int)? {
        let parts = time.split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]) else { return nil }
        return (h, m)
    }
}

extension TaskLockShared {
    static let snoozedBlocksKey = "tasklock.snoozedBlocks"
    static let uninstallLockKey = "tasklock.denyAppRemoval"

    static func saveSnoozedBlocks(_ snoozes: [String: Double], store: UserDefaults? = defaults) {
        if snoozes.isEmpty {
            store?.removeObject(forKey: snoozedBlocksKey)
        } else if let data = try? JSONEncoder().encode(snoozes) {
            store?.set(data, forKey: snoozedBlocksKey)
        }
    }

    static func loadSnoozedBlocks(store: UserDefaults? = defaults) -> [String: Double] {
        guard let data = store?.data(forKey: snoozedBlocksKey),
              let snoozes = try? JSONDecoder().decode([String: Double].self, from: data) else { return [:] }
        return snoozes
    }

    static func blockId(fromActivityName name: String) -> String? {
        guard name.hasPrefix(schedActivityPrefix) else { return nil }
        let rest = name.dropFirst(schedActivityPrefix.count)
        guard let dot = rest.lastIndex(of: "."), dot > rest.startIndex else { return nil }
        return String(rest[..<dot])
    }

    static func blockSnoozed(activityName: String, at date: Date = Date(), store: UserDefaults? = defaults) -> Bool {
        guard let id = blockId(fromActivityName: activityName), let end = loadSnoozedBlocks(store: store)[id] else { return false }
        return date.timeIntervalSince1970 < end
    }

    static func saveUninstallLock(_ on: Bool, store: UserDefaults? = defaults) {
        if on {
            store?.set(true, forKey: uninstallLockKey)
        } else {
            store?.removeObject(forKey: uninstallLockKey)
        }
    }

    static func uninstallLockWanted(store: UserDefaults? = defaults) -> Bool {
        store?.bool(forKey: uninstallLockKey) ?? false
    }
}

extension TaskLockShared {
    static let accessEndKey = "tasklock.accessEndsAt"
    static let accessActivityName = "tasklock.access"

    static func saveAccessEnd(_ end: Date?, store: UserDefaults? = defaults) {
        if let end {
            store?.set(end.timeIntervalSince1970, forKey: accessEndKey)
        } else {
            store?.removeObject(forKey: accessEndKey)
        }
    }

    static func accessEnded(at date: Date = Date(), store: UserDefaults? = defaults) -> Bool {
        let end = store?.double(forKey: accessEndKey) ?? 0
        return end > 0 && date.timeIntervalSince1970 >= end
    }
}

extension TaskLockShared {
    static let passEndKey = "tasklock.passEndsAt"
    static let longestPass: TimeInterval = 60 * 60
    static let shortestWindowMinutes = 15

    static func savePassEnd(_ end: Date?, store: UserDefaults? = defaults) {
        if let end {
            store?.set(end.timeIntervalSince1970, forKey: passEndKey)
        } else {
            store?.removeObject(forKey: passEndKey)
        }
    }

    static func passRuns(at date: Date = Date(), store: UserDefaults? = defaults) -> Bool {
        let left = (store?.double(forKey: passEndKey) ?? 0) - date.timeIntervalSince1970
        return left > 0 && left <= longestPass
    }

    static func sameWeeklyTime(_ one: DateComponents, _ other: DateComponents) -> Bool {
        one.weekday == other.weekday && one.hour == other.hour && one.minute == other.minute
    }

    static func timedWindowEnd(hour: Int, minute: Int) -> (hour: Int, minute: Int) {
        let end = max(23 * 60 + 59, hour * 60 + minute + shortestWindowMinutes) % (24 * 60)
        return (end / 60, end % 60)
    }

    static func timeReached(_ time: String, at date: Date = Date(), calendar: Calendar = .current) -> Bool {
        guard let start = hourMinute(from: time) else { return false }
        let now = calendar.dateComponents([.hour, .minute], from: date)
        return (now.hour ?? 0) * 60 + (now.minute ?? 0) + 1 >= start.hour * 60 + start.minute
    }
}

extension TaskLockShared {
    static let calendarActivityPrefix = "tasklock.cal."
    static let calendarQueueKey = "tasklock.calendarQueue"
    static let calendarWindowsAtOnce = 4

    struct QueuedWindow: Codable, Equatable {
        let id: String
        let start: Date
        let end: Date

        var activityName: String { TaskLockShared.calendarActivityPrefix + id }
    }

    static func saveCalendarQueue(_ windows: [QueuedWindow], store: UserDefaults? = defaults) {
        if windows.isEmpty {
            store?.removeObject(forKey: calendarQueueKey)
        } else if let data = try? JSONEncoder().encode(windows) {
            store?.set(data, forKey: calendarQueueKey)
        }
    }

    static func loadCalendarQueue(store: UserDefaults? = defaults) -> [QueuedWindow] {
        guard let data = store?.data(forKey: calendarQueueKey) else { return [] }
        return (try? JSONDecoder().decode([QueuedWindow].self, from: data)) ?? []
    }

    static func nextWindows(_ queue: [QueuedWindow], at now: Date) -> [QueuedWindow] {
        Array(queue.filter { $0.end > now }.sorted { $0.start < $1.start }.prefix(calendarWindowsAtOnce))
    }

    static func registeredEnd(from: Date, end: Date) -> Date? {
        let minimum = from.addingTimeInterval(Double(shortestWindowMinutes) * 60)
        guard minimum.timeIntervalSince(end) < 60 else { return nil }
        return max(end, minimum)
    }
}

extension TaskLockShared {
    static let shieldOfferKey = "tasklock.shieldOffer"
    static let openRequestKey = "tasklock.openRequestedAt"
    static let openRequestWindow: TimeInterval = 30
    static let shieldNoticeId = "tasklock.shield.open"

    static func saveShieldOffer(_ offer: String, store: UserDefaults? = defaults) {
        guard store?.string(forKey: shieldOfferKey) != offer else { return }
        store?.set(offer, forKey: shieldOfferKey)
    }

    static func loadShieldOffer(store: UserDefaults? = defaults) -> String? {
        store?.string(forKey: shieldOfferKey)
    }

    static func requestOpen(at date: Date = Date(), store: UserDefaults? = defaults) {
        store?.set(date.timeIntervalSince1970, forKey: openRequestKey)
    }

    static func takeOpenRequest(at date: Date = Date(), store: UserDefaults? = defaults) -> Bool {
        guard let store, store.object(forKey: openRequestKey) != nil else { return false }
        let age = date.timeIntervalSince1970 - store.double(forKey: openRequestKey)
        store.removeObject(forKey: openRequestKey)
        return age >= 0 && age <= openRequestWindow
    }
}

enum WidgetAppearance: String, CaseIterable {
    case system
    case light
    case dark

    static let storageKey = "tasklock.appearance"

    static func parse(_ raw: String?) -> WidgetAppearance {
        raw.flatMap(WidgetAppearance.init(rawValue:)) ?? .system
    }

    static func load(from store: UserDefaults? = TaskLockShared.defaults) -> WidgetAppearance {
        parse(store?.string(forKey: storageKey))
    }

    @discardableResult
    static func save(_ choice: WidgetAppearance, to store: UserDefaults? = TaskLockShared.defaults) -> Bool {
        guard let store else { return false }
        let before = load(from: store)
        if choice == .system {
            store.removeObject(forKey: storageKey)
        } else {
            store.set(choice.rawValue, forKey: storageKey)
        }
        return before != choice
    }

    @discardableResult
    static func mirror(_ rawValue: String, to store: UserDefaults? = TaskLockShared.defaults) -> Bool {
        save(parse(rawValue), to: store)
    }
}

struct BlockedAttempts: Codable {
    static let storageKey = "tasklock.blockedAttempts"
    static let supportedVersion = 1
    static let maxCount = 1_000_000

    let days: [String: Int]?
    let rawDays: [String: Int]?
    let lastCountedAt: Double?
    let v: Int?

    enum Stored {
        case record(BlockedAttempts)
        case newerVersion
        case unreadable
    }

    private struct VersionProbe: Decodable { let v: Int? }

    static func read(_ data: Data) -> Stored {
        if let probe = try? JSONDecoder().decode(VersionProbe.self, from: data),
           let version = probe.v, version > supportedVersion {
            return .newerVersion
        }
        guard let record = try? JSONDecoder().decode(BlockedAttempts.self, from: data),
              let version = record.v, version >= 1, version <= supportedVersion
        else { return .unreadable }
        return .record(BlockedAttempts(
            days: clamped(record.days),
            rawDays: clamped(record.rawDays),
            lastCountedAt: record.lastCountedAt,
            v: version
        ))
    }

    static func decode(_ data: Data) -> BlockedAttempts? {
        if case .record(let record) = read(data) { return record }
        return nil
    }

    static func clamped(_ counts: [String: Int]?) -> [String: Int]? {
        counts?.mapValues { min(max($0, 0), maxCount) }
    }

    static func incremented(_ count: Int) -> Int {
        count < maxCount ? max(count, 0) + 1 : maxCount
    }
}

extension TaskLockShared {
    static let blockedAttemptWindow: TimeInterval = 5
    static let blockedAttemptHistoryDays = 14

    static func loadBlockedAttempts() -> BlockedAttempts? {
        guard let data = defaults?.data(forKey: BlockedAttempts.storageKey) else { return nil }
        return BlockedAttempts.decode(data)
    }

    private static let blockedAttemptsLock = NSLock()

    @discardableResult
    static func recordBlockedAttempt(now: Date = Date()) -> Bool {
        guard let store = defaults else { return false }
        blockedAttemptsLock.lock()
        defer { blockedAttemptsLock.unlock() }

        let nowMs = now.timeIntervalSince1970 * 1000
        var record = BlockedAttempts(days: nil, rawDays: nil, lastCountedAt: nil, v: BlockedAttempts.supportedVersion)
        if let data = store.data(forKey: BlockedAttempts.storageKey) {
            switch BlockedAttempts.read(data) {
            case .record(let stored): record = stored
            case .newerVersion: return false
            case .unreadable: break
            }
        }
        var days = record.days ?? [:]
        var rawDays = record.rawDays ?? [:]
        let today = localDateString(now)

        rawDays[today] = BlockedAttempts.incremented(rawDays[today] ?? 0)
        let merged = record.lastCountedAt.map { abs(nowMs - $0) < blockedAttemptWindow * 1000 } ?? false
        if !merged {
            days[today] = BlockedAttempts.incremented(days[today] ?? 0)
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
