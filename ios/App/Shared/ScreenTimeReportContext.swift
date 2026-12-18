import DeviceActivity
import SwiftUI

// P3-15: the report contexts the app asks for and the ScreenTimeReport
// extension answers. Compiled into those two targets only: both carry the
// Family Controls entitlement (scripts/check-screentime-entitlements.mjs).
extension DeviceActivityReport.Context {
    /// Since midnight, in hourly segments.
    static let usageToday = Self("usageToday")
    /// The last seven days, in daily segments.
    static let usageWeek = Self("usageWeek")
}
