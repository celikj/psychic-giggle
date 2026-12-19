import Foundation

// Deliberately free of any Screen Time import: this file is compiled into the
// widget extension too, and a target that links FamilyControls /
// ManagedSettings / DeviceActivity must ship the Family Controls entitlement
// or App Review's automated scan rejects the build. The widget needs none of
// that — the Screen Time helpers live in TaskLockShield.swift, which only the
// app and the monitor extension compile. (The shield extension compiles this
// file as well, for AppBrand.)

/// The app's user-facing name: the one place Swift spells it out (roadmap
/// P1-07). The app was renamed from TaskLock to Steadlock (decision D6, P2-07b),
/// and every name the app, the shield or the widget shows goes through here. Must equal the
/// APP_DISPLAY_NAME build setting the Info.plists read, and must not be
/// spelled in any other string literal: `scripts/display-name.test.mjs`
/// holds both, and the catalogs, true (the final audit's F17).
///
/// Internal identifiers keep "tasklock" and must not use this: the App Group,
/// storage keys, DeviceActivity names, the widget kind, type names.
enum AppBrand {
    static let displayName = "Steadlock"
}

/// State shared between the main app and the DeviceActivity monitor extension
/// through the App Group container. The monitor extension runs headless —
/// at midnight for all-day locking items, or at a specific time of day for
/// timed locking dailies — so everything it needs to decide "should this
/// re-lock right now?" must be readable from here.
/// Snapshot of today's lock state, written by the app's `ShieldCoordinator`
/// (the App target) whenever the lock state changes, so the home screen
/// widget can render without running any of the app's logic.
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

    private static let dateKeyLock = NSLock()
    private static var dateKeyFormatter: DateFormatter?

    /// Local-timezone YYYY-MM-DD, matching the date keys the web build stored.
    ///
    /// The formatter is cached (the shield extension calls this on every block
    /// screen) and rebuilt when the time zone changes, so a cached one never
    /// keeps an old zone. The lock keeps callers on different threads from
    /// racing on the cache.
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

    /// "21:00" -> "tasklock.time.2100". Both sides (the app's
    /// `ShieldCoordinator` and the monitor extension) go through this so the
    /// encoding can never drift out of sync.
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

    /// What the schedule sync leaves the monitor, in one call (P3-04b, step 4):
    /// the pending dates, the timed dates and the switch, written exactly as
    /// the ScreenTime plugin wrote the three until the sync moved into
    /// `ShieldCoordinator`: a `[String]`, the same `[String: [String]]` as
    /// JSON data, and a boolean. `store` is the App Group's; the tests pass
    /// their own.
    static func saveScheduleInputs(dates: [String], timedDates: [String: [String]], enabled: Bool, store: UserDefaults? = defaults) {
        store?.set(dates, forKey: pendingDatesKey)
        if let data = try? JSONEncoder().encode(timedDates) {
            store?.set(data, forKey: pendingTimedDatesKey)
        }
        store?.set(enabled, forKey: enabledKey)
    }

    /// The weekday a scheduled block's window ends on, as DeviceActivity counts
    /// weekdays (1 is Sunday): the block's own day (`day`, as the web layer's
    /// blocks count it, 0 being Sunday), or the next one when the end time is
    /// at or before the start, a window that crosses midnight.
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

    /// "21:00" -> (21, 0), for building a DeviceActivitySchedule's start time.
    static func hourMinute(from time: String) -> (hour: Int, minute: Int)? {
        let parts = time.split(separator: ":")
        guard parts.count == 2, let h = Int(parts[0]), let m = Int(parts[1]) else { return nil }
        return (h, m)
    }
}

// MARK: - Breaks and the uninstall lock, for the monitor (P3-20)

extension TaskLockShared {
    /// The scheduled blocks on a dated break, as JSON `{ blockId: epochSeconds }`: the app writes it at every schedule sync (`ScheduleSnoozeRules.monitorSnoozes`), the monitor reads it when a block's window starts. A block on a break with no end is not registered at all, so it is never in here.
    static let snoozedBlocksKey = "tasklock.snoozedBlocks"
    /// Whether "Prevent uninstall while blocking" is on (`tl_uninstall_lock`, mirrored by the app at launch and whenever it changes, a reset included). Absent reads as off.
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

    /// "tasklock.sched.<id>.<day>" -> "<id>", or nil for any other name.
    static func blockId(fromActivityName name: String) -> String? {
        guard name.hasPrefix(schedActivityPrefix) else { return nil }
        let rest = name.dropFirst(schedActivityPrefix.count)
        guard let dot = rest.lastIndex(of: "."), dot > rest.startIndex else { return nil }
        return String(rest[..<dot])
    }

    /// Whether the block a scheduled block's activity belongs to is on a break at `date`: its window then shields nothing.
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

// MARK: - The Appearance, for the widget (P3-10b)

/// The app's Appearance setting as the widget reads it: the App Group's copy
/// of `tl_appearance` (P3-10), which lives in the app's own store where no
/// extension can read it. The app writes it at launch and whenever the
/// setting changes, a "Reset app data" included (`AppDelegate`), and reloads
/// the widget's timelines when it changed.
///
/// Stored as the plain raw value under `storageKey`. `system` is stored as no
/// value at all, so a reset, an install that never opened this build and a
/// fresh install all read the same way; an absent or unreadable value reads
/// as `system`, the widget's behaviour before P3-10b: it follows the iPhone.
enum WidgetAppearance: String, CaseIterable {
    case system
    case light
    case dark

