import Foundation

public enum TelemetryBuckets {
    private static let minute = 60_000.0
    private static let hour = 60 * minute
    private static let day = 24 * hour

    private static func bucket(_ value: Double, _ edges: [(upper: Double, label: String)], _ last: String) -> String {
        for edge in edges where value < edge.upper { return edge.label }
        return last
    }

    public static func daysSinceInstall(_ days: Double) -> String {
        guard days.isFinite, days >= 0 else { return "unknown" }
        return bucket(days, [(1, "0"), (2, "1"), (3, "2"), (7, "3-6"), (14, "7-13"), (30, "14-29"), (60, "30-59"), (90, "60-89")], "90+")
    }

    public static func sessionIndex(_ opens: Double) -> String {
        guard opens.isFinite, opens >= 1 else { return "unknown" }
        return bucket(opens, [(2, "1"), (3, "2"), (4, "3"), (6, "4-5"), (11, "6-10")], "11+")
    }

    public static func activeDays(_ days: Double) -> String {
        guard days.isFinite, days >= 1 else { return "unknown" }
        return bucket(days, [(2, "1"), (3, "2"), (4, "3"), (8, "4-7"), (15, "8-14"), (31, "15-30"), (61, "31-60")], "61+")
    }

    public static func sinceLastOpen(_ ms: Double?) -> String {
        guard let ms else { return "first" }
        guard ms.isFinite, ms >= 0 else { return "unknown" }
        return bucket(ms, [
            (minute, "<1m"), (5 * minute, "1-5m"), (30 * minute, "5-30m"), (2 * hour, "30m-2h"),
            (8 * hour, "2-8h"), (day, "8-24h"), (3 * day, "1-3d"), (7 * day, "3-7d"),
        ], "7d+")
    }

    public static func foregroundTime(_ ms: Double) -> String {
        guard ms.isFinite, ms >= 0 else { return "unknown" }
        return bucket(ms, [
            (10_000, "<10s"), (30_000, "10-30s"), (2 * minute, "30s-2m"), (5 * minute, "2-5m"),
            (15 * minute, "5-15m"), (hour, "15-60m"),
        ], "60m+")
    }

    public static func smallCount(_ count: Double) -> String {
        guard count.isFinite, count >= 0 else { return "unknown" }
        return bucket(count, [(1, "0"), (2, "1"), (3, "2")], "3+")
    }

    public static func weeklyAttempts(_ count: Double) -> String {
        guard count.isFinite, count >= 0 else { return "unknown" }
        return bucket(count, [(1, "0"), (3, "1-2"), (6, "3-5"), (11, "6-10"), (21, "11-20")], "21+")
    }

    public static func daysBetween(from: String, to: String) -> Int? {
        guard let a = utcDay(from), let b = utcDay(to) else { return nil }
        return b - a
    }

    public static func isoWeek(_ day: String) -> String? {
        guard let number = utcDay(day) else { return nil }
        let weekday = floorMod(number + 3, 7) + 1
        let thursday = number + 4 - weekday
        let year = civilYear(thursday)
        let week = (thursday - daysFromCivil(year, 1, 1) + 1 + 6) / 7
        return "\(year)-W\(week < 10 ? "0" : "")\(week)"
    }

    public static func localDay(_ date: Date, timeZone: TimeZone = .current) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func isDayKey(_ text: String) -> Bool {
        let parts = text.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2 else { return false }
        return parts.allSatisfy { $0.allSatisfy { $0.isASCII && $0.isNumber } }
    }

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

    private static func daysFromCivil(_ y: Int, _ m: Int, _ d: Int) -> Int {
        let y = y - (m <= 2 ? 1 : 0)
        let era = (y >= 0 ? y : y - 399) / 400
        let yoe = y - era * 400
        let doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1
        let doe = yoe * 365 + yoe / 4 - yoe / 100 + doy
        return era * 146097 + doe - 719468
    }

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
