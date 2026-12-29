import DeviceActivity
import FamilyControls
import SwiftUI
import TaskLockKit

enum ScreenTimeReportProvider {
    @MainActor
    static let builder = ScreenTimeReportBuilder(
        isAuthorized: { AuthorizationCenter.shared.authorizationStatus == .approved },
        report: { range, asOf in AnyView(ScreenTimeReportView(range: range, asOf: asOf)) },
        card: { asOf in AnyView(ScreenTimeCardReport(asOf: asOf)) }
    )
}

struct ScreenTimeReportView: View {
    let range: ScreenTimeRange
    let asOf: Date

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
        let interval = range.interval(now: asOf)
        let devices = DeviceActivityFilter.Devices([.iPhone, .iPad])
        switch range {
        case .today:
            return DeviceActivityFilter(segment: .hourly(during: interval), users: .all, devices: devices)
        case .week:
            return DeviceActivityFilter(segment: .daily(during: interval), users: .all, devices: devices)
        }
    }
}

struct ScreenTimeCardReport: View {
    let asOf: Date

    var body: some View {
        DeviceActivityReport(.usageCard, filter: DeviceActivityFilter(
            segment: .daily(during: ScreenTimeRange.week.interval(now: asOf)),
            users: .all,
            devices: .init([.iPhone, .iPad])
        ))
    }
}
