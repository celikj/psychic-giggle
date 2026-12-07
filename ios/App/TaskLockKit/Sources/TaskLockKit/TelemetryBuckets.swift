import Foundation

/// The coarse buckets of `src/lib/telemetryBuckets.ts`, with the same edges.
/// Events carry these labels, never raw timestamps, counts or dates, so no
/// event can be lined up with another install's exact timeline.
///
/// `src/lib/__fixtures__/telemetry-buckets.json` holds the cases both layers
/// are held to. Changing a bucket's edges splits a dashboard's history, so
/// add a function rather than edit one here or there.
public enum TelemetryBuckets {
    private static let minute = 60_000.0
    private static let hour = 60 * minute
    private static let day = 24 * hour

    private static func bucket(_ value: Double, _ edges: [(upper: Double, label: String)], _ last: String) -> String {
        for edge in edges where value < edge.upper { return edge.label }
        return last
    }

    /// `days_since_install`: `0` is the install day.
    public static func daysSinceInstall(_ days: Double) -> String {
        guard days.isFinite, days >= 0 else { return "unknown" }
        return bucket(days, [(1, "0"), (2, "1"), (3, "2"), (7, "3-6"), (14, "7-13"), (30, "14-29"), (60, "30-59"), (90, "60-89")], "90+")
    }

    /// `session_index`: the how-many-th open of the app this is on the local day (1 = first).
    public static func sessionIndex(_ opens: Double) -> String {
        guard opens.isFinite, opens >= 1 else { return "unknown" }
        return bucket(opens, [(2, "1"), (3, "2"), (4, "3"), (6, "4-5"), (11, "6-10")], "11+")
    }

    /// `active_days_total`: distinct local days with at least one open (this one included).
    public static func activeDays(_ days: Double) -> String {
        guard days.isFinite, days >= 1 else { return "unknown" }
        return bucket(days, [(2, "1"), (3, "2"), (4, "3"), (8, "4-7"), (15, "8-14"), (31, "15-30"), (61, "31-60")], "61+")
    }

    /// `since_last_open` on `app_open`: `first` when there is no earlier open on record.
    public static func sinceLastOpen(_ ms: Double?) -> String {
        guard let ms else { return "first" }
        // A clock moved backwards (manual change, time zone travel) can't be placed.
        guard ms.isFinite, ms >= 0 else { return "unknown" }
        return bucket(ms, [
            (minute, "<1m"), (5 * minute, "1-5m"), (30 * minute, "5-30m"), (2 * hour, "30m-2h"),
            (8 * hour, "2-8h"), (day, "8-24h"), (3 * day, "1-3d"), (7 * day, "3-7d"),
        ], "7d+")
    }

    /// `foreground` on `app_background`: how long the app was in front this time.
    public static func foregroundTime(_ ms: Double) -> String {
        guard ms.isFinite, ms >= 0 else { return "unknown" }
        return bucket(ms, [
            (10_000, "<10s"), (30_000, "10-30s"), (2 * minute, "30s-2m"), (5 * minute, "2-5m"),
            (15 * minute, "5-15m"), (hour, "15-60m"),
        ], "60m+")
    }

    /// Small counts (scheduled blocks): `0`, `1`, `2`, `3+`.
    public static func smallCount(_ count: Double) -> String {
        guard count.isFinite, count >= 0 else { return "unknown" }
        return bucket(count, [(1, "0"), (2, "1"), (3, "2")], "3+")
    }

    /// `attempts` on `weekly_report_viewed` (P2-06b): the week's counted block screens. Zero is its own bucket: the count is approximate and a week with none counted says so; a raw count is never sent.
    public static func weeklyAttempts(_ count: Double) -> String {
        guard count.isFinite, count >= 0 else { return "unknown" }
        return bucket(count, [(1, "0"), (3, "1-2"), (6, "3-5"), (11, "6-10"), (21, "11-20")], "21+")
    }

    /// Whole calendar days from `from` to `to` (both local `YYYY-MM-DD`); nil if either is malformed.
    public static func daysBetween(from: String, to: String) -> Int? {
        guard let a = utcDay(from), let b = utcDay(to) else { return nil }
        return b - a
    }

    /// ISO 8601 week of a local `YYYY-MM-DD` day, as `2026-W49`. Weeks start
    /// on Monday, and the week belongs to the year its Thursday falls in, so
    /// the first days of January can be in the previous year's last week.
    public static func isoWeek(_ day: String) -> String? {
        guard let number = utcDay(day) else { return nil }
        let weekday = floorMod(number + 3, 7) + 1 // Monday 1 … Sunday 7
        let thursday = number + 4 - weekday
        let year = civilYear(thursday)
        let week = (thursday - daysFromCivil(year, 1, 1) + 1 + 6) / 7
        return "\(year)-W\(week < 10 ? "0" : "")\(week)"
    }

    /// The local day of `date` as `YYYY-MM-DD`. Gregorian, as JavaScript's
    /// date getters are, whatever the device's calendar is set to.
    public static func localDay(_ date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// `YYYY-MM-DD`, as the web layer's `DAY_KEY` accepts it: digits only. The
    /// day itself is not checked, here or there; `utcDay` rolls an impossible
    /// one forward as `Date.UTC` does.
    static func isDayKey(_ text: String) -> Bool {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2 else { return false }
        return parts.allSatisfy { $0.allSatisfy { $0.isASCII && $0.isNumber } }
    }

    /// Days from 1970-01-01 to the UTC midnight of a `YYYY-MM-DD` day, or nil
    /// when the text is not one. Out-of-range months and days count from
    /// where they fall (`2026-13-01` is 2027-01-01, `2026-01-00` is 2025-12-31),
    /// and a year below 100 reads as 1900 plus that year: both as `Date.UTC`.
    private static func utcDay(_ day: String) -> Int? {
        guard isDayKey(day) else { return nil }
        let parts = day.split(separator: "-")
        var year = Int(parts[0])!
        let month = Int(parts[1])! - 1
        let date = Int(parts[2])!
        if (0...99).contains(year) { year += 1900 }
        year += floorDiv(month, 12)
        return daysFromCivil(year, floorMod(month, 12) + 1, 1) + date - 1
    }

    private static func floorDiv(_ a: Int, _ b: Int) -> Int { (a - floorMod(a, b)) / b }

    private static func floorMod(_ a: Int, _ b: Int) -> Int {
        let r = a % b
        return r >= 0 ? r : r + b
    }

    /// Days from 1970-01-01 to `y-m-d` (Howard Hinnant's `days_from_civil`), proleptic Gregorian.
    private static func daysFromCivil(_ y: Int, _ m: Int, _ d: Int) -> Int {
        let y = y - (m <= 2 ? 1 : 0)
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146097 + doe - 719468
    }

    /// The year of the day `daysFromCivil` counts to (`civil_from_days`), which needs no month or day.
    private static func civilYear(_ z0: Int) -> Int {
        let z = z0 + 719468
        let era = (z >= 0 ? z : z - 146096) / 146097
        let doe = z - era * 146097
        let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146096) / 365
        let y = yoe + era * 400
        let doy = doe - (365 * yoe + yoe / 4 - yoe / 100)
        let mp = (5 * doy + 2) / 153
        return y + (mp >= 10 ? 1 : 0)
    }
}
