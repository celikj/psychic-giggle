import Foundation
import MetricKit

public final class CrashReports: NSObject, MXMetricManagerSubscriber {
    public static let shared = CrashReports()

    static let maxPerDelivery = 10

    private var started = false

    public func start() {
        guard !started else { return }
        started = true
        MXMetricManager.shared.add(self)
    }

    public func didReceive(_ payloads: [MXDiagnosticPayload]) {
        let crashes = payloads.flatMap { $0.crashDiagnostics ?? [] }.prefix(Self.maxPerDelivery).map {
            Self.props(signal: $0.signal?.intValue, termination: $0.terminationReason, build: $0.metaData.applicationBuildVersion)
        }
        guard !crashes.isEmpty else { return }
        DispatchQueue.main.async {
            for props in crashes { Telemetry.shared.track(.appCrashed, props) }
        }
    }

    public static func props(signal: Int?, termination: String?, build: String) -> [String: TelemetryProp?] {
        ["kind": .string(kind(signal: signal, termination: termination)), "crashed_build": .string(buildLabel(build))]
    }

    static func kind(signal: Int?, termination: String?) -> String {
        if let text = termination?.lowercased(), text.contains("8badf00d") || text.contains("2343432205") { return "watchdog" }
        switch signal {
        case 4: return "sigill"
        case 5: return "sigtrap"
        case 6: return "sigabrt"
        case 9: return "sigkill"
        case 10: return "sigbus"
        case 11: return "sigsegv"
        default: return "other"
        }
    }

    static func buildLabel(_ build: String) -> String {
        let plain = !build.isEmpty && build.count <= 12 && build.allSatisfy { ("0"..."9").contains($0) || $0 == "." }
        return plain ? build : "unknown"
    }
}