    static let storageKey = "tasklock.appearance"

    /// The raw value read as a choice; nil, empty or anything else is `system`.
    static func parse(_ raw: String?) -> WidgetAppearance {
        raw.flatMap(WidgetAppearance.init(rawValue:)) ?? .system
    }

    /// The mirrored choice, or `system` when there is none or it is unreadable.
    static func load(from store: UserDefaults? = TaskLockShared.defaults) -> WidgetAppearance {
        parse(store?.string(forKey: storageKey))
    }

    /// Mirrors `choice`, removing the value for `system`. Returns whether what
    /// the widget reads changed, so the caller reloads the timelines only then.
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

    /// What the app does with its setting: `rawValue` is `AppearanceChoice`'s
    /// (`"system"`, `"light"`, `"dark"`; the kit's type, which this file
    /// cannot import), saved as the choice it names, anything else as
    /// `system`. Returns whether the widget's timelines need a reload.
    @discardableResult
    static func mirror(_ rawValue: String, to store: UserDefaults? = TaskLockShared.defaults) -> Bool {
        save(parse(rawValue), to: store)
    }
}

// MARK: - Blocked attempts (P1-04)

/// Approximate count of times the system showed the block screen, kept in the
/// App Group: the shield extension records, the app reads. It holds only day
/// counts and the time of the last counted attempt (`lastCountedAt`, used for
/// the merge window); no app name, bundle identifier, domain or token is stored.
///
/// The count is approximate in both directions. iOS may ask for a
/// configuration more than once for one block screen (merged by the window
/// below, but the window is a guess), and Apple does not promise to ask every
/// time: the system can reuse a configuration it already has (Developer
/// Forums threads 716340, 717269, 766643), so some block screens are never
/// seen here. It is neither an upper nor a lower bound; show it as "about N".
struct BlockedAttempts: Codable {
    static let storageKey = "tasklock.blockedAttempts"
    static let supportedVersion = 1
    /// Ceiling for any stored count. Far above anything real; it keeps a
    /// corrupt or hostile value from overflowing `+ 1`, which would trap and
    /// take the block screen down with it.
    static let maxCount = 1_000_000

    /// Local YYYY-MM-DD -> attempts counted, after merging repeated requests.
    let days: [String: Int]?
    /// Local YYYY-MM-DD -> every configuration request, kept so the merge
    /// window can be checked against real data.
    let rawDays: [String: Int]?
    /// Epoch milliseconds of the last counted attempt.
    let lastCountedAt: Double?
    let v: Int?

    /// What a stored value turned out to be.
    enum Stored {
        /// A record this build reads, counts already clamped.
        case record(BlockedAttempts)
        /// Written by a newer build. Left alone: an older build (a rollback,
        /// a TestFlight build) must not overwrite history it cannot read.
        case newerVersion
        /// Not a record at all (corrupt, or an unknown older shape).
        case unreadable
    }

    private struct VersionProbe: Decodable { let v: Int? }

    static func read(_ data: Data) -> Stored {
        // The version is read on its own first, so a newer format is
        // recognised even when the rest of it no longer decodes here.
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

    /// Decodes `data`, or nil if it isn't a record this code can read.
    static func decode(_ data: Data) -> BlockedAttempts? {
        if case .record(let record) = read(data) { return record }
        return nil
    }

    /// Every count within 0...maxCount.
    static func clamped(_ counts: [String: Int]?) -> [String: Int]? {
        counts?.mapValues { min(max($0, 0), maxCount) }
    }

    /// `count + 1`, stopping at maxCount instead of overflowing.
    static func incremented(_ count: Int) -> Int {
        count < maxCount ? max(count, 0) + 1 : maxCount
    }
}

extension TaskLockShared {
    /// Configuration requests closer together than this count as one attempt.
    /// iOS may ask the shield extension several times for one block screen and
    /// never says which requests belong together, so this is a guess: long
    /// enough to merge the requests behind one display, short enough that
    /// closing the blocked app and opening it again still counts again.
    /// Requests are the only signal, and iOS does not promise one per block
    /// screen: it may also reuse a configuration without asking, so a block
    /// screen can go uncounted (see BlockedAttempts).
    static let blockedAttemptWindow: TimeInterval = 5
    /// Days kept. The weekly report needs seven; the rest is slack.
    static let blockedAttemptHistoryDays = 14

    /// The stored record for the app to read, or nil when there is none or
    /// it is unreadable or from a newer build.
    static func loadBlockedAttempts() -> BlockedAttempts? {
        guard let data = defaults?.data(forKey: BlockedAttempts.storageKey) else { return nil }
        return BlockedAttempts.decode(data)
    }

    /// Serialises recordBlockedAttempt's read-modify-write. NSLock only
    /// covers threads of one process. That is enough today: only the shield
    /// extension writes this key and the app only reads it. If iOS ever ran
    /// two shield extension processes at once, a request could still be lost
    /// (the count is approximate anyway); a second writer in another process
    /// would need a file lock or its own key.
    private static let blockedAttemptsLock = NSLock()

    /// Records one configuration request and, unless it falls inside the merge
    /// window of the last counted attempt, one attempt. Returns whether an
    /// attempt was counted. Old days are dropped. A corrupt record starts
    /// over; a record written by a newer build is left untouched and nothing
    /// is counted. Never traps: counts are clamped and increments saturate.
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
        // Only a gap smaller than the window merges. A clock moved backwards
        // by more than that is not "just counted", so it cannot silence the
        // counter until the old time comes round again.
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
