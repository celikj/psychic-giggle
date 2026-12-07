import Foundation

/// `tl_day7_report_shown` (roadmap P2-06b): whether the day-7 weekly report
/// was already shown on this install. Native alone writes and reads it
/// (plan section "The flag"): the moment before the cover is presented, never
/// for a report opened from Settings, and it is never removed by itself.
/// "Clear data" removes it with every `tl_` key and re-dates the install, so
/// "once per install" holds by the app's own definition of an install.
///
/// Only JSON `true` counts. Absent, `false`, `null` and anything unreadable
/// read as not shown, exactly as the web layer's reference reader does
/// (`parseDay7ReportShown` in src/lib/nativeWeeklyReportPlan.ts), so a write
/// that never landed can only show the report again inside the day 7 to 13
/// window, and can never hide it.
public enum Day7ReportShown {
    /// The text native writes.
    public static let written = "true"

    /// Whether the store says the report was shown on this install.
    public static func isShown(in store: PersistedStore) -> Bool {
        store.value(Bool.self, for: .day7ReportShown) == true
    }

    /// Stores that the report is being shown, through the one writer of the `tl_` keys. Throws when the store refused, and then nothing was written.
    public static func markShown(in store: PersistedStore) throws {
        try store.write(true, for: .day7ReportShown)
    }
}
