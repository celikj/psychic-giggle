import DeviceActivity
import FamilyControls
import SwiftUI
import TaskLockKit

/// P3-15: the app's side of the screen time report. The ScreenTimeReport
/// extension draws the numbers inside this `DeviceActivityReport`; the app
/// never sees them. Settings' page (TaskLockKit's `ScreenTimePage`) gets it
/// through `\.screenTimeReport`, set by the shell.
enum ScreenTimeReportProvider {
    @MainActor
    static let builder = ScreenTimeReportBuilder(
        isAuthorized: { AuthorizationCenter.shared.authorizationStatus == .approved },
        report: { range in AnyView(ScreenTimeReportView(range: range)) }
    )
}

struct ScreenTimeReportView: View {
    let range: ScreenTimeRange

    var body: some View {
        DeviceActivityReport(context, filter: filter)
    }

    private var context: DeviceActivityReport.Context {
        switch range {
        case .today: return .usageToday
        case .week: return .usageWeek
        }
    }

    private var filter: DeviceActivityFilter {
        let interval = range.interval(now: .now)
        let devices = DeviceActivityFilter.Devices([.iPhone, .iPad])
        switch range {
        case .today:
            return DeviceActivityFilter(segment: .hourly(during: interval), users: .all, devices: devices)
        case .week:
            return DeviceActivityFilter(segment: .daily(during: interval), users: .all, devices: devices)
        }
    }
}
