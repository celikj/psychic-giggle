import DeviceActivity
import FamilyControls
import SwiftUI
import TaskLockKit

enum ScreenTimeReportProvider {
    @MainActor
    static let builder = ScreenTimeReportBuilder(
        isAuthorized: { AuthorizationCenter.shared.authorizationStatus == .approved },
        report: { range in AnyView(ScreenTimeReportView(range: range)) },
        card: { AnyView(ScreenTimeCardReport()) }
    )
}

struct ScreenTimeReportView: View {
    let range: ScreenTimeRange
    @State private var filter: DeviceActivityFilter

    init(range: ScreenTimeRange) {
        self.range = range
        _filter = State(initialValue: Self.filter(range))
    }

    var body: some View {
        DeviceActivityReport(context, filter: filter)
    }

    private var context: DeviceActivityReport.Context {
        switch range {
        case .today: return .usageToday
        case .week: return .usageWeek
        }
    }

    private static func filter(_ range: ScreenTimeRange) -> DeviceActivityFilter {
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

struct ScreenTimeCardReport: View {
    var body: some View {
        DeviceActivityReport(.usageCard, filter: DeviceActivityFilter(
            segment: .daily(during: ScreenTimeRange.week.interval(now: .now)),
            users: .all,
            devices: .init([.iPhone, .iPad])
        ))
    }
}
