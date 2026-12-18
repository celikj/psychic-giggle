import DeviceActivity
import SwiftUI

/// P3-15: the screen time report. The system runs this extension in its own
/// sandbox and shows its views inside the app's `DeviceActivityReport`; the
/// usage data stays here and is never written anywhere.
@main
struct ScreenTimeReportExtension: DeviceActivityReportExtension {
    var body: some DeviceActivityReportScene {
        UsageReportScene(context: .usageToday) { UsageReportView(summary: $0, hourly: true) }
        UsageReportScene(context: .usageWeek) { UsageReportView(summary: $0, hourly: false) }
    }
}

struct UsageReportScene: DeviceActivityReportScene {
    let context: DeviceActivityReport.Context
    let content: (UsageSummary) -> UsageReportView

    func makeConfiguration(representing data: DeviceActivityResults<DeviceActivityData>) async -> UsageSummary {
        var builder = UsageSummary.Builder()
        for await device in data {
            for await segment in device.activitySegments {
                builder.add(segment: segment.dateInterval, duration: segment.totalActivityDuration, pickupsWithoutApp: segment.totalPickupsWithoutApplicationActivity)
                for await category in segment.categories {
                    for await app in category.applications {
                        builder.add(app: app)
                    }
                }
            }
        }
        return builder.summary
    }
}
