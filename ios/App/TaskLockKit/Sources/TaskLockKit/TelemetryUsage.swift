import Foundation

public enum TelemetryUsage {
    public static let preInstall = "pre"
    public static let unknownInstall = "unknown"

    public static let release100Keys: [String] = [
        "tl_dailies", "tl_emergency_pass", "tl_focus", "tl_freeze_month", "tl_freezes_used",
        "tl_habits", "tl_last_backup", "tl_locale", "tl_notif_prompted", "tl_notifications_enabled",
        "tl_onboarded", "tl_schedules", "tl_screentime_enabled", "tl_starter_done", "tl_strict",
        "tl_tasks", "tl_track_apps_selected", "tl_track_authorized", "tl_track_first_locking",
    ]

    public struct Open: Equatable {
        public let next: UsageState
        public let sessionIndex: Int
        public let activeDays: Int
        public let sinceLastOpenMs: Double?

        public var props: [String: TelemetryProp] {
            [
                "since_last_open": .string(TelemetryBuckets.sinceLastOpen(sinceLastOpenMs)),
                "session_index": .string(TelemetryBuckets.sessionIndex(Double(sessionIndex))),
            ]
        }
    }

    public static func recordOpen(prev: UsageState, nowMs: Double, today: String) -> Open {
        let sameDay = prev.day == today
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

    public static func resolveInstallDate(storedText: String?, keys: [String], today: String) -> (installDate: String, write: Bool) {
        if let storedText, let value = jsonString(storedText),
           value == preInstall || TelemetryBuckets.isDayKey(value) {
            return (value, false)
        }
        let hadData = keys.contains { release100Keys.contains($0) }
        return (hadData ? preInstall : today, true)
    }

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

    private static func jsonString(_ text: String) -> String? {
        guard let data = text.data(using: .utf8),
              let value = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) as? String else { return nil }
        return value
    }
}
