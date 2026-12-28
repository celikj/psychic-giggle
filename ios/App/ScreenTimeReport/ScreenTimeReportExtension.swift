import DeviceActivity
import SwiftUI

@main
struct ScreenTimeReportExtension: DeviceActivityReportExtension {
    var body: some DeviceActivityReportScene {
        UsageReportScene(context: .usageToday) { UsageReportView(summary: $0, hourly: true) }
        UsageReportScene(context: .usageWeek) { UsageReportView(summary: $0, hourly: false) }
        UsageReportScene(context: .usageCard) { UsageCardView(summary: $0) }
    }
}

struct UsageReportScene<Content: View>: DeviceActivityReportScene {
    let context: DeviceActivityReport.Context
    let content: (UsageSummary) -> Content

    func makeConfiguration(representing data: DeviceActivityResults<DeviceActivityData>) async -> UsageSummary {
        var builder = UsageSummary.Builder(locked: LockedChoice.load())
        for await device in data {
            for await segment in device.activitySegments {
                let today = Calendar.current.isDateInToday(segment.dateInterval.start)
                builder.add(segment: segment.dateInterval, duration: segment.totalActivityDuration, pickupsWithoutApp: segment.totalPickupsWithoutApplicationActivity)
                for await category in segment.categories {
                    for await app in category.applications {
                        builder.add(app: app, category: category.category.token, today: today)
                    }
                }
            }
        }
        return builder.summary
    }
}
