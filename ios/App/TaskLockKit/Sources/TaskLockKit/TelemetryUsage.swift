import Foundation

/// The local usage counters behind the cohort properties on `appLaunched` and
/// `app_open` (P1-11), ported from `src/lib/telemetryUsage.ts`. Stored on the
/// device only; events carry the buckets, never these raw values.
///
/// Two keys, both new in 1.1 and both optional, so an older build that finds
/// them simply ignores them:
/// - `tl_install_date`: JSON text of the local day this build first ran
///   (`"2026-12-04"`), or of `"pre"` when the app already had data from an
///   earlier build, whose install day nobody recorded.
/// - `tl_usage_stats`: the JSON `UsageState` (versioned).
///
/// Everything here is pure; `Telemetry` is what reads and writes the store.
/// `src/lib/__fixtures__/telemetry-usage.json` holds the cases both layers are
/// held to.
public enum TelemetryUsage {
    /// An install that predates the build that started recording the install day.
    public static let preInstall = "pre"
    /// The install date could not be read.
    public static let unknownInstall = "unknown"

    /// Every key the 1.0.0 release wrote. One of them being present means the
    /// app ran before the build that records the install day. A fixed list,
    /// not "any `tl_` key", so a key a later build writes early in a launch
    /// can't make a fresh install look old.
    public static let release100Keys: [String] = [
        "tl_dailies", "tl_emergency_pass", "tl_focus", "tl_freeze_month", "tl_freezes_used",
        "tl_habits", "tl_last_backup", "tl_locale", "tl_notif_prompted", "tl_notifications_enabled",
        "tl_onboarded", "tl_schedules", "tl_screentime_enabled", "tl_starter_done", "tl_strict",
        "tl_tasks", "tl_track_apps_selected", "tl_track_authorized", "tl_track_first_locking",
    ]

    /// One counted open.
    public struct Open: Equatable {
        /// The counters after it.
        public let next: UsageState
        /// 1-based index of this open on the local day.
        public let sessionIndex: Int
        public let activeDays: Int
        /// Nil for the first open on record.
        public let sinceLastOpenMs: Double?

        /// `since_last_open` and `session_index`.
        public var props: [String: TelemetryProp] {
            [
                "since_last_open": .string(TelemetryBuckets.sinceLastOpen(sinceLastOpenMs)),
                "session_index": .string(TelemetryBuckets.sessionIndex(Double(sessionIndex))),
            ]
        }
    }

    /// Counts one app open at `nowMs` on local day `today`.
    public static func recordOpen(prev: UsageState, nowMs: Double, today: String) -> Open {
        let sameDay = prev.day == today
        // Saturated: a count read from disk may already be `Int.max` (a number too large
        // for `Int` reads as that), and adding one to it must not trap.
        let (opens, opensOverflow) = (sameDay ? prev.opensToday : 0).addingReportingOverflow(1)
        let opensToday = opensOverflow ? Int.max : opens
        let (days, daysOverflow) = prev.activeDays.addingReportingOverflow(1)
        let activeDays = sameDay ? max(prev.activeDays, 1) : (daysOverflow ? Int.max : days)
        return Open(
            next: UsageState(lastOpenAt: nowMs, day: today, opensToday: opensToday, activeDays: activeDays),
            sessionIndex: opensToday,
            activeDays: activeDays,
            sinceLastOpenMs: prev.lastOpenAt.map { nowMs - $0 }
        )
    }

    /// Decides the install date from the stored text. A stored value wins.
    /// Without one, this is either a fresh install (today) or the first run of
    /// a recording build over an existing install (a 1.0.0 key present:
    /// `pre`). `write` says whether the result still has to be stored.
    public static func resolveInstallDate(storedText: String?, keys: [String], today: String) -> (installDate: String, write: Bool) {
        if let storedText, let value = jsonString(storedText),
           value == preInstall || TelemetryBuckets.isDayKey(value) {
            return (value, false)
        }
        let hadData = keys.contains { release100Keys.contains($0) }
        return (hadData ? preInstall : today, true)
    }

    /// `install_week` and `days_since_install`; both `pre` for an install
    /// older than the recording build, and both `unknown` when the date
    /// couldn't be read. Computed for every event at send time, so a session
    /// that crosses midnight moves to the next day's bucket.
    public static func installProps(installDate: String, today: String) -> (installWeek: String, daysSinceInstall: String) {
        if installDate == preInstall { return (preInstall, preInstall) }
        guard installDate != unknownInstall, TelemetryBuckets.isDayKey(installDate) else {
            return (unknownInstall, unknownInstall)
        }
        let days = TelemetryBuckets.daysBetween(from: installDate, to: today)
        return (
            TelemetryBuckets.isoWeek(installDate) ?? unknownInstall,
            days.map { TelemetryBuckets.daysSinceInstall(Double($0)) } ?? unknownInstall
        )
    }

    /// The text of a key as `JSON.parse` reads it, when it is a JSON string.
    private static func jsonString(_ text: String) -> String? {
        // A bare string is a JSON fragment: without the option the parser refuses it, and a stored date would never be found.
        guard let data = text.data(using: .utf8),
              let value = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? String else { return nil }
        return value
    }
}
